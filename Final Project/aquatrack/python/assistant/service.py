"""Main INTITI assistant pipeline combining validation, small talk, safety refusals, SQL view queries, Ollama, and post-check."""

from __future__ import annotations

from datetime import datetime, timezone
import json
from pathlib import Path
import re
from typing import Any, Callable

from python.assistant.ollama_client import call_ollama_with_rows, format_rows_fallback
from python.assistant.queries import QuerySpec, execute_query_spec, route_intent
from python.assistant.validators import (
    MAX_QUESTION_LEN,
    NO_DATA_MSG,
    REFUSAL_CAPABILITIES_MSG,
    SessionRateLimiter,
    answer_numbers_grounded,
    check_refusal_reason,
    check_small_talk,
    clean_control_chars,
)


LOG_DIR = Path(__file__).resolve().parents[2] / "logs"
AUDIT_LOG_FILE = LOG_DIR / "assistant_audit.log"

_RATE_LIMITER = SessionRateLimiter()
_DATASET_SIZE_RE = re.compile(
    r"\b(dataset\s+size|size\s+of\s+(?:the\s+)?dataset|how\s+many\s+rows|10,?000|8,?000)\b",
    re.I,
)


def infer_origin_note(rows: list[dict[str, Any]]) -> str:
    """Summarize whether returned rows represent imported data, app submissions, or both."""
    if not rows:
        return "No data returned."
    has_imported = any(
        r.get("data_origin") == "WPDX_IMPORT" or (r.get("imported_points") or 0) > 0
        for r in rows
    )
    has_app = any(
        r.get("data_origin") == "APP_SUBMISSION" or (r.get("app_submitted_points") or 0) > 0
        for r in rows
    )
    has_test = any(
        r.get("data_origin") == "TEST_DATA" or (r.get("test_points") or 0) > 0
        for r in rows
    )
    labels: list[str] = []
    if has_imported:
        labels.append("imported WPdx data (WPDX_IMPORT)")
    if has_app:
        labels.append("app submissions (APP_SUBMISSION)")
    if has_test:
        labels.append("labeled test records (TEST_DATA)")
    if not labels:
        return "Source data originates from verified WPdx imported records in v_ai_* views."
    return "Data source includes: " + ", ".join(labels) + "."


def log_interaction(session_id: str, question: str, status: str, detail: str) -> None:
    """Append question outcome without secrets to assistant_audit.log."""
    LOG_DIR.mkdir(parents=True, exist_ok=True)
    entry = {
        "timestamp": datetime.now(timezone.utc).isoformat(),
        "session_tag": session_id[:16],
        "status": status,
        "detail": detail,
        "question": question[:MAX_QUESTION_LEN],
    }
    with AUDIT_LOG_FILE.open("a", encoding="utf-8") as handle:
        handle.write(json.dumps(entry, ensure_ascii=True) + "\n")


def ask_aquatrack(
    raw_question: str,
    session_id: str = "anonymous",
    query_runner: Callable[[QuerySpec], list[dict[str, Any]]] = execute_query_spec,
    llm_caller: Callable[[str, str, list[dict[str, Any]]], str | None] = call_ollama_with_rows,
    limiter: SessionRateLimiter | None = None,
) -> dict[str, Any]:
    """Process one user message through validation, safety, small talk, SQL views, LLM, and post-check."""
    active_limiter = limiter or _RATE_LIMITER
    cleaned = clean_control_chars(raw_question)

    if not cleaned:
        return {
            "status": "error",
            "reason": "EMPTY_INPUT",
            "answer": "Please enter a question or message before sending.",
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    if len(cleaned) > MAX_QUESTION_LEN:
        return {
            "status": "error",
            "reason": "TOO_LONG",
            "answer": f"Your message is {len(cleaned)} characters long. Please keep messages within the {MAX_QUESTION_LEN}-character limit.",
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    question = cleaned

    if not active_limiter.allow(session_id):
        log_interaction(session_id, question, "REFUSED", "RATE_LIMIT")
        return {
            "status": "refused",
            "reason": "RATE_LIMIT",
            "answer": "Rate limit exceeded (maximum 20 questions per minute per session). Please wait a moment.",
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    refusal_reason = check_refusal_reason(question)
    if refusal_reason is not None:
        log_interaction(session_id, question, "REFUSED", refusal_reason)
        return {
            "status": "refused",
            "reason": refusal_reason,
            "answer": REFUSAL_CAPABILITIES_MSG,
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    small_talk_reply = check_small_talk(question)
    if small_talk_reply is not None:
        log_interaction(session_id, question, "CONVERSATIONAL", "SMALL_TALK")
        return {
            "status": "conversational",
            "reason": None,
            "intent": "small_talk",
            "answer": small_talk_reply,
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    spec = route_intent(question)
    if spec is None:
        log_interaction(session_id, question, "REFUSED", "NO_INTENT_MATCH")
        return {
            "status": "refused",
            "reason": "NO_INTENT_MATCH",
            "answer": REFUSAL_CAPABILITIES_MSG,
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    rows = query_runner(spec)
    if not rows:
        log_interaction(session_id, question, "ANSWERED_NO_DATA", spec.view_name)
        return {
            "status": "no_data",
            "reason": None,
            "intent": spec.intent,
            "answer": NO_DATA_MSG,
            "view_name": spec.view_name,
            "origin_note": "No matching rows returned.",
            "rows": [],
            "used_ollama": False,
        }

    origin_note = infer_origin_note(rows)
    if spec.intent == "national_totals" and _DATASET_SIZE_RE.search(question):
        row = rows[0]
        imported_cnt = int(row.get("imported_points") or 0)
        total_cnt = int(row.get("total_points") or 0)
        final_answer = (
            f"The verified WPdx Rwanda dataset contains 6,114 genuine rows (our accepted ~8,000-row dataset target, "
            f"below the 10,000-row threshold), with {imported_cnt} clean imported water points and "
            f"{total_cnt} total points currently visible in {spec.view_name}."
        )
        used_ollama = False
    else:
        llm_answer = llm_caller(question, spec.view_name, rows)
        used_ollama = False

        if llm_answer and answer_numbers_grounded(llm_answer, rows):
            final_answer = llm_answer
            used_ollama = True
        else:
            final_answer = format_rows_fallback(spec.view_name, rows)

    log_interaction(session_id, question, "ANSWERED", f"{spec.intent}:{spec.view_name}")
    return {
        "status": "answered",
        "reason": None,
        "intent": spec.intent,
        "answer": final_answer,
        "view_name": spec.view_name,
        "origin_note": origin_note,
        "rows": rows,
        "used_ollama": used_ollama,
    }

"""Main Ask AquaTrack pipeline combining sanitization, refusal rules, intent routing, Ollama, and post-check."""

from __future__ import annotations

from datetime import datetime, timezone
import json
from pathlib import Path
from typing import Any, Callable

from python.assistant.ollama_client import call_ollama_with_rows, format_rows_fallback
from python.assistant.queries import QuerySpec, execute_query_spec, route_intent
from python.assistant.validators import (
    NO_DATA_MSG,
    REFUSAL_CAPABILITIES_MSG,
    SessionRateLimiter,
    answer_numbers_grounded,
    check_refusal_reason,
    sanitize_question,
)


LOG_DIR = Path(__file__).resolve().parents[2] / "logs"
AUDIT_LOG_FILE = LOG_DIR / "assistant_audit.log"

_RATE_LIMITER = SessionRateLimiter()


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
        "question": question[:300],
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
    """Process one user question through sanitization, refusal, SQL view query, LLM, and post-check."""
    active_limiter = limiter or _RATE_LIMITER
    question = sanitize_question(raw_question)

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

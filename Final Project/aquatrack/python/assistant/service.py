"""Main INTITI assistant pipeline combining validation, small talk, safety refusals, SQL view queries, Ollama, and structured formatting."""

from __future__ import annotations

from datetime import datetime, timezone
import json
from pathlib import Path
import re
from typing import Any, Callable

from python.assistant.formatter import build_source_line, format_empty_answer, format_structured_answer
from python.assistant.ollama_client import call_ollama_with_rows
from python.assistant.queries import QuerySpec, execute_query_spec, route_intent
from python.assistant.validators import (
    FRIENDLY_QUERY_ERROR_MSG,
    MAX_QUESTION_LEN,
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
    """Summarize source attribution in plain user-facing wording."""
    return build_source_line("district_summary", rows)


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
    """Process one user message through validation, safety, small talk, fixed queries, Ollama, and formatting."""
    active_limiter = limiter or _RATE_LIMITER
    cleaned = clean_control_chars(raw_question)

    if not cleaned:
        return {
            "status": "error",
            "reason": "EMPTY_INPUT",
            "question": "",
            "answer": "Please enter a question or message before sending.",
            "lead": "Please enter a question or message before sending.",
            "bullets": [],
            "table": None,
            "source_note": None,
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    if len(cleaned) > MAX_QUESTION_LEN:
        msg = f"Your message is {len(cleaned)} characters long. Please keep messages within the {MAX_QUESTION_LEN}-character limit."
        return {
            "status": "error",
            "reason": "TOO_LONG",
            "question": cleaned,
            "answer": msg,
            "lead": msg,
            "bullets": [],
            "table": None,
            "source_note": None,
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    question = cleaned

    if not active_limiter.allow(session_id):
        log_interaction(session_id, question, "REFUSED", "RATE_LIMIT")
        msg = "Rate limit exceeded (maximum 20 questions per minute per session). Please wait a moment."
        return {
            "status": "refused",
            "reason": "RATE_LIMIT",
            "question": question,
            "answer": msg,
            "lead": msg,
            "bullets": [],
            "table": None,
            "source_note": None,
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
            "question": question,
            "answer": REFUSAL_CAPABILITIES_MSG,
            "lead": REFUSAL_CAPABILITIES_MSG,
            "bullets": [],
            "table": None,
            "source_note": None,
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    small_talk = check_small_talk(question)
    if small_talk is not None:
        log_interaction(session_id, question, "CONVERSATIONAL", "SMALL_TALK")
        return {
            "status": "conversational",
            "reason": None,
            "intent": "small_talk",
            "question": question,
            "answer": small_talk["answer"],
            "lead": small_talk["lead"],
            "bullets": small_talk["bullets"],
            "table": None,
            "source_note": None,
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
            "question": question,
            "answer": REFUSAL_CAPABILITIES_MSG,
            "lead": REFUSAL_CAPABILITIES_MSG,
            "bullets": [],
            "table": None,
            "source_note": None,
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    try:
        rows = query_runner(spec)
    except Exception as exc:
        log_interaction(session_id, question, "ERROR", type(exc).__name__)
        return {
            "status": "error",
            "reason": "QUERY_FAILED",
            "question": question,
            "answer": FRIENDLY_QUERY_ERROR_MSG,
            "lead": FRIENDLY_QUERY_ERROR_MSG,
            "bullets": [],
            "table": None,
            "source_note": None,
            "view_name": None,
            "origin_note": None,
            "rows": [],
            "used_ollama": False,
        }

    if not rows:
        log_interaction(session_id, question, "ANSWERED_NO_DATA", spec.view_name)
        empty_fmt = format_empty_answer(spec.intent, question)
        return {
            "status": "no_data",
            "reason": None,
            "intent": spec.intent,
            "question": question,
            "answer": empty_fmt["answer"],
            "lead": empty_fmt["lead"],
            "bullets": empty_fmt["bullets"],
            "table": None,
            "source_note": empty_fmt["source_note"],
            "origin_note": empty_fmt["source_note"],
            "view_name": spec.view_name,
            "rows": [],
            "used_ollama": False,
        }

    grounded_llm: str | None = None
    if not (spec.intent == "national_totals" and _DATASET_SIZE_RE.search(question)):
        llm_raw = llm_caller(question, spec.view_name, rows)
        if llm_raw and answer_numbers_grounded(llm_raw, rows):
            grounded_llm = llm_raw

    formatted = format_structured_answer(spec.intent, question, rows, llm_answer=grounded_llm)
    log_interaction(session_id, question, "ANSWERED", f"{spec.intent}:{spec.view_name}")
    return {
        "status": "answered",
        "reason": None,
        "intent": spec.intent,
        "question": question,
        "answer": formatted["answer"],
        "lead": formatted["lead"],
        "bullets": formatted["bullets"],
        "table": formatted["table"],
        "source_note": formatted["source_note"],
        "origin_note": formatted["source_note"],
        "view_name": spec.view_name,
        "rows": rows,
        "used_ollama": formatted["used_ollama"],
    }

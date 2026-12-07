"""Ask INTITI read-only conversational assistant blueprint."""

from __future__ import annotations

import re
from typing import Any

from flask import Blueprint, render_template, request, session
from markupsafe import Markup, escape

from python.app.blueprints import login_required, svc
from python.assistant.validators import FAQ_CHIPS, FRIENDLY_QUERY_ERROR_MSG, INTITI_GREETING


ask_bp = Blueprint("ask", __name__)

_MAX_HISTORY_TURNS = 12
_BOLD_RE = re.compile(r"\*\*([^*\n]+)\*\*")


@ask_bp.app_template_filter("intiti_bold")
def intiti_bold_filter(text: str) -> Markup:
    """Safely render **bold** spans inside escaped assistant text."""
    escaped = str(escape(text or ""))
    rendered = _BOLD_RE.sub(r"<strong>\1</strong>", escaped)
    return Markup(rendered)


def _initial_history() -> list[dict[str, Any]]:
    """Return a fresh session thread starting with INTITI's greeting and FAQ chips."""
    return [
        {
            "role": "assistant",
            "lead": INTITI_GREETING,
            "status": "conversational",
            "bullets": [],
            "source_note": "",
            "show_greeting_chips": True,
        }
    ]


def _compact_history(history: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Keep session history bounded so signed Flask cookies remain compact."""
    trimmed = [dict(item) for item in history[-_MAX_HISTORY_TURNS:]]
    for item in trimmed[:-1]:
        item.pop("table", None)
    return trimmed


@ask_bp.route("/ask", methods=["GET", "POST"])
@login_required
def ask() -> Any:
    if not isinstance(session.get("intiti_history"), list) or not session["intiti_history"]:
        session["intiti_history"] = _initial_history()

    question = ""
    error_message = ""

    if request.method == "POST":
        action = (request.form.get("action") or "send").strip().lower()
        if action == "new_chat":
            session["intiti_history"] = _initial_history()
            session.modified = True
            return render_template(
                "ask.html",
                history=session["intiti_history"],
                faq_chips=list(FAQ_CHIPS),
                question="",
                error_message="",
            )

        question = request.form.get("question") or ""
        sid = session.get("sid") or str(session["user"]["user_id"])
        try:
            result = svc().ask_question(question, session_id=sid)
        except Exception:
            result = {
                "status": "error",
                "reason": "QUERY_FAILED",
                "question": question.strip(),
                "answer": FRIENDLY_QUERY_ERROR_MSG,
                "lead": FRIENDLY_QUERY_ERROR_MSG,
                "bullets": [],
                "table": None,
                "source_note": "",
            }

        status = result.get("status")
        reason = result.get("reason")
        if status == "error" and reason in ("EMPTY_INPUT", "TOO_LONG"):
            error_message = result.get("answer") or "Please enter a valid message within 300 characters."
        else:
            history = list(session.get("intiti_history") or _initial_history())
            cleaned_question = result.get("question") or question.strip()
            history.append({"role": "user", "text": cleaned_question})

            assistant_msg: dict[str, Any] = {
                "role": "assistant",
                "lead": result.get("lead") or result.get("answer") or "",
                "status": status or "answered",
                "bullets": list(result.get("bullets") or []),
                "source_note": result.get("source_note") or "",
            }
            table = result.get("table")
            if isinstance(table, dict) and table.get("headers") and table.get("rows"):
                assistant_msg["table"] = {
                    "headers": list(table["headers"]),
                    "rows": [list(row) for row in table["rows"][:10]],
                }

            history.append(assistant_msg)
            session["intiti_history"] = _compact_history(history)
            session.modified = True
            question = ""

    return render_template(
        "ask.html",
        history=session["intiti_history"],
        faq_chips=list(FAQ_CHIPS),
        question=question,
        error_message=error_message,
    )

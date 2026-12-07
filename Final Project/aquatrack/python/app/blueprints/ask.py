"""Ask INTITI read-only conversational assistant blueprint."""

from __future__ import annotations

from typing import Any

from flask import Blueprint, flash, render_template, request, session

from python.app.blueprints import login_required, svc
from python.assistant.validators import INTITI_GREETING


ask_bp = Blueprint("ask", __name__)

_MAX_HISTORY_TURNS = 10


def _initial_history() -> list[dict[str, Any]]:
    """Return a fresh session thread starting with INTITI's greeting."""
    return [
        {
            "role": "assistant",
            "text": INTITI_GREETING,
            "status": "conversational",
        }
    ]


def _compact_history(history: list[dict[str, Any]]) -> list[dict[str, Any]]:
    """Keep session history bounded so signed Flask cookies remain small."""
    trimmed = history[-_MAX_HISTORY_TURNS:]
    for item in trimmed[:-1]:
        item.pop("rows", None)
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
                question="",
                error_message="",
            )

        question = request.form.get("question") or ""
        sid = session.get("sid") or str(session["user"]["user_id"])
        try:
            result = svc().ask_question(question, session_id=sid)
        except Exception:
            flash("INTITI could not query the read-only AI views right now.", "danger")
            result = None

        if result is not None:
            if result.get("status") == "error":
                error_message = result.get("answer") or "Please enter a valid message within 300 characters."
            else:
                history = list(session.get("intiti_history") or _initial_history())
                cleaned_question = result.get("question") or question.strip()
                history.append({"role": "user", "text": cleaned_question})

                assistant_msg: dict[str, Any] = {
                    "role": "assistant",
                    "text": result.get("answer") or "",
                    "status": result.get("status") or "answered",
                }
                if result.get("view_name"):
                    assistant_msg["view_name"] = result["view_name"]
                if result.get("origin_note"):
                    assistant_msg["origin_note"] = result["origin_note"]
                rows = result.get("rows")
                if isinstance(rows, list) and rows:
                    assistant_msg["rows"] = rows[:10]

                history.append(assistant_msg)
                session["intiti_history"] = _compact_history(history)
                session.modified = True
                question = ""

    return render_template(
        "ask.html",
        history=session["intiti_history"],
        question=question,
        error_message=error_message,
    )

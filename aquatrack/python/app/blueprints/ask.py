"""Ask AquaTrack read-only assistant chat blueprint."""

from __future__ import annotations

from typing import Any

from flask import Blueprint, flash, render_template, request, session

from python.app.blueprints import login_required, svc


ask_bp = Blueprint("ask", __name__)


@ask_bp.route("/ask", methods=["GET", "POST"])
@login_required
def ask() -> Any:
    result = None
    question = ""
    if request.method == "POST":
        question = request.form.get("question") or ""
        sid = session.get("sid") or str(session["user"]["user_id"])
        try:
            result = svc().ask_question(question, session_id=sid)
        except Exception:
            flash("Ask AquaTrack could not query the read-only AI views right now.", "danger")
    return render_template("ask.html", result=result, question=question)

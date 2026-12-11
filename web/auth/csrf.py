"""Minimal session-based CSRF protection for all state-changing requests."""
import hmac
import secrets
from flask import abort, request, session


def get_token():
    if "_csrf" not in session:
        session["_csrf"] = secrets.token_urlsafe(32)
    return session["_csrf"]


def init_csrf(app):
    app.jinja_env.globals["csrf_token"] = get_token

    @app.before_request
    def _check():
        if request.method in ("POST", "PUT", "PATCH", "DELETE"):
            expected = session.get("_csrf", "")
            sent = request.form.get("_csrf") or request.headers.get("X-CSRF-Token", "")
            # Reject when either side is empty: two empty strings must never count as a match.
            if not expected or not sent or not hmac.compare_digest(sent.encode("utf-8"), expected.encode("utf-8")):
                abort(400)

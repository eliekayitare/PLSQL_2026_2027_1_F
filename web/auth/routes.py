from flask import (Blueprint, current_app, flash, redirect, render_template,
                   request, session, url_for)

import db
from auth import service
from auth.throttle import Throttle

auth_bp = Blueprint("auth", __name__)
_throttle = None


def _get_throttle():
    global _throttle
    if _throttle is None:
        c = current_app.config
        _throttle = Throttle(c["LOGIN_MAX_ATTEMPTS"], c["LOGIN_LOCKOUT_SECONDS"])
    return _throttle


def reset_throttle():  # used by tests
    global _throttle
    _throttle = None


def _safe_next(target):
    if target and target.startswith("/") and not target.startswith("//") and "\\" not in target:
        return target
    return url_for("dashboard.index")


@auth_bp.route("/login", methods=["GET", "POST"])
def login():
    if request.method == "POST":
        username = request.form.get("username", "").strip()[:64]
        password = request.form.get("password", "")[:256]
        key = (request.remote_addr, username.lower())
        wait = _get_throttle().retry_after(key)
        if wait:
            flash(f"Too many failed attempts. Try again in {wait // 60 + 1} minute(s).", "danger")
            return render_template("login.html"), 429
        if not username or not password:
            flash("Enter your username and password.", "danger")
            return render_template("login.html"), 400
        try:
            user = service.authenticate(username, password)
        except db.DatabaseUnavailable as exc:
            flash(str(exc), "warning")
            return render_template("login.html"), 503
        if user is None:
            _get_throttle().record_failure(key)
            flash("Invalid username or password.", "danger")
            return render_template("login.html"), 401
        _get_throttle().reset(key)
        session.clear()  # prevents session fixation
        session.update(user_id=user["user_id"], role_key=user["role_key"])
        session.permanent = True
        return redirect(_safe_next(request.args.get("next")))
    return render_template("login.html")


@auth_bp.route("/logout", methods=["POST"])
def logout():
    session.clear()
    flash("You have been signed out.", "info")
    return redirect(url_for("auth.login"))

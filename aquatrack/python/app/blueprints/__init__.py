"""Flask blueprint package for AquaTrack."""

from functools import wraps
from typing import Any, Callable

from flask import current_app, flash, redirect, session, url_for


def svc() -> Any:
    """Return active service object from Flask app config."""
    return current_app.config["AQUATRACK_SERVICE"]


def login_required(fn: Callable[..., Any]) -> Callable[..., Any]:
    """Redirect unauthenticated visitors to /login."""

    @wraps(fn)
    def wrapper(*args: Any, **kwargs: Any) -> Any:
        if not session.get("user"):
            flash("Please sign in to continue.", "warning")
            return redirect(url_for("main.login"))
        return fn(*args, **kwargs)

    return wrapper


def role_required(*roles: str) -> Callable[[Callable[..., Any]], Callable[..., Any]]:
    """Enforce session role check with HTTP 403 and flash alert."""

    def decorator(fn: Callable[..., Any]) -> Callable[..., Any]:
        @wraps(fn)
        @login_required
        def wrapper(*args: Any, **kwargs: Any) -> Any:
            user = session["user"]
            if user.get("role_code") not in roles:
                flash("Your role cannot perform this action.", "danger")
                return redirect(url_for("main.dashboard")), 403
            return fn(*args, **kwargs)

        return wrapper

    return decorator

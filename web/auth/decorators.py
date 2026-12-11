"""Server-side access control. The session user is re-validated against Oracle on each request."""
from functools import wraps

from flask import abort, flash, g, redirect, request, session, url_for

import db
from auth import service


def current_user():
    """The validated user for this request, or None. May raise db.DatabaseUnavailable."""
    if hasattr(g, "user"):
        return g.user
    user = None
    if "user_id" in session:
        user = service.load_user(session["user_id"])
        if user is None or user["role_key"] != session.get("role_key"):
            session.clear()
            user = None
    g.user = user
    return user


def login_required(view):
    @wraps(view)
    def wrapper(*a, **kw):
        user = current_user()
        if user is None:
            flash("Please sign in.", "info")
            return redirect(url_for("auth.login", next=request.path))
        return view(*a, **kw)
    return wrapper


def role_required(*roles):
    def deco(view):
        @wraps(view)
        def wrapper(*a, **kw):
            user = current_user()
            if user is None:
                return redirect(url_for("auth.login", next=request.path))
            if user["role_key"] not in roles:
                abort(403)
            return view(*a, **kw)
        return wrapper
    return deco

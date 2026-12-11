"""Shared helpers for the module pages."""
import logging
from datetime import date, datetime

from flask import flash, g, render_template, request

from auth.decorators import login_required, role_required
from core import cache
from dashboard import service as dash_service

log = logging.getLogger(__name__)


def access(*roles):
    """Login + server-side role check (the real enforcement; hidden buttons are cosmetic)."""
    def deco(view):
        return login_required(role_required(*roles)(view))
    return deco


def touch():
    """Call after a committed write so the dashboard/analytics caches reload from Oracle."""
    dash_service.clear_cache()
    cache.clear()


def F(name, label, ftype="text", form=None, value=None, options=None, required=True, help=None, rows=3, readonly=False):
    """Describe one form field for templates/form.html."""
    raw = form.raw.get(name) if form is not None and name in form.raw else value
    if isinstance(raw, (date, datetime)):
        raw = raw.strftime("%Y-%m-%d")
    return dict(name=name, label=label, type=ftype, value="" if raw is None else raw, options=options or [],
                required=required, help=help, rows=rows, readonly=readonly,
                error=(form.errors.get(name) if form is not None else None))


def fmt_date(v):
    if v is None:
        return ""
    return v.strftime("%Y-%m-%d") if hasattr(v, "strftime") else str(v)


def fmt_ts(v):
    if v is None:
        return ""
    return v.strftime("%Y-%m-%d %H:%M") if hasattr(v, "strftime") else str(v)


def n(v, default=0):
    try:
        return int(v)
    except (TypeError, ValueError):
        return default


def flash_errors(form):
    flash("Please correct the highlighted fields.", "danger")


def args_clean(names, maxlen=60):
    return {k: (request.args.get(k) or "").strip()[:maxlen] for k in names}


def like_term(text):
    """Make user text safe for LIKE (no wildcard injection); the value is still passed as a bind variable."""
    return (text or "").replace("%", "").replace("_", "").replace("\\", "")[:60]


def to_date(v):
    """Oracle DATE values arrive as datetime; return a plain date (or None)."""
    if v is None:
        return None
    return v.date() if isinstance(v, datetime) else v

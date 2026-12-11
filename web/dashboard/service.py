"""Live dashboard data with a 5-minute cache and a rate-limited 'Refresh now'."""
import logging
import threading
import time
from datetime import datetime

import db
from dashboard.queries import QUERIES
from dashboard.view import build_view

log = logging.getLogger(__name__)

_lock = threading.Lock()
_cache = {"view": None, "loaded_at": None, "loaded_wall": None, "loaded_by": None, "had_errors": False}


def clear_cache():
    with _lock:
        _cache.update(view=None, loaded_at=None, loaded_wall=None, loaded_by=None, had_errors=False)


def load_fresh(username, expected_census):
    """Run every read-only query on one connection acting as `username`."""
    raw, errors = {}, {}
    try:
        with db.app_connection(username) as conn:
            for name, sql in QUERIES.items():
                try:
                    raw[name] = db.fetch_all(sql, conn=conn)
                except Exception as exc:
                    log.error("Dashboard query %s failed: %s", name, exc)
                    errors[name] = "This section could not be loaded (details are in the server log)."
    except db.DatabaseUnavailable as exc:
        errors["_connection"] = str(exc)
    return build_view(raw, errors, expected_census)


def get_dashboard(username, ttl, min_interval, expected_census, force=False, clock=time.monotonic, loader=load_fresh):
    """Return (view, meta). `meta` describes cache state for the page."""
    with _lock:
        now = clock()
        age = None if _cache["loaded_at"] is None else now - _cache["loaded_at"]
        throttled = False
        if force and age is not None and age < min_interval:
            throttled, force = True, False
        effective_ttl = min(ttl, 30) if _cache["had_errors"] else ttl  # retry sooner after failures
        if _cache["view"] is None or force or age is None or age >= effective_ttl:
            view = loader(username, expected_census)
            _cache.update(view=view, loaded_at=now, loaded_wall=datetime.now(), loaded_by=username,
                          had_errors=bool(view["errors"]))
            age, from_cache = 0.0, False
        else:
            from_cache = True
        return _cache["view"], {
            "refreshed_at": _cache["loaded_wall"].strftime("%Y-%m-%d %H:%M:%S"),
            "age_seconds": int(age or 0), "ttl": ttl, "from_cache": from_cache,
            "throttled": throttled, "min_interval": min_interval,
        }

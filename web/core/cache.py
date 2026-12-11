"""Tiny thread-safe TTL cache for read-only lookups (dropdown options, analytics)."""
import threading
import time

_lock = threading.Lock()
_store = {}


def get_or_load(key, ttl, loader, force=False, clock=time.monotonic):
    with _lock:
        hit = _store.get(key)
        now = clock()
        if hit and not force and now - hit[0] < ttl:
            return hit[1], True
        value = loader()
        _store[key] = (now, value)
        return value, False


def clear():
    with _lock:
        _store.clear()

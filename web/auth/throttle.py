"""In-memory login throttle (resets when the app restarts; no database objects needed)."""
import threading
import time


class Throttle:
    def __init__(self, max_attempts=5, lockout_seconds=900, clock=time.time):
        self.max, self.window, self.clock = max_attempts, lockout_seconds, clock
        self._fails = {}
        self._lock = threading.Lock()

    def _prune(self, key, now):
        self._fails[key] = [t for t in self._fails.get(key, []) if now - t < self.window]

    def retry_after(self, key):
        """Seconds until another attempt is allowed (0 if allowed now)."""
        with self._lock:
            now = self.clock()
            self._prune(key, now)
            fails = self._fails[key]
            if len(fails) >= self.max:
                return int(self.window - (now - fails[0])) + 1
            return 0

    def record_failure(self, key):
        with self._lock:
            now = self.clock()
            self._prune(key, now)
            self._fails[key].append(now)

    def reset(self, key):
        with self._lock:
            self._fails.pop(key, None)

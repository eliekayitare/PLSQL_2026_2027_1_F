"""Small server-side validation helper. Every value that reaches SQL passes through here."""
import re
from datetime import date, datetime

_CTRL = re.compile(r"[\x00-\x08\x0b\x0c\x0e-\x1f]")


class Form:
    def __init__(self, data):
        self.data, self.errors, self.values, self.raw = data, {}, {}, {}

    def _get(self, name):
        v = self.data.get(name, "")
        v = _CTRL.sub("", v if isinstance(v, str) else str(v or "")).replace("\r\n", "\n").strip()
        self.raw[name] = v
        return v

    def _fail(self, name, msg):
        self.errors[name] = msg
        return None

    def text(self, name, label, required=True, max_len=255, min_len=1):
        v = self._get(name)
        if not v:
            return self._fail(name, f"{label} is required.") if required else self._set(name, None)
        if len(v) < min_len:
            return self._fail(name, f"{label} must be at least {min_len} characters.")
        if len(v) > max_len:
            return self._fail(name, f"{label} must be at most {max_len} characters.")
        return self._set(name, v)

    def choice(self, name, label, choices, required=True):
        v = self._get(name).upper()
        if not v:
            return self._fail(name, f"{label} is required.") if required else self._set(name, None)
        if v not in choices:
            return self._fail(name, f"{label}: choose one of {', '.join(choices)}.")
        return self._set(name, v)

    def date(self, name, label, required=True, min_date=None, max_date=None):
        v = self._get(name)
        if not v:
            return self._fail(name, f"{label} is required.") if required else self._set(name, None)
        try:
            d = datetime.strptime(v, "%Y-%m-%d").date()
        except ValueError:
            return self._fail(name, f"{label} must be a valid date (YYYY-MM-DD).")
        if d.year < 2000 or d.year > 2100:
            return self._fail(name, f"{label} is outside the supported range.")
        if min_date and d < min_date:
            return self._fail(name, f"{label} cannot be before {min_date.isoformat()}.")
        if max_date and d > max_date:
            return self._fail(name, f"{label} cannot be after {max_date.isoformat()}.")
        return self._set(name, d)

    def integer(self, name, label, required=True, min_value=1, max_value=10**12):
        v = self._get(name)
        if not v:
            return self._fail(name, f"{label} is required.") if required else self._set(name, None)
        if not re.fullmatch(r"\d{1,15}", v) or not (min_value <= int(v) <= max_value):
            return self._fail(name, f"{label} must be a whole number.")
        return self._set(name, int(v))

    def flag(self, name):
        return self._set(name, self.data.get(name) in ("1", "on", "Y", "y", True))

    def _set(self, name, v):
        self.values[name] = v
        return v

    @property
    def ok(self):
        return not self.errors


def parse_date_arg(text):
    """Lenient parse for query-string filters; returns a date or None."""
    try:
        return datetime.strptime((text or "").strip(), "%Y-%m-%d").date()
    except ValueError:
        return None


def today():
    return date.today()

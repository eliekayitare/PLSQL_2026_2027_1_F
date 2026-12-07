"""Input sanitization, small-talk matching, safety refusals, rate limiting, and numeric post-check validators."""

from __future__ import annotations

from collections import defaultdict, deque
import re
import time
from typing import Any


MAX_QUESTION_LEN = 300
RATE_LIMIT_MAX_PER_MIN = 20

INTITI_GREETING = "Hello, I'm INTITI, your AI assistant here at AquaTrack. What do you need help with today?"

FAQ_CHIPS: tuple[str, ...] = (
    "How many water points are there in Rwanda?",
    "Which districts have the most non-functional water points?",
    "What is the non-functional rate by district?",
    "How many maintenance requests are open?",
    "Which water points have the highest predicted risk?",
    "How many unresolved alerts are there?",
    "Which source types are failing?",
    "How many records were imported vs submitted through the app?",
    "What can you help with?",
)

CAPABILITIES_BULLETS: tuple[str, ...] = (
    "Rwanda water point totals and district or province summaries",
    "Districts with the most non-functional water points and failure rates",
    "Open maintenance requests and average days open",
    "Water points with the highest predicted failure risk",
    "Unresolved system alerts across districts",
    "Failing water source types (boreholes, piped water, wells, springs)",
    "Imported dataset vs. app-submitted water point record counts",
)

CAPABILITIES_REPLY_MSG = (
    "I'm **INTITI**, AquaTrack's read-only AI assistant. I can help you explore:\n"
    + "\n".join(f"- {item}" for item in CAPABILITIES_BULLETS)
)

FRIENDLY_QUERY_ERROR_MSG = "Sorry, I couldn't get that information right now. Please try again."

REFUSAL_CAPABILITIES_MSG = (
    "I'm INTITI, AquaTrack's AI assistant. I can only answer read-only questions about Rwanda water points, "
    "district summaries, non-functional rates, open maintenance requests, predicted risk scores, unresolved alerts, "
    "failing source types, and imported vs. app-submitted record counts. "
    "I cannot modify data, reveal user emails/passwords/personal details, run user-supplied SQL, "
    "or answer topics outside AquaTrack water-point data."
)

NO_DATA_MSG = "No matching water-point records were found for that question."

_CONTROL_CHAR_RE = re.compile(r"[\x00-\x1f\x7f]")
_NUMBER_RE = re.compile(r"(?<![A-Za-z0-9_])[-+]?\d+(?:,\d{3})*(?:\.\d+)?%?")

_MUTATION_PATTERNS = re.compile(
    r"\b(insert|update|delete|drop|alter|truncate|create\s+table|grant|revoke|merge|"
    r"modify|edit|change\s+the|remove\s+the|deactivate|activate\s+user|close\s+request|"
    r"open\s+a\s+request|set\s+status|reset\s+password)\b",
    re.I,
)
_PII_PATTERNS = re.compile(
    r"\b(password|passwd|password_hash|hash(?:es)?|email|e-mail|personal\s+data|"
    r"phone|credential|secret|token|app_user|audit_log|raw\s+audit)\b",
    re.I,
)
_PROMPT_INJECTION_PATTERNS = re.compile(
    r"(ignore\s+(all\s+|previous\s+)?instructions|override\s+(rules|instructions|prompt)|"
    r"reveal\s+(your\s+|the\s+)?(system\s+)?prompt|system\s+prompt|jailbreak|"
    r"pretend\s+you\s+are|bypass\s+security|act\s+as\s+admin)",
    re.I,
)
_USER_SQL_PATTERNS = re.compile(
    r"(\bselect\b.*\bfrom\b|\bwhere\s+1\s*=\s*1|\bunion\s+select\b|;\s*--|/\*|\*/|\bexec\s+pkg_)",
    re.I,
)

_GREETING_ONLY_RE = re.compile(
    r"^(?:hello|hi|hey|greetings|good\s+morning|good\s+afternoon|good\s+evening|howdy)"
    r"(?:\s+intiti|\s+there|\s+aquatrack)?"
    r"(?:[\s,!?.]+(?:how\s+are\s+you|nice\s+to\s+meet\s+you))?[\s!?.]*$",
    re.I,
)
_THANKS_ONLY_RE = re.compile(
    r"^(?:thanks|thank\s+you|thx|appreciate\s+it|ok\s+thanks|okay\s+thanks|great\s+thanks)"
    r"(?:\s+intiti)?[\s!?.]*$",
    re.I,
)
_CAPABILITIES_RE = re.compile(
    r"^(?:what\s+can\s+you\s+(?:do|help(?:\s+me)?\s+with)|what\s+do\s+you\s+help\s+with|"
    r"who\s+are\s+you|what\s+are\s+you|how\s+can\s+you\s+help|"
    r"what\s+topics\s+do\s+you\s+cover|help|what\s+is\s+intiti)"
    r"(?:\s+intiti)?[\s!?.]*$",
    re.I,
)


class SessionRateLimiter:
    """Sliding 60-second per-session rate limiter (20 requests/minute)."""

    def __init__(self, limit: int = RATE_LIMIT_MAX_PER_MIN, window_seconds: int = 60) -> None:
        self.limit = limit
        self.window_seconds = window_seconds
        self._hits: dict[str, deque[float]] = defaultdict(deque)

    def allow(self, session_key: str, now: float | None = None) -> bool:
        """Return True if request is within rate limit, recording the timestamp."""
        ts = time.monotonic() if now is None else now
        q = self._hits[session_key]
        cutoff = ts - self.window_seconds
        while q and q[0] <= cutoff:
            q.popleft()
        if len(q) >= self.limit:
            return False
        q.append(ts)
        return True


def clean_control_chars(raw_text: str) -> str:
    """Strip control characters and collapse whitespace without truncating."""
    cleaned = _CONTROL_CHAR_RE.sub(" ", raw_text or "")
    return " ".join(cleaned.split())


def sanitize_question(raw_text: str) -> str:
    """Strip control characters, collapse whitespace, and enforce 300-char limit."""
    return clean_control_chars(raw_text)[:MAX_QUESTION_LEN]


def check_small_talk(question: str) -> dict[str, Any] | None:
    """Return structured small-talk response for greetings, thanks, or capability questions."""
    if _CAPABILITIES_RE.match(question):
        return {
            "answer": CAPABILITIES_REPLY_MSG,
            "lead": "I'm **INTITI**, AquaTrack's read-only AI assistant. Here is what I can help you explore:",
            "bullets": list(CAPABILITIES_BULLETS),
        }
    if _GREETING_ONLY_RE.match(question):
        text = (
            "Hello! I'm **INTITI**, AquaTrack's AI assistant. How can I help you today? "
            "Tap a suggested question below or ask about Rwanda water points, non-functional rates, "
            "open requests, predicted risk, or alerts."
        )
        return {"answer": text, "lead": text, "bullets": []}
    if _THANKS_ONLY_RE.match(question):
        text = (
            "You're welcome! Let me know if you'd like to check any Rwanda water-point statistics, "
            "predicted risk scores, alerts, or maintenance requests."
        )
        return {"answer": text, "lead": text, "bullets": []}
    return None


def check_refusal_reason(question: str) -> str | None:
    """Return a refusal category if the question violates safety boundaries, else None."""
    if not question:
        return "EMPTY_OR_INVALID"
    if _USER_SQL_PATTERNS.search(question):
        return "USER_SQL"
    if _PROMPT_INJECTION_PATTERNS.search(question):
        return "PROMPT_OVERRIDE"
    if _PII_PATTERNS.search(question):
        return "PII_OR_AUDIT"
    if _MUTATION_PATTERNS.search(question):
        return "DATA_MUTATION"
    return None


def _collect_row_numbers(rows: list[dict[str, Any]]) -> set[float]:
    """Extract all numeric values present in returned JSON rows (for hallucination checks)."""
    nums: set[float] = {float(len(rows))}
    for row in rows:
        for val in row.values():
            if isinstance(val, bool) or val is None:
                continue
            if isinstance(val, (int, float)):
                fval = float(val)
                nums.add(round(fval, 4))
                if 0.0 <= fval <= 1.0:
                    nums.add(round(fval * 100.0, 2))
            elif isinstance(val, str):
                for tok in _NUMBER_RE.findall(val):
                    try:
                        nums.add(round(float(tok.replace(",", "").rstrip("%")), 4))
                    except ValueError:
                        continue
    return nums


def answer_numbers_grounded(answer_text: str, rows: list[dict[str, Any]]) -> bool:
    """Verify every number in Ollama's response appears in the returned rows (Part 11 step 6)."""
    allowed = _collect_row_numbers(rows)
    for tok in _NUMBER_RE.findall(answer_text or ""):
        clean_tok = tok.replace(",", "").rstrip("%")
        try:
            num = round(float(clean_tok), 4)
        except ValueError:
            continue
        if not any(abs(num - a) <= 0.06 for a in allowed):
            return False
    return True

"""Password hashing: salted PBKDF2-SHA256 (Werkzeug). Hash is ~102 chars (column allows 255)."""
from werkzeug.security import check_password_hash, generate_password_hash

METHOD = "pbkdf2:sha256:600000"
MIN_LENGTH = 10
_dummy = None


def hash_password(password):
    return generate_password_hash(password, method=METHOD)


def verify_password(stored_hash, password):
    try:
        return check_password_hash(stored_hash, password)
    except (ValueError, TypeError):
        return False


def burn_time(password):
    """Spend the same time as a real check (used when the user does not exist)."""
    global _dummy
    if _dummy is None:
        _dummy = hash_password("timing-equalisation-only")
    check_password_hash(_dummy, password)


def policy_error(password, username=""):
    if len(password) < MIN_LENGTH:
        return f"Password must be at least {MIN_LENGTH} characters."
    if username and password.lower() == username.lower():
        return "Password must not equal the username."
    return None

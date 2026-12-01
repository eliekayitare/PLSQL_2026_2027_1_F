"""Password hashing for application users (PBKDF2-HMAC-SHA256).

The password itself is NEVER stored or sent to Oracle. Only this string is:

    pbkdf2_sha256$<iterations>$<salt, base64>$<derived key, base64>

which is the exact format the APP_USERS.password_hash CHECK constraint
accepts. At login, Oracle returns the user's "pbkdf2_sha256$<iterations>$<salt>"
(get_login_params), the app recomputes the string with the typed password,
and Oracle compares it with the stored one (TIS_AUTH_PKG.login).

600,000 iterations of PBKDF2-HMAC-SHA256 follows the OWASP Password
Storage Cheat Sheet recommendation.
"""

from __future__ import annotations

import base64
import hashlib
import secrets

ALGORITHM = "pbkdf2_sha256"
ITERATIONS = 600_000
SALT_BYTES = 16          # base64 -> 24 characters
KEY_BYTES = 32           # SHA-256 output; base64 -> 44 characters
MIN_LENGTH = 12


def _b64(data: bytes) -> str:
    return base64.b64encode(data).decode("ascii")


def hash_with_params(password: str, params: str) -> str:
    """Hash `password` with the algorithm, iterations and salt in `params`
    ('pbkdf2_sha256$<iterations>$<salt>'), as returned by get_login_params."""
    algorithm, iterations, salt = params.split("$")
    if algorithm != ALGORITHM:
        raise ValueError(f"Unsupported password algorithm {algorithm!r}")
    key = hashlib.pbkdf2_hmac("sha256", password.encode("utf-8"), salt.encode("ascii"),
                              int(iterations), KEY_BYTES)
    return f"{params}${_b64(key)}"


def hash_password(password: str, iterations: int = ITERATIONS) -> str:
    """New hash with a fresh random salt (for new accounts and password changes)."""
    salt = _b64(secrets.token_bytes(SALT_BYTES))
    return hash_with_params(password, f"{ALGORITHM}${iterations}${salt}")


def password_problems(password: str, username: str = "") -> list[str]:
    """Reasons a new password is too weak (empty list = acceptable).
    Length matters most (NIST SP 800-63B); obvious weaknesses are refused."""
    problems = []
    if len(password) < MIN_LENGTH:
        problems.append(f"use at least {MIN_LENGTH} characters")
    if password.strip() != password:
        problems.append("do not start or end with a space")
    if username and username.lower() in password.lower():
        problems.append("do not include your username")
    if len(set(password)) < 4:
        problems.append("use more than 3 different characters")
    return problems

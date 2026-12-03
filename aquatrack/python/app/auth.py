"""Password verification and hashing utilities supporting Oracle STANDARD_HASH and Werkzeug hashes."""

from __future__ import annotations

import hashlib
import hmac

from werkzeug.security import check_password_hash, generate_password_hash


def hash_password(plain_password: str) -> str:
    """Hash a password using Werkzeug PBKDF2-SHA256."""
    return generate_password_hash(plain_password, method="pbkdf2:sha256")


def verify_password(stored_hash: str, plain_password: str) -> bool:
    """Verify plain_password against either ora_sha256$<salt>$<hex> or Werkzeug hashes."""
    if not stored_hash or not plain_password:
        return False
    if stored_hash.startswith("ora_sha256$"):
        parts = stored_hash.split("$")
        if len(parts) != 3:
            return False
        _, salt, expected_hex = parts
        actual_hex = hashlib.sha256(f"{salt}:{plain_password}".encode("utf-8")).hexdigest()
        return hmac.compare_digest(actual_hex.lower(), expected_hex.lower())
    return check_password_hash(stored_hash, plain_password)

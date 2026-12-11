"""Authentication against the existing APP_USERS / APP_ROLES / APP_USER_CREDENTIALS tables."""
import logging

import db
from auth import passwords
from auth.roles import role_key

log = logging.getLogger(__name__)

_LOGIN_SQL = """
SELECT u.user_id, u.username, u.full_name, u.is_active, r.role_name, c.password_hash
FROM app_users u
JOIN app_roles r ON r.role_id = u.role_id
LEFT JOIN app_user_credentials c ON c.user_id = u.user_id
WHERE UPPER(u.username) = UPPER(:username)
"""

_USER_SQL = """
SELECT u.user_id, u.username, u.full_name, u.is_active, r.role_name
FROM app_users u
JOIN app_roles r ON r.role_id = u.role_id
WHERE u.user_id = :user_id
"""


def _public(row):
    return {
        "user_id": int(row["user_id"]),
        "username": row["username"],
        "full_name": row["full_name"],
        "role_name": row["role_name"],
        "role_key": role_key(row["role_name"]),
    }


def authenticate(username, password):
    """Return the user dict on success, None on any failure (reason is only logged).
    Raises db.DatabaseUnavailable if Oracle cannot be used."""
    rows = db.fetch_all(_LOGIN_SQL, {"username": username.strip()})
    if not rows:
        passwords.burn_time(password)
        log.info("Login failed: unknown user")
        return None
    row = rows[0]
    stored = row.get("password_hash")
    if not stored:
        passwords.burn_time(password)
        log.info("Login failed: no credential row for %s", row["username"])
        return None
    ok = passwords.verify_password(stored, password)
    if not ok:
        log.info("Login failed: wrong password for %s", row["username"])
        return None
    if str(row["is_active"]).strip().upper() != "Y":
        log.info("Login refused: inactive account %s", row["username"])
        return None
    if role_key(row["role_name"]) is None:
        log.warning("Login refused: unrecognised role %r", row["role_name"])
        return None
    return _public(row)


def load_user(user_id):
    """Re-validate a session user. None if missing, inactive or role unrecognised."""
    rows = db.fetch_all(_USER_SQL, {"user_id": user_id})
    if not rows:
        return None
    row = rows[0]
    if str(row["is_active"]).strip().upper() != "Y" or role_key(row["role_name"]) is None:
        return None
    return _public(row)

"""Sign app users in and out through Oracle (TIS_AUTH_PKG).

A signed-in identity belongs to ONE database connection: after login(),
every package call on that same connection runs as that app user
(TIS_SECURITY_PKG.authorize reads the session's CLIENT_IDENTIFIER).
"""

from __future__ import annotations

from dataclasses import dataclass

import oracledb

from database.passwords import hash_with_params

PKG = "tactical_admin.tis_auth_pkg"

FRIENDLY = {
    20001: "This account is inactive. Contact an administrator.",
    20005: "Invalid username or password.",
    20006: "This account is locked after too many failed logins. Try again later.",
}


class LoginError(Exception):
    """A refused login, with a message that is safe to show to the user."""

    def __init__(self, code: int, message: str):
        super().__init__(message)
        self.code = code


@dataclass(frozen=True)
class SignedInUser:
    user_id: int
    username: str
    full_name: str
    role: str
    team_id: int | None


def oracle_error_code(exc: oracledb.DatabaseError) -> int:
    return getattr(exc.args[0], "code", 0)


def login(conn: oracledb.Connection, username: str, password: str) -> SignedInUser:
    """Sign `conn` in as `username`. Raises LoginError when Oracle refuses."""
    with conn.cursor() as cur:
        params = cur.callfunc(f"{PKG}.get_login_params", str, [username])
        candidate = hash_with_params(password, params)
        try:
            user_id = cur.callfunc(f"{PKG}.login", int, [username, candidate])
        except oracledb.DatabaseError as exc:
            code = oracle_error_code(exc)
            if code in FRIENDLY:
                raise LoginError(code, FRIENDLY[code]) from None
            raise
    return whoami(conn, user_id)


def whoami(conn: oracledb.Connection, user_id: int | None = None) -> SignedInUser | None:
    with conn.cursor() as cur:
        username = cur.callfunc(f"{PKG}.whoami_username", str)
        if username is None:
            return None
        return SignedInUser(
            user_id=user_id if user_id is not None else -1,
            username=username,
            full_name=cur.callfunc(f"{PKG}.whoami_full_name", str),
            role=cur.callfunc(f"{PKG}.whoami_role", str),
            team_id=cur.callfunc(f"{PKG}.whoami_team_id", oracledb.NUMBER),
        )


def logout(conn: oracledb.Connection) -> None:
    with conn.cursor() as cur:
        cur.callproc(f"{PKG}.logout")

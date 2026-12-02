"""Call the business packages (the app's only write path) - Phase 11.

One call = one transaction: COMMIT when Oracle accepts it, ROLLBACK when a
business rule refuses it, so a refused action never leaves half a change.
A refusal (ORA-20001 .. ORA-20999, raised by our PL/SQL) becomes a
BusinessError carrying Oracle's own explanation, ready to show a user.
Any other Oracle error is a real fault and is raised unchanged.
"""

from __future__ import annotations

import re
from typing import Any

import oracledb

_ORA_PREFIX = re.compile(r"^ORA-\d{5}:\s*")


class BusinessError(Exception):
    """Oracle refused an action because of a business rule."""

    def __init__(self, code: int, message: str):
        super().__init__(message)
        self.code = code
        self.message = message


def business_error(exc: oracledb.DatabaseError) -> BusinessError | None:
    """The BusinessError behind `exc`, or None if it is not one of ours."""
    err = exc.args[0] if exc.args else None
    code = getattr(err, "code", 0)
    if not 20000 <= code <= 20999:
        return None
    first_line = str(getattr(err, "message", err)).splitlines()[0]
    return BusinessError(code, _ORA_PREFIX.sub("", first_line))


def call_function(conn: oracledb.Connection, name: str, return_type: Any, args: list) -> Any:
    """Run a package FUNCTION in its own transaction and return its result."""
    with conn.cursor() as cur:
        try:
            result = cur.callfunc(name, return_type, args)
        except oracledb.DatabaseError as exc:
            conn.rollback()
            refused = business_error(exc)
            if refused:
                raise refused from None
            raise
    conn.commit()
    return result


def call_procedure(conn: oracledb.Connection, name: str, args: list) -> None:
    """Run a package PROCEDURE in its own transaction."""
    with conn.cursor() as cur:
        try:
            cur.callproc(name, args)
        except oracledb.DatabaseError as exc:
            conn.rollback()
            refused = business_error(exc)
            if refused:
                raise refused from None
            raise
    conn.commit()

"""Database access for the ARMS website.

Two separate Oracle connections, configured through environment variables
or the local file website\.env (never committed; see .env.example):

  * the app connection (ARMS_APP_USER) runs the PL/SQL packages. Every
    package call starts with pkg_security.check_access, so the database,
    not the website, decides what a user may see or do;
  * the AI connection (AI_READER) can only SELECT from the v_ai_* views.

After every request the app connection calls pkg_security.log_out, so a
pooled connection never keeps the previous website user logged in.
"""

from __future__ import annotations

import functools
import os
import re
from contextlib import contextmanager
from pathlib import Path
from typing import Any, Iterator, Optional

import oracledb
import pandas as pd


SETTINGS_FILE = Path(__file__).with_name(".env")


def load_settings() -> None:
    """Copy NAME=value lines from website\.env into the environment.
    A variable that is already set wins over the file."""
    if not SETTINGS_FILE.exists():
        return
    for line in SETTINGS_FILE.read_text(encoding="utf-8-sig").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        name, value = (part.strip() for part in line.split("=", 1))
        value = value.strip('"').strip("'")
        if name and value and not os.environ.get(name):
            os.environ[name] = value


load_settings()


class ArmsError(Exception):
    """A refusal or error from ARMS, with a message fit to show the user."""

    def __init__(self, message: str, code: Optional[int] = None):
        super().__init__(message)
        self.code = code


def _setting(name: str, default: Optional[str] = None) -> str:
    value = os.environ.get(name, default)
    if not value:
        raise ArmsError(
            f"The setting {name} is missing. Copy website\\.env.example to "
            "website\\.env and fill it in."
        )
    return value


def dsn() -> str:
    return _setting("ARMS_DSN", "localhost:1521/XEPDB1")


def schema() -> str:
    """Owner of the ARMS tables and views (used by the AI connection)."""
    return _setting("ARMS_SCHEMA", os.environ.get("ARMS_APP_USER", "ARMS")).upper()


_app_pool: Optional[oracledb.ConnectionPool] = None
_ai_pool: Optional[oracledb.ConnectionPool] = None


def _pool(kind: str) -> oracledb.ConnectionPool:
    global _app_pool, _ai_pool
    if kind == "app":
        if _app_pool is None:
            _app_pool = oracledb.create_pool(
                user=_setting("ARMS_APP_USER"),
                password=_setting("ARMS_APP_PASSWORD"),
                dsn=dsn(), min=1, max=4, increment=1,
            )
        return _app_pool
    if _ai_pool is None:
        _ai_pool = oracledb.create_pool(
            user=os.environ.get("ARMS_AI_USER", "AI_READER"),
            password=_setting("ARMS_AI_PASSWORD"),
            dsn=dsn(), min=1, max=2, increment=1,
            session_callback=_ai_session_setup,
        )
    return _ai_pool


def _ai_session_setup(connection: oracledb.Connection, requested_tag: Optional[str]) -> None:
    # Let the AI write "v_ai_summary" instead of "arms.v_ai_summary".
    # Only changes name lookup, not privileges.
    if not re.fullmatch(r"[A-Z][A-Z0-9_$#]{0,127}", schema()):
        raise ArmsError("ARMS_SCHEMA is not a valid schema name.")
    with connection.cursor() as cur:
        cur.execute(f"ALTER SESSION SET CURRENT_SCHEMA = {schema()}")


def friendly(error: oracledb.Error) -> ArmsError:
    """Turn an Oracle error into the message the ARMS rule raised."""
    err = error.args[0] if error.args else None
    code = getattr(err, "code", None)
    text = str(getattr(err, "message", error)).strip()
    first = text.splitlines()[0] if text else "Database error."
    # ORA-20xxx are ARMS business rules: show just their message.
    match = re.match(r"ORA-(20\d{3}):\s*(.*)", first)
    if match:
        return ArmsError(match.group(2), int(match.group(1)))
    if code in (12541, 12514, 12505, 1017, 28000):
        return ArmsError(f"Cannot connect to the database ({first}). Check the settings.", code)
    return ArmsError(first, code)


@contextmanager
def app_cursor() -> Iterator[oracledb.Cursor]:
    """A cursor on the app connection; logs the ARMS user out afterwards."""
    try:
        conn = _pool("app").acquire()
    except oracledb.Error as e:
        raise friendly(e) from None
    try:
        with conn.cursor() as cur:
            try:
                yield cur
            except oracledb.Error as e:
                conn.rollback()
                raise friendly(e) from None
    finally:
        try:
            with conn.cursor() as cur:
                cur.callproc("pkg_security.log_out")
            conn.rollback()
        finally:
            _pool("app").release(conn)


# ORA-04068 / ORA-04061: a package was recompiled (for example pkg_rules
# after a rule change) while this pooled session had it loaded. Oracle has
# already reloaded it, so running the same call again is safe.
_RELOADED = (4068, 4061, 4065, 6508)


def retry_after_recompile(fn):
    @functools.wraps(fn)
    def wrapper(*args, **kwargs):
        try:
            return fn(*args, **kwargs)
        except ArmsError as e:
            if e.code not in _RELOADED:
                raise
            return fn(*args, **kwargs)
    return wrapper


def _frame(cur: oracledb.Cursor) -> pd.DataFrame:
    columns = [d[0].lower() for d in cur.description]
    return pd.DataFrame(cur.fetchall(), columns=columns)


@retry_after_recompile
def query(sql: str, params: Optional[dict] = None) -> pd.DataFrame:
    """Plain SELECT on the app connection (reference data and v_ai_* views)."""
    with app_cursor() as cur:
        cur.execute(sql, params or {})
        return _frame(cur)


@retry_after_recompile
def cursor_function(name: str, args: list) -> pd.DataFrame:
    """Call a PL/SQL function that returns SYS_REFCURSOR (e.g. pkg_web.*)."""
    with app_cursor() as cur:
        ref = cur.callfunc(name, oracledb.DB_TYPE_CURSOR, args)
        return _frame(ref)


@retry_after_recompile
def value_function(name: str, return_type: Any, args: list) -> Any:
    with app_cursor() as cur:
        return cur.callfunc(name, return_type, args)


@retry_after_recompile
def procedure(name: str, args: list) -> list[str]:
    """Call a PL/SQL procedure; returns what it printed with DBMS_OUTPUT."""
    with app_cursor() as cur:
        cur.callproc("dbms_output.enable", [None])
        cur.callproc(name, args)
        lines: list[str] = []
        line = cur.var(str)
        status = cur.var(int)
        while True:
            cur.callproc("dbms_output.get_line", (line, status))
            if status.getvalue() != 0:
                break
            lines.append(line.getvalue() or "")
        cur.connection.commit()
        return lines


@retry_after_recompile
def login(username: str, password: str) -> dict:
    """pkg_security.login, then the user's details for the website."""
    with app_cursor() as cur:
        user_id = cur.callfunc("pkg_security.login", int, [username, password])
        cur.execute(
            """SELECT user_id, username, full_name, role_code, student_id, instructor_id
               FROM   app_users WHERE user_id = :id""",
            {"id": user_id},
        )
        row = _frame(cur).iloc[0].to_dict()
        cur.connection.commit()
        return row


@retry_after_recompile
def plsql_number(expression: str) -> float:
    """Read a PL/SQL constant such as pkg_rules.c_max_credits_per_term."""
    if not re.fullmatch(r"[a-z_]+\.[a-z_]+", expression):
        raise ArmsError("Not a constant name.")
    with app_cursor() as cur:
        out = cur.var(float)
        cur.execute(f"BEGIN :v := {expression}; END;", {"v": out})
        return out.getvalue()


# ----------------------------------------------------------------------
# AI_READER: read-only access for the AI assistant
# ----------------------------------------------------------------------
MAX_AI_ROWS = 200


def ai_catalog() -> str:
    """The v_ai_* views and their columns, as AI_READER sees them."""
    conn = _ai_connect()
    try:
        with conn.cursor() as cur:
            cur.execute(
                """SELECT c.table_name, t.comments, c.column_name, c.data_type
                   FROM   all_tab_columns c
                   LEFT JOIN all_tab_comments t
                          ON t.owner = c.owner AND t.table_name = c.table_name
                   WHERE  c.owner = :owner AND c.table_name LIKE 'V\\_AI\\_%' ESCAPE '\\'
                   ORDER  BY c.table_name, c.column_id""",
                {"owner": schema()},
            )
            rows = cur.fetchall()
    finally:
        _pool("ai").release(conn)
    lines: list[str] = []
    current = None
    for table, comment, column, dtype in rows:
        if table != current:
            current = table
            lines.append(f"\n{table.lower()}: {comment or ''}".rstrip())
        lines.append(f"  - {column.lower()} ({dtype.lower()})")
    if not lines:
        raise ArmsError("AI_READER cannot see any v_ai_* view. Run 15_ai_reader_grants.sql.")
    return "\n".join(lines).strip()


def _ai_connect() -> oracledb.Connection:
    try:
        conn = _pool("ai").acquire()
    except oracledb.Error as e:
        raise friendly(e) from None
    conn.call_timeout = 15000  # ms: a runaway query is stopped
    return conn


def ai_select(sql: str) -> pd.DataFrame:
    """Run one already-checked SELECT as AI_READER, at most MAX_AI_ROWS rows."""
    conn = _ai_connect()
    try:
        with conn.cursor() as cur:
            cur.execute(f"SELECT * FROM ({sql}) FETCH FIRST {MAX_AI_ROWS} ROWS ONLY")
            return _frame(cur)
    except oracledb.Error as e:
        raise friendly(e) from None
    finally:
        conn.rollback()
        _pool("ai").release(conn)

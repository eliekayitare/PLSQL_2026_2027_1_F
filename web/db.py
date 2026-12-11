"""Oracle access layer (python-oracledb, thin mode).

* Credentials come from environment variables only.
* fetch_all() accepts read-only SELECT/WITH statements with bind variables only.
* app_connection() calls the EXISTING procedure SET_CURRENT_APP_USER on the same
  connection used for the work (so Oracle audit triggers see the right user) and
  clears the identifier before the connection returns to the pool.
This module never creates, alters or drops anything.
"""
import logging
import os
import re
from contextlib import contextmanager

import oracledb
from dotenv import load_dotenv

load_dotenv()  # read .env for every entry point (app, selftest, set_password)

log = logging.getLogger(__name__)
_pool = None
_PLACEHOLDERS = {"", "CHANGE_ME"}

_FORBIDDEN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|EXECUTE|CALL|BEGIN)\b|;",
    re.IGNORECASE,
)


class DatabaseUnavailable(Exception):
    """Raised with a safe, user-presentable message (no internals)."""


class AppUserRejected(DatabaseUnavailable):
    """SET_CURRENT_APP_USER refused the user (inactive or unknown)."""


def assert_read_only(sql):
    s = sql.strip()
    if not re.match(r"(SELECT|WITH)\b", s, re.IGNORECASE) or _FORBIDDEN.search(s):
        raise ValueError("Only single read-only SELECT statements are allowed here.")


def _dsn():
    return os.environ.get("ORACLE_DSN", "").strip()


def is_configured():
    return (
        os.environ.get("ORACLE_USER", "") not in _PLACEHOLDERS
        and os.environ.get("ORACLE_PASSWORD", "") not in _PLACEHOLDERS
        and bool(_dsn())
    )


def _ora_code(exc):
    try:
        return exc.args[0].code
    except Exception:
        return None


def _friendly(exc):
    code = _ora_code(exc)
    text = str(exc)
    if code == 1017 or "ORA-01017" in text:
        return "Oracle rejected the ORACLE_USER / ORACLE_PASSWORD in .env."
    if code in (12541, 12514, 12154, 12170) or any(k in text for k in ("ORA-12541", "ORA-12514", "ORA-12154", "DPY-6005", "DPY-6001")):
        return "Cannot reach Oracle. Check that Oracle is running and ORACLE_DSN in .env is correct."
    return "The database returned an error (details are in the server log)."


def init_pool():
    """Create the pool if settings exist. Never raises; returns the pool or None."""
    global _pool
    if _pool is not None:
        return _pool
    if not is_configured():
        log.warning("Oracle is not configured (.env still has placeholders).")
        return None
    try:
        _pool = oracledb.create_pool(
            user=os.environ["ORACLE_USER"],
            password=os.environ["ORACLE_PASSWORD"],
            dsn=_dsn(),
            min=1, max=5, increment=1,
        )
        log.info("Oracle connection pool created.")
    except oracledb.Error as exc:
        log.error("Oracle pool creation failed: %s", exc)
        _pool = None
    return _pool


def _require_pool():
    if not is_configured():
        raise DatabaseUnavailable("Oracle is not configured. Fill in ORACLE_USER, ORACLE_PASSWORD and ORACLE_DSN in .env.")
    pool = init_pool()
    if pool is None:
        raise DatabaseUnavailable("Cannot reach Oracle. Check that Oracle is running and the .env settings are correct.")
    return pool


@contextmanager
def plain_connection():
    """Connection without an application user (login lookup, health checks)."""
    pool = _require_pool()
    try:
        conn = pool.acquire()
    except oracledb.Error as exc:
        log.error("Acquire failed: %s", exc)
        raise DatabaseUnavailable(_friendly(exc))
    try:
        yield conn
    except oracledb.Error as exc:
        log.error("Database error: %s", exc)
        raise DatabaseUnavailable(_friendly(exc))
    finally:
        try:
            conn.rollback()
        finally:
            pool.release(conn)


@contextmanager
def app_connection(username):
    """Connection acting as `username` via the existing SET_CURRENT_APP_USER."""
    pool = _require_pool()
    try:
        conn = pool.acquire()
    except oracledb.Error as exc:
        log.error("Acquire failed: %s", exc)
        raise DatabaseUnavailable(_friendly(exc))
    try:
        try:
            with conn.cursor() as cur:
                cur.callproc("SET_CURRENT_APP_USER", [username])
        except oracledb.Error as exc:
            log.warning("SET_CURRENT_APP_USER rejected %s: %s", username, exc)
            raise AppUserRejected("Your account is inactive or no longer exists.")
        yield conn
    except oracledb.Error as exc:
        log.error("Database error: %s", exc)
        raise DatabaseUnavailable(_friendly(exc))
    finally:
        try:
            conn.rollback()  # no-op after an explicit commit
            with conn.cursor() as cur:
                cur.callproc("DBMS_SESSION.CLEAR_IDENTIFIER")
        except Exception as exc:  # never leak an identity into the pool
            log.error("Could not clear client identifier: %s", exc)
            try:
                conn.close()
            except Exception:
                pass
        else:
            pool.release(conn)


def fetch_all(sql, params=None, conn=None):
    """Run a read-only, parameterised SELECT. Returns a list of dicts (lower-case keys)."""
    assert_read_only(sql)

    def _run(c):
        with c.cursor() as cur:
            cur.execute(sql, params or {})
            cols = [d[0].lower() for d in cur.description]
            return [dict(zip(cols, row)) for row in cur.fetchall()]

    if conn is not None:
        return _run(conn)
    with plain_connection() as c:
        return _run(c)


def test_connection():
    """Read-only connectivity check -> (ok, message)."""
    try:
        rows = fetch_all("SELECT 1 AS ok FROM DUAL")
        return (rows[0]["ok"] == 1), "Connected to Oracle."
    except DatabaseUnavailable as exc:
        return False, str(exc)


# ---------------------------------------------------------------------------------------------
# Controlled WRITE helpers (Stage 2). Only INSERT / UPDATE with bind variables. No DELETE, no DDL.
# Callers use:  with db.app_connection(user) as conn: db.execute(conn, ...); conn.commit()
# ---------------------------------------------------------------------------------------------
_WRITE_START = re.compile(r"(INSERT|UPDATE)\b", re.IGNORECASE)
_WRITE_FORBIDDEN = re.compile(r"\b(DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|EXECUTE|CALL|BEGIN)\b|;", re.IGNORECASE)

CONSTRAINT_MESSAGES = {
    "CHK_ACTION_DATES": "The due date cannot be earlier than the assigned date.",
    "CHK_ACTION_STATUS": "That corrective-action status is not allowed.",
    "CHK_FINDING_SEVERITY": "That severity is not allowed (LOW, MEDIUM, HIGH, CRITICAL).",
    "CHK_FINDING_STATUS": "That finding status is not allowed (OPEN, RESOLVED, CLOSED).",
    "CHK_FINDING_ACTION": "Corrective action required must be Yes or No.",
    "CHK_INSPECTION_STATUS": "That inspection status is not allowed.",
    "CHK_INSPECTION_RESULT": "That overall result is not allowed (COMPLIANT, NON_COMPLIANT, CONDITIONAL).",
    "CHK_FOLLOWUP_RESULT": "That follow-up result is not allowed.",
    "CHK_SCHEDULE_STATUS": "That schedule status is not allowed.",
    "CHK_CHECKLIST_RESULT": "That checklist result is not allowed (PASS, FAIL, NOT_APPLICABLE).",
    "UQ_EMPLOYEE_NUMBER": "That employee number is already registered.",
    "UQ_INSPECTOR_USER": "That user is already registered as an inspector.",
    "UQ_APP_USERS_USERNAME": "That username already exists.",
}


class WriteError(Exception):
    """A rejected write. `message` is safe to show to the user."""

    def __init__(self, message):
        super().__init__(message)
        self.message = message


def friendly_write_error(exc):
    text = str(exc)
    code = _ora_code(exc)
    m = re.search(r"\(([A-Z0-9_$#]+\.)?([A-Z0-9_$#]+)\)", text)
    name = m.group(2) if m else None
    if name in CONSTRAINT_MESSAGES:
        return CONSTRAINT_MESSAGES[name]
    if code == 2291 or "ORA-02291" in text:
        return "A linked record does not exist (the value refers to something that is not in the database)."
    if code == 2292 or "ORA-02292" in text:
        return "This record cannot be changed because other records depend on it."
    if code == 1 or "ORA-00001" in text:
        return "A record with the same unique value already exists."
    if code in (2290, 2299) or "ORA-02290" in text:
        return "The database rejected the values because they break a rule" + (f" ({name})." if name else ".")
    m2 = re.search(r"ORA-20\d{3}:\s*([^\n]+)", text)
    if m2:
        return m2.group(1).strip()
    if code in (12899,) or "ORA-12899" in text:
        return "A value is too long for its database column."
    return "The database could not save the change (details are in the server log)."


def assert_write_allowed(sql):
    s = sql.strip()
    if not _WRITE_START.match(s) or _WRITE_FORBIDDEN.search(s):
        raise ValueError("Only single INSERT or UPDATE statements are allowed here.")


def execute(conn, sql, params=None):
    """Run one INSERT/UPDATE with bind variables. Returns the number of rows changed."""
    assert_write_allowed(sql)
    try:
        with conn.cursor() as cur:
            cur.execute(sql, params or {})
            return cur.rowcount
    except oracledb.Error as exc:
        log.error("Write failed: %s", exc)
        raise WriteError(friendly_write_error(exc))


def insert_returning(conn, sql, params, new_id_name="new_id"):
    """INSERT ... RETURNING <id column> INTO :new_id  ->  the new identity value."""
    assert_write_allowed(sql)
    try:
        with conn.cursor() as cur:
            out = cur.var(oracledb.DB_TYPE_NUMBER)
            cur.execute(sql, dict(params, **{new_id_name: out}))
            val = out.getvalue()
            val = val[0] if isinstance(val, (list, tuple)) else val
            return int(val)
    except oracledb.Error as exc:
        log.error("Insert failed: %s", exc)
        raise WriteError(friendly_write_error(exc))


def call_risk(conn, inspection_id):
    """Run the EXISTING procedure CALCULATE_INSPECTION_RISK (it enforces DATA ANALYST itself and does not commit).
    Returns (score, level)."""
    try:
        with conn.cursor() as cur:
            score = cur.var(oracledb.DB_TYPE_NUMBER)
            level = cur.var(oracledb.DB_TYPE_VARCHAR, 20)
            cur.callproc("CALCULATE_INSPECTION_RISK", [inspection_id, score, level])
            return float(score.getvalue()), str(level.getvalue())
    except oracledb.Error as exc:
        log.error("CALCULATE_INSPECTION_RISK failed: %s", exc)
        raise WriteError(friendly_write_error(exc))

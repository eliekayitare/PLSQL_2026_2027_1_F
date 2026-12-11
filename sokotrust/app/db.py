"""
Database access layer for the SokoTrust Streamlit app.

Rules followed here:
* The app connects as SOKO_APP, which can only EXECUTE packages and SELECT
  views. Every change goes through a PL/SQL package (business logic stays in
  Oracle); this module never builds INSERT/UPDATE/DELETE statements.
* One connection per Streamlit session, so the Oracle application context
  (who is acting) belongs to that user only.
* Each package call is its own transaction: COMMIT on success, ROLLBACK on
  error, and the Oracle error text (ORA-200xx) is shown to the user.
"""
import os
import re

import oracledb
import pandas as pd
import streamlit as st

DSN = os.getenv("SOKO_DB_DSN", "localhost:1521/FREEPDB1")
APP_USER = os.getenv("SOKO_APP_USER", "soko_app")
APP_PASSWORD = os.getenv("SOKO_APP_PASSWORD", "SokoApp#2026")
AI_USER = os.getenv("SOKO_AI_USER", "soko_ai")
AI_PASSWORD = os.getenv("SOKO_AI_PASSWORD", "SokoAI#2026")
SCHEMA = os.getenv("SOKO_SCHEMA", "SOKOTRUST")


def _connect(user, password):
    conn = oracledb.connect(user=user, password=password, dsn=DSN)
    with conn.cursor() as cur:
        cur.execute(f"ALTER SESSION SET CURRENT_SCHEMA = {SCHEMA}")
    return conn


def conn():
    """Application connection (SOKO_APP) kept for the whole Streamlit session."""
    c = st.session_state.get("_conn")
    if c is None:
        c = _connect(APP_USER, APP_PASSWORD)
        st.session_state["_conn"] = c
    else:
        try:
            c.ping()
        except Exception:
            c = _connect(APP_USER, APP_PASSWORD)
            st.session_state["_conn"] = c
    return c


def ai_conn():
    """Read-only connection used by the AI assistant (SOKO_AI)."""
    c = st.session_state.get("_ai_conn")
    if c is None:
        c = _connect(AI_USER, AI_PASSWORD)
        st.session_state["_ai_conn"] = c
    return c


def query(sql, params=None, connection=None):
    """Run a SELECT and return a DataFrame with lower-case column names."""
    c = connection or conn()
    with c.cursor() as cur:
        cur.arraysize = cur.prefetchrows = 2000      # fewer round trips for long lists
        cur.execute(sql, params or {})
        cols = [d[0].lower() for d in cur.description]
        rows = cur.fetchall()
    return pd.DataFrame(rows, columns=cols)


@st.cache_data(ttl=60, show_spinner="Loading data...")
def cached(sql, params=None):
    """query() with a one-minute memory, for lists and statistics that several screens reuse.

    Every successful change made in the app empties it, so users see the effect of their actions.
    The key is the SQL plus its parameters: per-user queries must bind the user's id.
    """
    return query(sql, params)


def scalar(sql, params=None):
    df = query(sql, params)
    return None if df.empty else df.iloc[0, 0]


def friendly(err):
    """Turn 'ORA-20010: Rule 1: ...' (plus stack lines) into one readable sentence."""
    text = str(err)
    m = re.search(r"ORA-(20\d{3}): (.*?)(?:\nORA-|\Z)", text, re.S)
    if m:
        return m.group(2).strip()
    first = text.splitlines()[0] if text else "Unknown error"
    return first


def call(kind, name, *args, returns=int):
    """Call a package procedure/function in its own transaction.

    kind: 'proc' or 'func'. Returns (ok, value_or_message).
    """
    c = conn()
    try:
        with c.cursor() as cur:
            if kind == "func":
                value = cur.callfunc(name, returns, list(args))
            else:
                cur.callproc(name, list(args))
                value = None
        c.commit()
        return True, value
    except oracledb.DatabaseError as e:
        c.rollback()
        return False, friendly(e)


def transaction(work):
    """Run several package calls as ONE transaction: all succeed or none does.

    work(cursor) makes the calls. Returns (ok, value_or_message) like call().
    """
    c = conn()
    try:
        with c.cursor() as cur:
            value = work(cur)
        c.commit()
        return True, value
    except oracledb.DatabaseError as e:
        c.rollback()
        return False, friendly(e)


def finish(ok, value, success):
    """Show the result of a change. On success the page reloads with fresh data and the
    message appears at the top; on failure Oracle's explanation is shown in place."""
    if not ok:
        st.error(value, icon=":material/error:")
        return
    st.session_state.flash = success.format(value=value)
    cached.clear()
    st.rerun()


def act(kind, name, *args, success="Done.", returns=int):
    """Call a package and show the outcome."""
    finish(*call(kind, name, *args, returns=returns), success)

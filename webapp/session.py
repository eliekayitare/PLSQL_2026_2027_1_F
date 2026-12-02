"""Who is signed in, and their own database connection (Phase 11).

Why one Oracle connection PER signed-in user: the database decides what a
user may do from the identity stamped on the SESSION by TIS_AUTH_PKG.login
(CLIENT_IDENTIFIER, read by TIS_SECURITY_PKG.authorize). A shared or cached
connection would let one user act under another user's identity, so the
connection lives in this browser session's st.session_state only - never in
st.cache_resource, which is shared by everyone.

Signing out (or a dropped connection) clears the identity in Oracle and in
the app.
"""

from __future__ import annotations

import oracledb
import streamlit as st

from database.auth import LoginError, SignedInUser, login, logout
from database.connection import get_connection

_CONN = "tis_conn"
_USER = "tis_user"


def sign_in(username: str, password: str) -> SignedInUser:
    """Open this session's connection and sign it in. Raises LoginError."""
    sign_out()                                      # never reuse an older identity
    conn = get_connection("app")
    try:
        user = login(conn, username, password)
    except BaseException:
        conn.close()
        raise
    st.session_state[_CONN] = conn
    st.session_state[_USER] = user
    return user


def sign_out() -> None:
    conn = st.session_state.pop(_CONN, None)
    st.session_state.pop(_USER, None)
    if conn is not None:
        try:
            logout(conn)
        except oracledb.Error:
            pass                                    # the connection may already be gone
        finally:
            try:
                conn.close()
            except oracledb.Error:
                pass


def current_user() -> SignedInUser | None:
    """The signed-in user, or None. A dead connection signs the user out."""
    conn = st.session_state.get(_CONN)
    if conn is None:
        return None
    try:
        conn.ping()
    except oracledb.Error:
        sign_out()
        st.session_state["tis_notice"] = "Your session with the database ended. Please sign in again."
        return None
    return st.session_state.get(_USER)


def user_connection() -> oracledb.Connection:
    """The signed-in user's connection: every write goes through it."""
    conn = st.session_state.get(_CONN)
    if conn is None:
        raise LoginError(20002, "Please sign in first.")
    return conn

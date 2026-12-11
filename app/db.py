"""Database access for the website and the notebook.

Every business action is a PL/SQL call. This file only opens connections,
calls the packages and turns Oracle errors into readable messages.
It holds no business rules.
"""

import os
import re

import oracledb
import pandas as pd
from dotenv import load_dotenv

load_dotenv()
DSN = os.getenv("DB_DSN", "localhost:1521/XEPDB1")


class PlsqlError(Exception):
    """A rule or access error raised by PL/SQL; its text is shown to the user."""


def get_conn(user=None, password=None):
    """ Open a connection. With no arguments it uses the project schema from .env"""
    return oracledb.connect(
        user=user or os.environ["DB_USER"],
        password=password or os.environ["DB_PASSWORD"],
        dsn=DSN
    )

def clean_error(err):
    """Keep only the PL/SQL message, e.g. 'Score must be between 0 and 100'."""
    text = str(err)
    match = re.search(r"ORA-20\d{3}: (.*)", text)
    if match:
        return match.group(1).strip()
    return " ".join(line.strip() for line in text.split("\n")[:2])   # first two lines hold the real cause


def call_proc(conn, name, *args):
    """Run a PL/SQL procedure and commit. On any error: roll back and raise PlsqlError."""
    try:
        with conn.cursor() as cur:
            cur.callproc(name, list(args))
        conn.commit()
    except oracledb.DatabaseError as err:
        conn.rollback()
        raise PlsqlError(clean_error(err)) from err


def call_func(conn, name, return_type, *args):
    """Run a PL/SQL function that returns one value (for example the role of a user)."""
    try:
        with conn.cursor() as cur:
            return cur.callfunc(name, return_type, list(args))
    except oracledb.DatabaseError as err:
        conn.rollback()
        raise PlsqlError(clean_error(err)) from err


def query(conn, name, *args):
    """Call a package function that returns a REF CURSOR and give back a DataFrame."""
    try:
        with conn.cursor() as cur:
            rc = cur.callfunc(name, oracledb.DB_TYPE_CURSOR, list(args))
            rows = rc.fetchall()
            columns = [d[0].lower() for d in rc.description]
        return pd.DataFrame(rows, columns=columns)
    except oracledb.DatabaseError as err:
        raise PlsqlError(clean_error(err)) from err

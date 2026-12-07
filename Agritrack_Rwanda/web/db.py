"""
AgriTrack Rwanda - web/db.py
Everything the website needs to talk to Oracle.

The website connects as AGRITRACK_WEB, which can only run packages.
Each web request gets its own fresh database session, so one person's
login can never leak into another person's request.
"""
import os

import oracledb
from dotenv import load_dotenv
from flask import g

load_dotenv()

# read CLOB columns (e.g. AI answers) as normal text
oracledb.defaults.fetch_lobs = False


def get_db():
    """The database connection for this request (opened on first use)."""
    if "db" not in g:
        g.db = oracledb.connect(
            user=os.getenv("DB_USER"),
            password=os.getenv("DB_PASSWORD"),
            dsn=os.getenv("DB_DSN"),
        )
        # use AGRITRACK's package names without writing "agritrack." each time
        # (this gives no extra rights: the tables are still closed)
        g.db.cursor().execute("ALTER SESSION SET CURRENT_SCHEMA = agritrack")
    return g.db


def close_db(_error=None):
    """Called by Flask at the end of every request."""
    db = g.pop("db", None)
    if db is not None:
        db.close()


def oracle_message(error):
    """
    Turn an Oracle error into the short, clear sentence for the user.
    'ORA-20004: Access denied: ANALYST cannot ...\\nORA-06512: at ...'
      -> 'Access denied: ANALYST cannot ...'
    A programming error (ORA-06550 + PLS-xxxxx) shows its PLS line,
    e.g. "component 'DISTRICT_LIST' must be declared".
    """
    text = error.args[0].message if error.args else str(error)
    lines = [line.strip() for line in text.splitlines() if line.strip()]
    first_line = lines[0] if lines else str(error)
    if first_line.startswith("ORA-06550"):
        pls = next((line for line in lines if line.startswith("PLS-")), None)
        if pls:
            return "Database code problem: " + pls.split(": ", 1)[-1]
    if first_line.startswith("ORA-") and ": " in first_line:
        return first_line.split(": ", 1)[1]
    return first_line


def report(function_name, *args):
    """
    Run a package function that returns a SYS_REFCURSOR and give back
    a list of rows, each row a dict:  [{'CROP_NAME': 'Maize', 'TONNES': 35679.4}, ...]
    Extra arguments are passed to the function, e.g.
        report("pkg_harvest.farmer_plots", 8765)
    """
    cur = get_db().cursor()
    result = cur.callfunc(function_name, oracledb.DB_TYPE_CURSOR, list(args))
    columns = [col[0] for col in result.description]
    return [dict(zip(columns, row)) for row in result.fetchall()]
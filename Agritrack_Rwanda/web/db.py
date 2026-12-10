"""
AgriTrack Rwanda - web/db.py
Everything the website needs to talk to Oracle.

Two doors into Oracle:
  AGRITRACK_WEB     staff pages: can only run the packages, which check
                    the logged-in user's role (get_db, report)
  AGRITRACK_PUBLIC  the public home page and the AI: can only SELECT
                    from the V_PUB_* views (get_public_db, public_query)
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


def get_public_db():
    """The read-only connection for this request (AGRITRACK_PUBLIC)."""
    if "public_db" not in g:
        g.public_db = oracledb.connect(
            user=os.getenv("PUBLIC_USER", "agritrack_public"),
            password=os.getenv("PUBLIC_PASSWORD"),
            dsn=os.getenv("DB_DSN"),
        )
        g.public_db.call_timeout = 15000            # no query may run longer than 15 s
        g.public_db.cursor().execute("ALTER SESSION SET CURRENT_SCHEMA = agritrack")
    return g.public_db


def public_query(sql, params=None, max_rows=None):
    """
    Run a SELECT on the public views; rows come back as dicts, like report().
        public_query("SELECT * FROM v_pub_model")
        public_query("... WHERE crop_id = :c", {"c": 5})
    """
    cur = get_public_db().cursor()
    cur.execute(sql, params or {})
    columns = [col[0] for col in cur.description]
    rows = cur.fetchmany(max_rows) if max_rows else cur.fetchall()
    return [dict(zip(columns, row)) for row in rows]


def close_db(_error=None):
    """Called by Flask at the end of every request."""
    for name in ("db", "public_db"):
        db = g.pop(name, None)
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
"""Small helpers to call the PL/SQL packages from the website.

The website never reads or writes tables directly. It only calls package
procedures and functions; every rule (role, active account, own country,
business rules) is checked inside PL/SQL. When PL/SQL raises an error,
OracleError carries the clear message (e.g. "ORA-20104: Access denied ...")
so the page can show it to the user.
"""
import oracledb
import pandas as pd


class OracleError(Exception):
    """An error raised by PL/SQL, with a message fit to show the user."""


def connect(settings: dict) -> oracledb.Connection:
    o = settings["oracle"]
    return oracledb.connect(user=o["app_user"], password=o["app_password"], dsn=o["dsn"])


def _clean_message(e: oracledb.DatabaseError) -> str:
    """Keep the first line (e.g. 'ORA-20104: Access denied ...')."""
    return str(e).splitlines()[0]


def call_function(conn, name: str, *args) -> pd.DataFrame:
    """Call a PL/SQL function that returns a SYS_REFCURSOR; return a table."""
    try:
        with conn.cursor() as cur:
            ref = cur.callfunc(name, oracledb.DB_TYPE_CURSOR, list(args))
            columns = [d[0].lower() for d in ref.description]
            rows = ref.fetchall()
        return pd.DataFrame(rows, columns=columns)
    except oracledb.DatabaseError as e:
        raise OracleError(_clean_message(e)) from e


def call_procedure(conn, name: str, *args) -> list[str]:
    """Call a PL/SQL procedure; return what it printed with DBMS_OUTPUT."""
    try:
        with conn.cursor() as cur:
            cur.callproc("dbms_output.enable", [None])
            cur.callproc(name, list(args))
            lines = []
            line = cur.var(str)
            status = cur.var(int)
            while True:
                cur.callproc("dbms_output.get_line", (line, status))
                if status.getvalue() != 0:
                    break
                lines.append(line.getvalue() or "")
        return lines
    except oracledb.DatabaseError as e:
        conn.rollback()
        raise OracleError(_clean_message(e)) from e


def report(conn, username: str, report_name: str,
           cancer: str | None = None, country: str | None = None) -> pd.DataFrame:
    """Shortcut for cm_report_pkg.get_report."""
    return call_function(conn, "cm_report_pkg.get_report", username, report_name, cancer, country)

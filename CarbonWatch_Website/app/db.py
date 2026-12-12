"""
Database helper for CarbonWatch RW (Streamlit Option A).
Uses python-oracledb in thin mode so no Oracle Instant Client is required
when moving the project to another computer.
"""
import os
import re
import pandas as pd
import oracledb
from dotenv import load_dotenv

load_dotenv()


def get_db_config(overrides=None):
    cfg = {
        "host": os.getenv("ORACLE_HOST", "localhost"),
        "port": int(os.getenv("ORACLE_PORT", "1521")),
        "service": os.getenv("ORACLE_SERVICE", "XEPDB1"),
        "user": os.getenv("ORACLE_USER", "lecturer"),
        "password": os.getenv("ORACLE_PASSWORD", "lecturer"),
    }
    if overrides:
        for k, v in overrides.items():
            if v is not None and str(v).strip() != "":
                cfg[k] = int(v) if k == "port" else v
    return cfg


def get_connection(overrides=None):
    cfg = get_db_config(overrides)
    dsn = oracledb.makedsn(cfg["host"], cfg["port"], service_name=cfg["service"])
    return oracledb.connect(user=cfg["user"], password=cfg["password"], dsn=dsn)


def format_oracle_error(exc: Exception) -> str:
    """Extract a clean, readable Oracle PL/SQL custom error message."""
    msg = str(exc)
    # Strip internal stack trace after ORA-06512 for cleaner UI display while keeping ORA code
    lines = [line.strip() for line in msg.splitlines() if line.strip()]
    primary = lines[0] if lines else msg
    match = re.search(r"(ORA-\d{5}:\s*[^\n]+)", primary)
    return match.group(1) if match else primary


def test_connection(overrides=None):
    try:
        with get_connection(overrides) as conn:
            with conn.cursor() as cur:
                cur.execute("SELECT SYS_CONTEXT('USERENV', 'CON_NAME'), USER FROM dual")
                row = cur.fetchone()
                return True, f"Connected to {row[0]} as {row[1]}"
    except Exception as exc:
        return False, format_oracle_error(exc)


def fetch_df(sql: str, params=None, overrides=None) -> pd.DataFrame:
    with get_connection(overrides) as conn:
        with conn.cursor() as cur:
            cur.execute(sql, params or {})
            cols = [col[0].lower() for col in cur.description]
            rows = cur.fetchall()
            return pd.DataFrame(rows, columns=cols)


def call_refcursor_proc(proc_name: str, leading_args=None, overrides=None):
    """Call a PL/SQL procedure whose last parameter is OUT SYS_REFCURSOR."""
    args = list(leading_args or [])
    try:
        with get_connection(overrides) as conn:
            with conn.cursor() as cur:
                ref_cur = conn.cursor()
                cur.callproc(proc_name, args + [ref_cur])
                cols = [col[0].lower() for col in ref_cur.description]
                rows = ref_cur.fetchall()
                ref_cur.close()
                return pd.DataFrame(rows, columns=cols), None
    except Exception as exc:
        return pd.DataFrame(), format_oracle_error(exc)


def call_proc(proc_name: str, args=None, overrides=None):
    """Call a PL/SQL procedure (no SYS_REFCURSOR) and return (True, None) or (False, error_msg)."""
    try:
        with get_connection(overrides) as conn:
            with conn.cursor() as cur:
                cur.callproc(proc_name, list(args or []))
                return True, None
    except Exception as exc:
        return False, format_oracle_error(exc)


def call_proc_with_out(proc_name: str, in_args=None, out_types=None, overrides=None):
    """Call a PL/SQL procedure with IN arguments followed by OUT variables."""
    try:
        with get_connection(overrides) as conn:
            with conn.cursor() as cur:
                out_vars = [cur.var(t) for t in (out_types or [])]
                cur.callproc(proc_name, list(in_args or []) + out_vars)
                return [v.getvalue() for v in out_vars], None
    except Exception as exc:
        return None, format_oracle_error(exc)

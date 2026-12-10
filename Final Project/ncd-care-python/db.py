"""Database helpers for NCD-CARE. Passwords are never stored in files."""
import os
import getpass
import oracledb

DEFAULT_DSN = "127.0.0.1:1521/freepdb1"


def connect():
    user = os.environ.get("NCD_DB_USER", "ncd_care")
    password = os.environ.get("NCD_DB_PASSWORD") or getpass.getpass(f"Password for {user}: ")
    dsn = os.environ.get("NCD_DB_DSN", DEFAULT_DSN)
    return oracledb.connect(user=user, password=password, dsn=dsn)


def app_login(conn, email, password=None):
    """Application login; keep using the SAME connection afterwards."""
    password = password or os.environ.get("NCD_APP_PASSWORD") or getpass.getpass(f"App password for {email}: ")
    cur = conn.cursor()
    out = cur.var(int)
    cur.execute("begin :r := ncd_security_pkg.login(:e, :p); end;", r=out, e=email, p=password)
    return out.getvalue()


def app_logout(conn):
    conn.cursor().execute("begin ncd_security_pkg.logout; end;")


def connect_ai():
    """Read-only connection of the assistant (user ai_reader, select on the v_ai_* views only). None if no password is set."""
    password = os.environ.get("NCD_AI_PASSWORD")
    if not password:
        return None
    dsn = os.environ.get("NCD_DB_DSN", DEFAULT_DSN)
    return oracledb.connect(user="ai_reader", password=password, dsn=dsn)

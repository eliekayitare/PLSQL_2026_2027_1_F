import re
import oracledb
import pandas as pd
import config


def app_connection():
    return oracledb.connect(user=config.APP_USER, password=config.APP_PASSWORD, dsn=config.DB_DSN)


def reader_connection():
    return oracledb.connect(user=config.AI_USER, password=config.AI_PASSWORD, dsn=config.DB_DSN)


def login(email, password):
    conn = app_connection()
    try:
        cur = conn.cursor()
        user_id = cur.callfunc("owner.pkg_auth.login", oracledb.NUMBER, [email, password])
        return int(user_id)
    finally:
        conn.close()


def whoami(user_id):
    conn = app_connection()
    try:
        cur = conn.cursor()
        name = cur.callfunc("owner.pkg_auth.get_name", oracledb.STRING, [user_id])
        role = cur.callfunc("owner.pkg_auth.get_role", oracledb.STRING, [user_id])
        return name, role
    finally:
        conn.close()


def call_procedure(name, params):
    conn = app_connection()
    try:
        cur = conn.cursor()
        cur.callproc("owner." + name, params)
        conn.commit()
    except oracledb.DatabaseError:
        conn.rollback()
        raise
    finally:
        conn.close()


def call_procedure_out(name, params):
    conn = app_connection()
    try:
        cur = conn.cursor()
        out_count = cur.var(oracledb.NUMBER)
        cur.callproc("owner." + name, params + [out_count])
        conn.commit()
        return int(out_count.getvalue())
    except oracledb.DatabaseError:
        conn.rollback()
        raise
    finally:
        conn.close()


def read_cursor(function_name, params):
    conn = app_connection()
    try:
        cur = conn.cursor()
        ref = cur.callfunc("owner.pkg_read." + function_name, oracledb.CURSOR, params)
        cols = [d[0] for d in ref.description]
        rows = ref.fetchall()
        return pd.DataFrame(rows, columns=cols)
    finally:
        conn.close()


def query_view(sql):
    conn = reader_connection()
    try:
        cur = conn.cursor()
        cur.execute(sql)
        cols = [d[0] for d in cur.description]
        rows = cur.fetchall()
        return pd.DataFrame(rows, columns=cols)
    finally:
        conn.close()


def clean_error(exc):
    text = str(exc)
    match = re.search(r"ORA-200\d\d:\s*(.*)", text)
    if match:
        return match.group(1).strip()
    return text.splitlines()[0].strip()
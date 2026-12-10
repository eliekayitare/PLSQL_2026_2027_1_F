"""The data layer: the only place the website talks to Oracle.

Everything goes through the owner's packages as the low-privilege app user, or reads the
safe views as the read-only ai user. Each call opens a fresh connection and closes it,
and every proc prefixes owner. so the database enforces the rules. The website itself
holds no business logic.
"""
import re
import oracledb
import pandas as pd
import config


# connection as the website user: can only execute owner's packages, no table access.
def app_connection():
    return oracledb.connect(user=config.APP_USER, password=config.APP_PASSWORD, dsn=config.DB_DSN)


# connection as the read-only ai user: can only select the safe views.
def reader_connection():
    return oracledb.connect(user=config.AI_USER, password=config.AI_PASSWORD, dsn=config.DB_DSN)


# checks a login through pkg_auth and returns the user id (raises on bad credentials).
def login(email, password):
    conn = app_connection()
    try:
        cur = conn.cursor()
        user_id = cur.callfunc("owner.pkg_auth.login", oracledb.NUMBER, [email, password])
        return int(user_id)
    finally:
        conn.close()


# returns the user's display name and role for the header and menu.
def whoami(user_id):
    conn = app_connection()
    try:
        cur = conn.cursor()
        name = cur.callfunc("owner.pkg_auth.get_name", oracledb.STRING, [user_id])
        role = cur.callfunc("owner.pkg_auth.get_role", oracledb.STRING, [user_id])
        return name, role
    finally:
        conn.close()


# runs an owner package procedure that changes data, committing or rolling back.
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


# same as call_procedure but for a proc with one out number (e.g. flag_offline count).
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


# calls a pkg_read function that returns rows and hands them back as a DataFrame.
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


# runs a plain select as the read-only ai user (used by the charts, forecast and ai).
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


# turns a raw oracle error into the short, friendly message (our ora-200xx text).
def clean_error(exc):
    text = str(exc)
    match = re.search(r"ORA-200\d\d:\s*(.*)", text)
    if match:
        return match.group(1).strip()
    return text.splitlines()[0].strip()
import os
import re
import oracledb
import pandas as pd

DB_USER = "DSMS_DEV"
DB_PASS = os.getenv("DSMS_DB_PASS", "DsSmPass2026")
DB_DSN = "localhost:1521/XEPDB1"


def get_conn():
    return oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)


def query_db(sql, params=None):
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.execute(sql, params or {})
            cols = [d[0] for d in cur.description]
            return pd.DataFrame(cur.fetchall(), columns=cols)


def get_packages():
    try:
        df = query_db("SELECT package_name, required_hours, price_rwf FROM packages ORDER BY price_rwf")
        if not df.empty:
            return [
                f"{r['PACKAGE_NAME']} ({int(r['REQUIRED_HOURS'])}h - {int(r['PRICE_RWF']):,} RWF)"
                for _, r in df.iterrows()
            ]
    except Exception:
        pass
    return ["Starter (10h - 150,000 RWF)", "Standard (20h - 280,000 RWF)", "Intensive (35h - 450,000 RWF)"]


def ask_ai(question: str) -> str:
    if re.search(r"\b(delete|drop|truncate|update|insert|alter|grant)\b", question, re.I):
        return "Blocked: write or delete SQL operations are not allowed."
    with get_conn() as conn:
        with conn.cursor() as cur:
            cur.callproc("dbms_output.enable", [1000000])
            cur.callproc("pkg_dsms_ai_assistant.ask_dsms", [question])
            lines, line, status = [], cur.var(str), cur.var(int)
            while True:
                cur.callproc("dbms_output.get_line", [line, status])
                if status.getvalue() != 0:
                    break
                lines.append(line.getvalue() or "")
            return "\n".join(lines).strip() or "No matching records found."
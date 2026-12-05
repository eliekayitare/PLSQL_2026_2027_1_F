import os
import re
import oracledb, pandas as pd, requests

MODEL = "qwen2.5:3b"
OLLAMA = "http://localhost:11434/api/chat"
OWNER = "wildlife"
ALLOWED = {"v_ask_alerts", "v_ask_monthly_sightings", "v_ask_rejections", "v_ask_top_protected"}
COLUMNS = {"alert_id", "species", "iucn_category", "status", "sighting_date", "province",
           "month_start", "sightings", "reason", "description", "rejected_rows"}
FORBIDDEN = re.compile(
    r"\b(insert|update|delete|drop|alter|create|grant|revoke|truncate|merge|exec|execute|"
    r"call|commit|rollback|dual|dbms_\w*|utl_\w*|all_\w+|user_\w+|dba_\w+|v\$\w+)\b", re.I)

SCHEMA = """You write ONE Oracle SQL SELECT statement. Use only these views:
v_ask_alerts(alert_id, species, iucn_category, status, sighting_date, province)
  status is OPEN, CONFIRMED or DISMISSED. iucn_category is CR, EN or VU.
  province is EASTERN, NORTHERN, SOUTHERN, WESTERN, KIGALI CITY, UNKNOWN AREA or UNMAPPED.
v_ask_monthly_sightings(month_start, sightings)   one row per month (month_start is a DATE)
v_ask_rejections(reason, description, rejected_rows)   rejected records per reason
v_ask_top_protected(species, iucn_category, sightings)   most sighted protected species, last year of data
Rules: Oracle syntax only (use FETCH FIRST n ROWS ONLY, never LIMIT). No semicolon.
Return ONLY the SQL, no explanation."""


def check_sql(raw):
    sql = raw.replace("```sql", "").replace("```", "").strip().rstrip(";").strip()
    if ";" in sql:
        raise ValueError("more than one statement")
    if "--" in sql or "/*" in sql:
        raise ValueError("comments are not allowed")
    if not re.match(r"(?is)^select\b", sql):
        raise ValueError("only SELECT is allowed")
    if FORBIDDEN.search(sql):
        raise ValueError("forbidden keyword or object")
    names = [t for t in re.findall(r"(?i)\b(?:from|join)\s+([\w.$]+)", sql)
             if t.lower() not in COLUMNS]
    if not names:
        raise ValueError("no view found")
    for t in names:
        if t.split(".")[-1].lower() not in ALLOWED:
            raise ValueError(f"'{t}' is not an allowed view")
    return re.sub(r"(?i)(?<![\w.])(v_ask_\w+)", OWNER + r".\1", sql)


def ollama(system, user):
    r = requests.post(OLLAMA, timeout=180, json={
        "model": MODEL, "stream": False, "options": {"temperature": 0},
        "messages": [{"role": "system", "content": system}, {"role": "user", "content": user}]})
    r.raise_for_status()
    return r.json()["message"]["content"].strip()


def ask(question):
    """Returns a dict: kind = refused | service | no_password | dberror | empty | one | many."""
    pw = os.environ.get("ASK_PW", "")
    if not pw:
        return {"kind": "no_password"}
    raw_sql = ""
    try:
        raw_sql = ollama(SCHEMA, question)
        sql = check_sql(raw_sql)
    except ValueError as e:
        return {"kind": "refused", "detail": str(e)}
    except requests.RequestException:
        return {"kind": "service"}
    try:
        conn = oracledb.connect(user="ASK_READER", password=pw, dsn="localhost:1521/xepdb1")
        cur = conn.cursor()
        cur.execute(f"SELECT * FROM ({sql}) FETCH FIRST 50 ROWS ONLY")
        cols = [c[0].lower() for c in cur.description]
        df = pd.DataFrame(cur.fetchall(), columns=cols)
        conn.close()
    except oracledb.Error as e:
        return {"kind": "dberror", "detail": str(e)}
    if df.empty:
        return {"kind": "empty", "sql": raw_sql}
    if df.shape == (1, 1):
        return {"kind": "one", "sql": raw_sql, "df": df}
    answer = ollama("Answer the question using ONLY the rows given. Do not add facts, do not guess. "
                    "If the rows do not answer the question, say so. Be brief and plain.",
                    f"Question: {question}\nRows (CSV):\n{df.to_csv(index=False)}")
    return {"kind": "many", "sql": raw_sql, "df": df, "answer": answer}
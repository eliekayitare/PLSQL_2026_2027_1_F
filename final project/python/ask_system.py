import os
import re
import oracledb, pandas as pd, requests, streamlit as st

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


st.set_page_config(page_title="Rwanda Wildlife Records", page_icon="🦍", layout="centered")
st.title("Rwanda Wildlife Records")
st.write("Look up alerts, rejected records and sightings.")

pw = os.environ.get("ASK_PW", "")

with st.form("search"):
    question = st.text_input("What would you like to know?",
                             placeholder="Example: How many alerts are still open?")
    go = st.form_submit_button("Search")

if go and question.strip():
    if not pw:
        st.error("The database password is not set. Set ASK_PW before starting the page.")
        st.stop()
    raw_sql = ""
    try:
        with st.spinner("Searching the records..."):
            raw_sql = ollama(SCHEMA, question)
        sql = check_sql(raw_sql)
    except ValueError as e:
        st.warning("This page can only look things up. It cannot change data "
                   "or answer questions outside the wildlife records.")
        with st.expander("Details"):
            st.write(str(e))
        st.stop()
    except requests.RequestException:
        st.error("The answer service is not running. Start Ollama and try again.")
        st.stop()
    try:
        conn = oracledb.connect(user="ASK_READER", password=pw, dsn="localhost:1521/xepdb1")
        cur = conn.cursor()
        cur.execute(f"SELECT * FROM ({sql}) FETCH FIRST 50 ROWS ONLY")
        cols = [c[0].lower() for c in cur.description]
        df = pd.DataFrame(cur.fetchall(), columns=cols)
        conn.close()
    except oracledb.Error as e:
        st.warning("I could not work that out. Please ask in a different way.")
        with st.expander("Details"):
            st.write(str(e))
        st.stop()

    if df.empty:
        st.info("There are no records for that question.")
    elif df.shape == (1, 1):
        st.subheader("Answer")
        st.write(f"{df.columns[0].replace('_', ' ').title()}: **{df.iat[0, 0]}**")
        with st.expander("Show the records behind this answer"):
            st.code(raw_sql, language="sql")
    else:
        with st.spinner("Preparing the answer..."):
            answer = ollama(
                "Answer the question using ONLY the rows given. Do not add facts, do not guess. "
                "If the rows do not answer the question, say so. Be brief and plain.",
                f"Question: {question}\nRows (CSV):\n{df.to_csv(index=False)}")
        st.subheader("Answer")
        st.write(answer)
        with st.expander("Show the records behind this answer"):
            st.dataframe(df, width="stretch")
            st.code(raw_sql, language="sql")
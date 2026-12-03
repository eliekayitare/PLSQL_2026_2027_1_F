"""
FootRef - "Ask the data"  (local AI, read-only)
Sharangabo Marvin Joseph - 29729 - INSY 8311

How it works
  1. You type a question in plain English.
  2. The local AI model (Ollama, on this laptop) writes ONE SELECT query.
  3. Our check: it must be a SELECT that reads only v_ai_ views.
  4. Oracle runs it as AI_READER, a user that can only read v_ai_ views.
  5. The AI turns the rows into a short answer. No rows = "no data".

Run:   streamlit run ai_app.py
Needs: Ollama running with MODEL below, Oracle XE on localhost,
       script 25_ai_reader.sql already run.
"""

import re

import oracledb
import requests
import streamlit as st

# ----------------------------------------------------------------------
# Settings
# ----------------------------------------------------------------------
DB_USER = "AI_READER"
DB_PASSWORD = "AiReader2026"
DB_DSN = "localhost:1521/XEPDB1"

MODEL = "qwen2.5-coder:3b"
OLLAMA_URL = "http://localhost:11434/api/chat"
MAX_ROWS = 30  # never send more rows than this to the AI

NO_DATA = ("I don't have that data. I can only answer from the views in this system: "
           "matches, cards, referee statistics, club and player discipline, "
           "referee-club card history and predicted cards for upcoming matches.")

# what one row of each view means (helps the small model pick the right view)
VIEW_NOTES = {
    "V_AI_MATCHES": "one row per match (score, referee, number of cards)",
    "V_AI_CARDS": "one row per card shown (count rows to get totals)",
    "V_AI_REFEREE_STATS": "one row per referee with 10+ matches, ALREADY totalled: do not GROUP BY",
    "V_AI_CLUB_DISCIPLINE": "one row per club per season, ALREADY totalled",
    "V_AI_PLAYER_DISCIPLINE": "one row per player, ALREADY totalled: do not GROUP BY",
    "V_AI_REFEREE_CLUB_BIAS": "one row per referee + club pair, with a bias_flag",
    "V_AI_UPCOMING": "one row per scheduled match, with predicted_cards",
}

SQL_RULES = """You write ONE Oracle SQL query that answers the user's question.
Use ONLY these views. Nothing else exists:
{schema}
Rules:
- Only SELECT. Oracle syntax: use FETCH FIRST n ROWS ONLY, never LIMIT.
- Views marked ALREADY totalled have one row per item: just ORDER BY, no GROUP BY.
- If you use GROUP BY, every selected column must be in the GROUP BY or inside COUNT/SUM/AVG.
- Compare names with UPPER(column) LIKE UPPER('%word%').
- Seasons are written like '2024/25'.
- Reply with the SQL only: no explanation, no ; at the end.
- If these views cannot answer the question, reply exactly: NO_DATA

Examples:
Q: Which 5 referees show the most cards per match?
SELECT referee, referee_country, matches, cards_per_match FROM v_ai_referee_stats ORDER BY cards_per_match DESC FETCH FIRST 5 ROWS ONLY
Q: Which club received the most red cards?
SELECT club, COUNT(*) AS red_cards FROM v_ai_cards WHERE card_type = 'RED' GROUP BY club ORDER BY red_cards DESC FETCH FIRST 1 ROWS ONLY
Q: How many cards are expected in the upcoming matches?
SELECT match_date, home_club, away_club, referee, predicted_cards FROM v_ai_upcoming ORDER BY match_date
Q: What is the weather in Kigali?
NO_DATA"""

MAX_TRIES = 3  # the model may correct its own query this many times

ANSWER_RULES = """You answer a football question in 1 to 3 plain sentences.
Use ONLY the database rows you are given. Never add facts that are not in the rows.
If the rows do not answer the question, say that you don't have that data.
End with the view name you used, like: (source: v_ai_cards)."""


# ----------------------------------------------------------------------
# Database (always as AI_READER)
# ----------------------------------------------------------------------
@st.cache_resource
def connect():
    con = oracledb.connect(user=DB_USER, password=DB_PASSWORD, dsn=DB_DSN)
    with con.cursor() as cur:
        # lets the AI write v_ai_cards instead of footref.v_ai_cards
        cur.execute("ALTER SESSION SET CURRENT_SCHEMA = FOOTREF")
    return con


def run_query(sql):
    """Run a SELECT, return (column names, at most MAX_ROWS rows)."""
    with connect().cursor() as cur:
        cur.execute(sql)
        cols = [d[0] for d in cur.description]
        rows = cur.fetchmany(MAX_ROWS)
    return cols, rows


def as_text(cols, rows):
    """Rows as simple text lines for the AI."""
    lines = [" | ".join(cols)]
    for r in rows:
        lines.append(" | ".join(str(v) for v in r))
    return "\n".join(lines)


@st.cache_data
def describe_views():
    """Columns + 2 example rows of every v_ai_ view = everything the AI may see."""
    views = {}
    with connect().cursor() as cur:
        cur.execute("""SELECT table_name, column_name, data_type
                       FROM   all_tab_columns
                       WHERE  owner = 'FOOTREF' AND table_name LIKE 'V\\_AI\\_%' ESCAPE '\\'
                       ORDER  BY table_name, column_id""")
        for view, col, dtype in cur:
            views.setdefault(view, []).append(f"{col} {dtype}")

    text = ""
    for view, cols in views.items():
        text += f"\n{view} -- {VIEW_NOTES.get(view, '')}\n  columns: {', '.join(cols)}\n"
        names, rows = run_query(f"SELECT * FROM {view} FETCH FIRST 2 ROWS ONLY")
        for r in rows:
            text += "  example: " + " | ".join(str(v) for v in r) + "\n"
    return text


# ----------------------------------------------------------------------
# The local AI (Ollama)
# ----------------------------------------------------------------------
def ask_model(system, user):
    reply = requests.post(OLLAMA_URL, timeout=300, json={
        "model": MODEL,
        "stream": False,
        "options": {"temperature": 0},  # same question -> same answer
        "messages": [{"role": "system", "content": system},
                     {"role": "user", "content": user}],
    })
    reply.raise_for_status()
    return reply.json()["message"]["content"].strip()


def clean_sql(text):
    """Keep only the query, even if the model wraps it in explanation text."""
    if "NO_DATA" in text.upper() and "SELECT" not in text.upper():
        return "NO_DATA"

    # 1. if there is a ```sql ... ``` block, keep only what is inside it
    block = re.search(r"```(?:sql)?\s*(.*?)```", text, flags=re.IGNORECASE | re.DOTALL)
    if block:
        text = block.group(1)

    # 2. start at the first SELECT or WITH (drops any sentence before it)
    start = re.search(r"\b(SELECT|WITH)\b", text, flags=re.IGNORECASE)
    if start:
        text = text[start.start():]

    # 3. stop at the first ; (drops any sentence after it)
    return text.split(";")[0].strip()


def is_safe(sql):
    """Our own check, BEFORE Oracle's: one SELECT that reads v_ai_ views only."""
    s = sql.upper()
    if not s.startswith(("SELECT", "WITH")) or ";" in s:
        return False
    if re.search(r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|GRANT|EXECUTE|BEGIN)\b", s):
        return False

    s = re.sub(r"EXTRACT\s*\([^)]*\)", "", s)                # EXTRACT(YEAR FROM ...) is not a table
    own_names = set(re.findall(r"\b([A-Z0-9_]+)\s+AS\s*\(", s))  # names made in a WITH part
    tables = re.findall(r"\b(?:FROM|JOIN)\s+([A-Z0-9_$.\"]+)", s)
    for t in tables:
        name = t.replace('"', "").split(".")[-1]
        if not name.startswith("V_AI_") and name not in own_names:
            return False
    return True


def answer(question):
    """Returns (answer text, SQL used or None, (cols, rows) or None)."""
    rules = SQL_RULES.format(schema=describe_views())

    prompt = question
    for attempt in range(MAX_TRIES):
        sql = clean_sql(ask_model(rules, prompt))
        if sql.upper().startswith("NO_DATA"):
            return NO_DATA, None, None
        if not is_safe(sql):
            return "I can only read the v_ai_ views, so I did not run that query.", sql, None
        try:
            cols, rows = run_query(sql)
            break                                   # the query worked
        except oracledb.DatabaseError as error:
            # show the AI Oracle's error and let it correct its query
            prompt = (f"{question}\n\nYour query:\n{sql}\nfailed with: {error}\n"
                      f"Write a corrected query.")
    else:
        # all tries failed: say so honestly, never guess an answer
        return ("I could not build a working query for that question, so I have no answer. "
                "Try asking it in a simpler way."), sql, None

    if not rows:
        return "The query found no matching rows, so I have no data to answer that.", sql, None

    text = ask_model(ANSWER_RULES, f"Question: {question}\n\nSQL used:\n{sql}\n\n"
                                   f"Rows from the database:\n{as_text(cols, rows)}")
    return text, sql, (cols, rows)


# ----------------------------------------------------------------------
# The page
# ----------------------------------------------------------------------
def show(message):
    with st.chat_message(message["role"]):
        st.write(message["text"])
        if message.get("sql"):
            with st.expander("SQL used"):
                st.code(message["sql"], language="sql")
        if message.get("data"):
            cols, rows = message["data"]
            st.dataframe([dict(zip(cols, r)) for r in rows])


st.set_page_config(page_title="FootRef - Ask the data")
st.title("FootRef - Ask the data")

who = run_query("SELECT USER FROM dual")[1][0][0]
st.caption(f"Connected as {who} - SELECT on v_ai_* views only - local model {MODEL}")

if "chat" not in st.session_state:
    st.session_state.chat = []

for message in st.session_state.chat:
    show(message)

question = st.chat_input("Ask about referees, cards, clubs, players, upcoming matches...")
if question:
    st.session_state.chat.append({"role": "user", "text": question})
    show(st.session_state.chat[-1])

    with st.spinner("Thinking..."):
        try:
            text, sql, data = answer(question)
        except requests.exceptions.ConnectionError:
            text, sql, data = "The local AI is not running. Start Ollama and try again.", None, None
        except oracledb.DatabaseError as error:
            text, sql, data = f"Oracle refused the query: {error}", None, None

    st.session_state.chat.append({"role": "assistant", "text": text, "sql": sql, "data": data})
    show(st.session_state.chat[-1])

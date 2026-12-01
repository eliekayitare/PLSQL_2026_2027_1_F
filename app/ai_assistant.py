"""Ask your system: a question in plain words, answered only from the data.

How it works
------------
1. The AI (a free local model run by Ollama) is shown the analysis views
   and their descriptions, and writes ONE Oracle SELECT statement.
2. Python checks that statement: it must be a single SELECT, it may only
   read the allowed views, and it may not contain any command that changes
   data.
3. The statement runs as CM_AI, a database account that can only SELECT
   from those views. So even if a bad statement got through step 2,
   Oracle would refuse it.
4. The AI is shown the rows that came back and writes a short answer
   using ONLY those rows. If no rows came back, the system says so and
   the AI is not asked at all, so it cannot invent an answer.

Test from the command line:
    python app/ai_assistant.py "Which country lost the most women to cervical cancer in 2023?"
"""
import re
import sys

import oracledb
import requests

from config import load_settings

ALLOWED_VIEWS = {
    "V_CANCER_YEARLY", "V_WOMEN_LOST_RANKING", "V_TREND_CHANGE", "V_MIR_RANKING",
    "V_TOP_CASES_2024", "V_SPENDING_VS_MIR", "V_LOW_SPEND_HIGH_MIR", "V_OPEN_ALERTS",
    "V_PREDICTIONS", "V_PREDICTION_WARNINGS", "V_PREDICTION_VS_GLOBOCAN",
    "V_SPENDING_FORECAST", "V_PREDICTION_ACCURACY",
}

FORBIDDEN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|"
    r"EXECUTE|EXEC|BEGIN|DECLARE|CALL|COMMIT|ROLLBACK|LOCK|DBMS_\w+|UTL_\w+)\b",
    re.IGNORECASE,
)

MAX_ROWS = 50
NO_DATA_ANSWER = ("The data in this system does not contain an answer to that question. "
                  "Try asking about breast or cervical cancer deaths, cases, MIR, trends, "
                  "health spending, alerts or predictions for African countries.")

EXAMPLES = """
Question: Which 5 countries lost the most women to cancer in the latest year?
SQL: SELECT country_name, year, deaths_total FROM v_women_lost_ranking ORDER BY rank_by_deaths FETCH FIRST 5 ROWS ONLY

Question: How has cervical cancer changed in Rwanda since 2000?
SQL: SELECT country_name, cancer, rate_2000, rate_latest, rate_change_pct, trend FROM v_trend_change WHERE cancer_code = 'CERVIX' AND UPPER(country_name) LIKE '%RWANDA%'

Question: Which 5 countries had the highest breast cancer MIR in the latest year?
SQL: SELECT country_name, year, mir_pct FROM v_mir_ranking WHERE cancer_code = 'BREAST' ORDER BY rank_in_cancer FETCH FIRST 5 ROWS ONLY

Question: Which countries spend little on health but lose many diagnosed women?
SQL: SELECT country_name, health_spending_per_person_usd, mir_both_cancers FROM v_low_spend_high_mir ORDER BY mir_both_cancers DESC

Question: Show breast cancer deaths in Kenya for the last 5 years.
SQL: SELECT country_name, year, deaths FROM v_cancer_yearly WHERE cancer_code = 'BREAST' AND UPPER(country_name) LIKE '%KENYA%' AND year >= (SELECT MAX(year) - 4 FROM v_cancer_yearly) ORDER BY year
"""


class AIError(Exception):
    """A problem the user should see as a clear message."""


# ----------------------------------------------------------------------
# Database
# ----------------------------------------------------------------------
def connect_read_only(settings: dict) -> oracledb.Connection:
    """Connect as CM_AI and read the views as if they were in our schema."""
    o = settings["oracle"]
    conn = oracledb.connect(user=o["ai_user"], password=o["ai_password"], dsn=o["dsn"])
    with conn.cursor() as cur:
        cur.execute("ALTER SESSION SET CURRENT_SCHEMA = CANCER_MONITOR")
    return conn


def describe_views(conn: oracledb.Connection) -> str:
    """Build the list of views, their descriptions and columns for the prompt."""
    with conn.cursor() as cur:
        cur.execute("""
            SELECT c.table_name, c.column_name, c.data_type, t.comments
            FROM   all_tab_columns c
            LEFT   JOIN all_tab_comments t
                   ON t.owner = c.owner AND t.table_name = c.table_name
            WHERE  c.owner = 'CANCER_MONITOR'
            ORDER  BY c.table_name, c.column_id""")
        rows = cur.fetchall()

    views: dict[str, dict] = {}
    for table, column, dtype, comment in rows:
        if table not in ALLOWED_VIEWS:
            continue
        v = views.setdefault(table, {"comment": comment or "", "cols": []})
        v["cols"].append(f"{column.lower()} ({dtype.lower()})")

    return "\n\n".join(
        f"{name.lower()}: {v['comment']}\n  columns: {', '.join(v['cols'])}"
        for name, v in sorted(views.items())
    )


# ----------------------------------------------------------------------
# Talking to the local model (Ollama)
# ----------------------------------------------------------------------
def ask_model(settings: dict, system: str, user: str) -> str:
    o = settings["ollama"]
    try:
        r = requests.post(
            f"{o['url']}/api/chat",
            json={
                "model": o["model"],
                "stream": False,
                "options": {"temperature": 0},
                "messages": [{"role": "system", "content": system},
                             {"role": "user", "content": user}],
            },
            timeout=180,
        )
        r.raise_for_status()
    except requests.RequestException as e:
        raise AIError(f"Could not reach the AI model (is Ollama running?): {e}") from e
    return r.json()["message"]["content"].strip()


def extract_sql(text: str) -> str:
    """Take the SQL out of the model's reply (it sometimes adds ``` or text)."""
    m = re.search(r"```(?:sql)?\s*(.*?)```", text, re.DOTALL | re.IGNORECASE)
    if m:
        text = m.group(1)
    m = re.search(r"\b(SELECT|WITH)\b.*", text, re.DOTALL | re.IGNORECASE)
    if not m:
        raise AIError("I can only answer questions using the data in this system "
                      "(breast and cervical cancer, health spending, alerts and predictions "
                      "for African countries), and I can never change any data. "
                      "That question is outside what I can answer.")
    return m.group(0).strip().rstrip(";").strip()


# ----------------------------------------------------------------------
# Safety check on the generated SQL
# ----------------------------------------------------------------------
def check_sql(sql: str) -> None:
    if ";" in sql:
        raise AIError("Refused: only one statement is allowed.")
    if not re.match(r"^\s*(SELECT|WITH)\b", sql, re.IGNORECASE):
        raise AIError("Refused: only SELECT statements are allowed.")
    bad = FORBIDDEN.search(sql)
    if bad:
        raise AIError(f"Refused: the statement contains '{bad.group(0)}', which is not allowed.")

    # Every name after FROM / JOIN must be an allowed view or a WITH name
    cte_names = {n.upper() for n in re.findall(r"\b(\w+)\s+AS\s*\(", sql, re.IGNORECASE)}
    # EXTRACT(YEAR FROM x) and TRIM(... FROM x) use FROM without a table
    scan = re.sub(r"\b(EXTRACT|TRIM)\s*\([^)]*\)", "", sql, flags=re.IGNORECASE)
    for name in re.findall(r"\b(?:FROM|JOIN)\s+([\w$.]+)", scan, re.IGNORECASE):
        base = name.split(".")[-1].upper()
        if base not in ALLOWED_VIEWS and base not in cte_names and base != "DUAL":
            raise AIError(f"Refused: '{name}' is not one of the views the AI may read.")


def run_sql(conn: oracledb.Connection, sql: str) -> tuple[list[str], list[tuple]]:
    with conn.cursor() as cur:
        cur.execute(sql)
        columns = [d[0].lower() for d in cur.description]
        rows = cur.fetchmany(MAX_ROWS)
    return columns, rows


def rows_as_text(columns: list[str], rows: list[tuple]) -> str:
    lines = [" | ".join(columns)]
    for r in rows:
        lines.append(" | ".join("" if v is None else str(v) for v in r))
    return "\n".join(lines)


# ----------------------------------------------------------------------
# Main entry point
# ----------------------------------------------------------------------
def ask(question: str, settings: dict | None = None) -> dict:
    """Answer a question. Returns question, sql, columns, rows, answer."""
    question = (question or "").strip()
    if not question:
        raise AIError("Please type a question.")
    settings = settings or load_settings()

    conn = connect_read_only(settings)
    try:
        schema = describe_views(conn)
        system = (
            "You write ONE Oracle SQL SELECT statement that answers the user's question.\n"
            "Rules:\n"
            "- Use ONLY these views and columns:\n\n" + schema + "\n\n"
            "- Return only the SQL. No explanation, no semicolon.\n"
            "- Filter on a country ONLY if the question names a country; then use "
            "UPPER(country_name) LIKE '%NAME%'. Questions about 'which countries' or "
            "'highest/most' must NOT have a country filter.\n"
            "- Prefer the ready-made ranking views (v_women_lost_ranking, v_mir_ranking, "
            "v_top_cases_2024) for 'highest', 'most' or 'top' questions; they already hold "
            "the latest year.\n"
            "- cancer_code is 'BREAST' or 'CERVIX'.\n"
            "- 'Latest year' means the MAX(year) in the view.\n"
            f"- Never return more than {MAX_ROWS} rows (use FETCH FIRST n ROWS ONLY).\n"
            "Examples:\n" + EXAMPLES
        )

        sql = extract_sql(ask_model(settings, system, f"Question: {question}\nSQL:"))
        check_sql(sql)
        try:
            columns, rows = run_sql(conn, sql)
        except oracledb.DatabaseError as e:
            # one retry: show the model the Oracle error and ask it to fix the query
            fix = ask_model(settings, system,
                            f"Question: {question}\nThis SQL failed:\n{sql}\n"
                            f"Oracle error: {e}\nWrite a corrected SQL. SQL:")
            sql = extract_sql(fix)
            check_sql(sql)
            try:
                columns, rows = run_sql(conn, sql)
            except oracledb.DatabaseError as e2:
                raise AIError(f"The AI's query did not work: {e2}") from e2
    finally:
        conn.close()

    if not rows:
        return {"question": question, "sql": sql, "columns": columns,
                "rows": rows, "answer": NO_DATA_ANSWER}

    answer = ask_model(
        settings,
        "You answer questions about cancer data for African countries. "
        "Use ONLY the facts in the query result you are given. Do not add any "
        "number, country, cause or explanation that is not in the result. "
        "If the result does not answer the question, say so. "
        "Answer in 1-4 short sentences and quote the numbers exactly.",
        f"Question: {question}\n\nQuery result ({len(rows)} rows):\n{rows_as_text(columns, rows)}",
    )
    return {"question": question, "sql": sql, "columns": columns, "rows": rows, "answer": answer}


if __name__ == "__main__":
    q = " ".join(sys.argv[1:]) or "Which 5 countries lost the most women to cancer in the latest year?"
    try:
        result = ask(q)
    except AIError as e:
        print("ERROR:", e)
        sys.exit(1)
    print("QUESTION:", result["question"])
    print("\nSQL:\n" + result["sql"])
    print("\nRESULT:\n" + rows_as_text(result["columns"], result["rows"][:10]))
    print("\nANSWER:\n" + result["answer"])

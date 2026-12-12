"""Ask the system: a question in plain words -> one read-only SELECT -> a short answer.

Safety, in layers:
1. The database user (ai_reader for staff, ai_student for students) can only SELECT
   from the views it was granted. Students only get the v_ai_my_* views.
2. validate_sql() accepts one SELECT that reads only those views.
3. The answer is written only from the rows the query returned.
"""


import os
import re

import oracledb
import pandas as pd
from dotenv import load_dotenv
from openai import OpenAI

import db
load_dotenv()


MAX_ROWS = 200  #most rows one query may return
ROWS_TO_MODEL = 50 # most rows sent to the model to write the answer
SCHEMA_OWNER = os.getenv("DB_USER", "dropout_app").upper()


# main provider first,  backup second (both speak the OpenAI API)


PROVIDERS = [
    dict(base_url=os.getenv("AI_BASE_URL", "https://api.groq.com/openai/v1"),
         key=os.getenv("AI_API_KEY"), model=os.getenv("AI_MODEL","openai/gpt-oss-120b")),
    dict(base_url=os.getenv("AI2_BASE_URL", "https://generativelanguage.googleapis.com/v1beta/openai/"),
             key=os.getenv("AI2_API_KEY"), model=os.getenv("AI2_MODEL","gemini-2.5-flash")),   
]

# words that may never appear in a query written by the AI

FORBIDDEN = re.compile(
    r"\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|execute|exec|call|"
    r"begin|declare|commit|rollback|dbms_\w+|utl_\w+|pkg_\w+)\b", re.I
)

SQL_RULES = """ You turn a question into ONE Oracle SQL SELECT statement.
Use ONLY these views and columns:
{schema}
Rules:
- Return only the SQL. No explanation, no markdown, no semicolon.
- If the views cannot answer the question, return exactly: CANNOT_ANSWER
- Use a column only when its meaning matches the words of the question. If the question asks about something that is not a column in these views (for example installments, payments, fees, money, address, phone, gender, or anything about people that is not listed), return exactly: CANNOT_ANSWER. Never replace an unknown word with a column that looks similar, such as previous attempts or credits.
- A request to add, change, delete or create data is never answered: return exactly: CANNOT_ANSWER
- Oracle syntax: FETCH FIRST n ROWS ONLY (never LIMIT), || for text.
- final_result values are Pass, Fail, Withdrawn, Distinction. Withdrawn means the student dropped out.
- Days are counted from the start of each presentation (day 0). risk_level is LOW, MEDIUM or HIGH.
- Always select the columns you sort or filter by (for example risk_level and risk_points when asked for the highest risk), not only the name.
- For highest or lowest questions use ORDER BY with a second column to break ties, and FETCH FIRST.
- Oracle sorts NULL first in DESC order. When ordering by a score or average, add NULLS LAST and filter WHERE the score IS NOT NULL, so a missing score is never the top or the lowest.
- When two views are joined, join on ALL shared key columns (student_id, course_code and presentation_code). A join on only course_code and presentation_code multiplies the rows and makes the query too slow.
- v_ai_risk already has full_name, avg_score and risk_level per student and presentation. Use it alone for questions about the best or worst student, or about a student's average score. Do not join it to v_ai_scores for that.
- For "top student in each course" use ROW_NUMBER() OVER (PARTITION BY course_code ORDER BY avg_score DESC NULLS LAST) on v_ai_risk with WHERE avg_score IS NOT NULL, and keep row number 1. Show the score in the answer.
- Never invent columns or views.{student_rule}"""



STUDENT_RULE = ("\n- The views already hold only the logged-in student's own rows. Never try to read other students")


ANSWER_RULES = """Answer the question in at most 4 short sentences, using ONLY the rows below.
The rows are the result of the SQL query shown. Its ORDER BY and WHERE explain what the rows mean
(for example the first row of a query ordered by risk_points descending is the student with the most risk points).
Write plain sentences without markdown, bullets or tables. Do not use other knowledge and do not guess. Write numbers exactly as they appear. If the rows do not contain the answer, say so."""


def llm(messages):
    """Ask the main model; if it fails, ask the backup. Returns the reply text."""
    last_error = None
    for provider in PROVIDERS:
        if not provider["key"]:
            continue
        try:
            client = OpenAI(base_url=provider["base_url"], api_key=provider["key"], timeout=40)
            reply = client.chat.completions.create(
                model=provider["model"], messages=messages, temperature=0)
            return reply.choices[0].message.content.strip()
        except Exception as err:
            last_error = err
    raise RuntimeError(f"No AI provider answered: {last_error}")


def ai_conn(role, student_id=None):
    """Connect as the read-only AI user that fits the role (never as the project owner)."""

    if role == "STUDENT":
        conn = db.get_conn(os.environ["AI_STUDENT_USER"], os.environ["AI_STUDENT_PASSWORD"])
    else:
        conn = db.get_conn(os.environ["AI_READER_USER"], os.environ["AI_READER_PASSWORD"])
    conn.call_timeout = 20000

    with conn.cursor() as cur:
        # unqualified view names now point to the project schema; privileges do not change
        cur.execute(f"alter session set current_schema = {SCHEMA_OWNER}")
        if role == "STUDENT":
            # tells the v_ai_my* views which student is asking (set by the app, never by the AI)
            cur.callproc("pkg_ai_ctx.pr_set_student", [student_id])
    return conn


def read_schema(conn):
    """List the views this database user may read. The AI prompt is built from this list."""
    with conn.cursor() as cur:
        cur.execute(
            "select table_name, column_name, data_type from all_tab_columns "
            "where owner = :o and table_name like 'V\\_AI\\_%' escape '\\' "
            "order by table_name, column_id", o=SCHEMA_OWNER)
        rows = cur.fetchall()
    views = {}
    for view, column, data_type in rows:
        views.setdefault(view.lower(), []).append(f"{column.lower()} {data_type.lower()}")
    text = "\n".join(f"{name}({', '.join(cols)})" for name, cols in views.items())
    return text, set(views)



def validate_sql(sql, allowed_views):
    """Accept one SELECT that reads only the allowed views; otherwise raise ValueError."""
    sql = re.sub(r"^```(?:sql)?|```$", "", sql.strip(), flags=re.M).strip().rstrip(";").strip()
    if not re.match(r"(?is)^(select|with)\b", sql):
        raise ValueError("Only a SELECT query is allowed")
    if ";" in sql or "--" in sql or "/*" in sql:
        raise ValueError("Only one statement without comments is allowed")
    if FORBIDDEN.search(sql):
        raise ValueError("The query uses a word that is not allowed")
    with_names = set(n.lower() for n in re.findall(r"(?i)(?:with|,)\s*(\w+)\s+as\s*\(", sql))
    for ref in re.findall(r"(?i)\b(?:from|join)\s+(?:\w+\.)?(\w+)", sql):
        if ref.lower() not in allowed_views and ref.lower() not in with_names:
            raise ValueError(f"Not allowed to read: {ref}")
    return sql


def run_query(conn, sql):
    """Run the checked query, capped at MAX_ROWS rows."""
    with conn.cursor() as cur:
        cur.execute(f"select * from ({sql}) fetch first {MAX_ROWS} rows only" )
        columns = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=columns)


def ask(question, role, student_id=None):
    """Full flow for one question. Returns {answer, sql, rows}."""
    conn = ai_conn(role, student_id)
    try:
        schema, allowed = read_schema(conn)
        rule = STUDENT_RULE if role == "STUDENT" else ""
        messages = [{"role": "system", "content": SQL_RULES.format(schema=schema, student_rule=rule)}, 
        {"role": "user", "content":question}]
        sql = llm(messages)
        rows = None
        for attempt in (1,2):
            if sql.upper().startswith("CANNOT_ANSWER"):
                return {"answer": "I cannot answer that from the data I am allowed to use.",
                    "sql": None, "rows": pd.DataFrame()}
            try:
                sql = validate_sql(sql, allowed)
                rows = run_query(conn, sql)
                break
            except (ValueError, oracledb.DatabaseError) as err:
                error = str(err).split("\n")[0]
                if attempt == 2:
                    return {"answer": f"I could not build a safe query for that question ({error}).",
                        "sql": sql, "rows": pd.DataFrame()}
                # one retry: show the model its mistake
                messages += [{"role": "assistant", "content": sql},
                         {"role": "user", "content": f"That failed: {error}. Return a corrected query only."}]
                sql = llm(messages)
        if rows.empty:
            return {"answer": "No matching data found.", "sql": sql, "rows": rows}
        data = rows.head(ROWS_TO_MODEL).to_json(orient="records", date_format="iso")
        answer = llm([{"role": "system", "content": ANSWER_RULES},
                  {"role": "user", "content": f"Question: {question}\nSQL used: {sql}\nRows (JSON): {data}"}])
        return {"answer": answer, "sql": sql, "rows": rows}
    finally:
        conn.close()


def ask_as(conn, username, question):
    """Entry point for the website and notebook: PL/SQL checks the user, then the AI answers.

    conn is the normal project connection. The role and the student id come from PL/SQL,
    and every question is written to the history (audit log).
    """
    db.call_proc(conn, "pkg_security.pr_check_access", username, "ADMIN,TEACHER,STUDENT")
    role = db.call_func(conn, "pkg_security.fn_role", str, username)
    student_id = db.call_func(conn, "pkg_security.fn_student_id", int, username) if role == "STUDENT" else None
    result = ask(question, role, student_id)
    db.call_proc(conn, "pr_log_ai_query", username, question, result["sql"] or "")
    return result  


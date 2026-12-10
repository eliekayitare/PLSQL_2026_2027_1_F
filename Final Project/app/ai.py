"""The "ask the data" feature: turn a plain-English question into one safe query.

The flow is: ask the local Ollama model for a SQL SELECT, run three safety checks on
it (must be a read-only SELECT, no forbidden keywords, only the four v_ai_ views), run
it as the read-only ai database user, then ask the model to word the answer from the
returned rows only. So it can never change data and never invents facts.
"""
import re
from pathlib import Path
import requests
import oracledb
import config
import db

# the only tables/views the generated query may read.
ALLOWED_VIEWS = {"v_ai_readings", "v_ai_stations", "v_ai_alerts", "v_ai_forecast"}
# words that would change data or run code; their presence fails the safety check.
FORBIDDEN = ["INSERT", "UPDATE", "DELETE", "MERGE", "DROP", "ALTER", "CREATE",
             "TRUNCATE", "GRANT", "EXECUTE", "CALL", "BEGIN"]
SCHEMA_PATH = Path(__file__).resolve().parent / "ai_schema.txt"


def _load_schema():
    return SCHEMA_PATH.read_text(encoding="utf-8")


TIMEOUT = 300


# one call to the local model. temperature 0 keeps answers steady.
def _ollama(prompt, num_predict=200):
    resp = requests.post(
        config.OLLAMA_URL + "/api/generate",
        json={
            "model": config.OLLAMA_MODEL,
            "prompt": prompt,
            "stream": False,
            "options": {"temperature": 0, "num_predict": num_predict},
        },
        timeout=TIMEOUT,
    )
    resp.raise_for_status()
    return resp.json().get("response", "")


# a tiny first call so the model is loaded before the user asks (the first call is slow).
def warm_up():
    try:
        _ollama("Say ok.", num_predict=5)
    except Exception:
        pass


# asks the model for a query, giving it the view descriptions from ai_schema.txt.
def generate_sql(question):
    prompt = _load_schema() + "\n\nQuestion: " + question + "\nSQL:"
    return _ollama(prompt, num_predict=200)


# strips code fences and anything after the first statement, leaving one bare query.
def _clean(sql):
    s = sql.strip()
    s = re.sub(r"```[a-zA-Z]*", "", s).strip()
    s = re.sub(r"^sql:\s*", "", s, flags=re.IGNORECASE).strip()
    if ";" in s:
        s = s.split(";")[0].strip()
    return s


# the three safety checks: must be a read-only select/with, no forbidden words, and
# every table it reads must be one of the four allowed ai views.
def safety_check(sql):
    s = _clean(sql)
    if not s:
        return False, "The query is empty.", s
    upper = s.upper()
    if not (upper.startswith("SELECT") or upper.startswith("WITH")):
        return False, "The query must start with SELECT or WITH.", s
    for word in FORBIDDEN:
        if re.search(r"\b" + word + r"\b", upper):
            return False, "The word " + word + " is not allowed.", s
    scan = re.sub(r"EXTRACT\s*\([^)]*\)", " ", s, flags=re.IGNORECASE)
    refs = re.findall(r"\b(?:FROM|JOIN)\s+([A-Za-z_][A-Za-z0-9_\.]*)", scan, flags=re.IGNORECASE)
    for ref in refs:
        name = ref.split(".")[-1].lower()
        if name not in ALLOWED_VIEWS:
            return False, "Only the four AI views are allowed, but found: " + ref, s
    return True, "All checks passed.", s


# adds the owner. prefix to the views and caps the result at 50 rows before running.
def _wrap(sql):
    prefixed = re.sub(r"\b(FROM|JOIN)\s+(v_ai_\w+)",
                      lambda m: m.group(1) + " owner." + m.group(2),
                      sql, flags=re.IGNORECASE)
    return "SELECT * FROM (" + prefixed + ") FETCH FIRST 50 ROWS ONLY"


# the whole pipeline for one question: generate, check, run (retry once on a db error),
# then word the answer from the rows. returns a dict of every step for the page to show.
def ask(question):
    steps = {"question": question, "generated_sql": "", "safety_check": "",
             "data": None, "answer": ""}

    try:
        sql = generate_sql(question)
    except requests.exceptions.RequestException:
        steps["safety_check"] = "The model did not respond in time."
        steps["answer"] = ("The model took too long to answer. Please try a shorter, "
                           "more specific question, for example 'average PM2.5 by city'.")
        return steps
    steps["generated_sql"] = sql
    ok, reason, clean = safety_check(sql)
    steps["safety_check"] = reason
    if not ok:
        steps["answer"] = "This question was blocked by the safety check: " + reason
        return steps

    df = None
    try:
        df = db.query_view(_wrap(clean))
    except oracledb.DatabaseError as exc:
        err_line = str(exc).splitlines()[0]
        fix_prompt = (_load_schema() + "\n\nThe last SQL gave this error: " + err_line +
                      "\nQuestion: " + question + "\nWrite a corrected SQL.\nSQL:")
        try:
            sql2 = _ollama(fix_prompt, 200)
        except requests.exceptions.RequestException:
            steps["answer"] = "I could not build a valid query for this question."
            return steps
        steps["generated_sql"] = sql + "\n\n-- retry after error --\n" + sql2
        ok2, reason2, clean2 = safety_check(sql2)
        steps["safety_check"] = reason2
        if not ok2:
            steps["answer"] = "I could not build a valid query for this question."
            return steps
        try:
            df = db.query_view(_wrap(clean2))
        except oracledb.DatabaseError:
            steps["answer"] = "I could not build a valid query for this question."
            return steps

    if df is None or len(df) == 0:
        steps["data"] = df
        steps["answer"] = "No data found for this question."
        return steps

    steps["data"] = df
    rows_text = df.head(50).to_string(index=False)
    ans_prompt = ("You are given the exact rows a database returned for the question. "
                  "These rows are correct and complete. Answer the question directly and briefly, "
                  "using the specific numbers in the rows. Do not add facts of your own. "
                  "Only say the data does not answer if the rows are truly unrelated.\n\n"
                  "Question: " + question + "\n\nRows:\n" + rows_text + "\n\nAnswer:")
    try:
        steps["answer"] = _ollama(ans_prompt, 200).strip()
    except requests.exceptions.RequestException:
        steps["answer"] = ("The data was found and is shown above, but the model took too long "
                           "to word the answer. Try a more specific question.")
    return steps
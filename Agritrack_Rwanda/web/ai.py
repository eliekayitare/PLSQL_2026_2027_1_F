"""
AgriTrack Rwanda - web/ai.py
"Ask the AI": a question in plain words -> SQL -> rows -> a plain answer.
This is NL-to-SQL, done safely:

  1. Gemini gets the question and the description of the PUBLIC views
     (V_PUB_*) and writes ONE Oracle SELECT statement.
  2. check_sql() refuses anything that is not a single SELECT on those
     views (wall 1: the website).
  3. The SELECT runs as AGRITRACK_PUBLIC, which can only read those views,
     at most 50 rows, at most 15 seconds (wall 2: Oracle itself).
  4. Gemini writes the answer from those rows only (grounded answer).
  5. If the SQL fails, Gemini gets the Oracle error and one chance to fix it;
     if it still fails, the visitor gets a polite message (graceful failure).

Settings in .env:
    GEMINI_API_KEY=your key from https://aistudio.google.com
    GEMINI_MODEL=gemini-3.5-flash      (any Gemini model your key may use)
"""
import json
import os
import re
from datetime import date, datetime
from decimal import Decimal

from dotenv import load_dotenv

load_dotenv()

MAX_ROWS = 50

# the only tables the AI may read (wall 1); Oracle enforces the same (wall 2)
ALLOWED_VIEWS = {
    "V_PUB_SUMMARY", "V_PUB_HARVEST", "V_PUB_CROP_YIELD", "V_PUB_HARVEST_USE",
    "V_PUB_FARMERS", "V_PUB_LIVESTOCK", "V_PUB_MILK", "V_PUB_MODEL", "V_PUB_PREDICTION_SAMPLE",
}

FORBIDDEN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|GRANT|REVOKE|TRUNCATE|RENAME|COMMENT|"
    r"EXECUTE|EXEC|BEGIN|DECLARE|CALL|COMMIT|ROLLBACK|SAVEPOINT|LOCK|DBMS_\w*|UTL_\w*|"
    r"SYS|SYSTEM|DBA_\w*|ALL_\w*|USER_\w*|V\$\w*|GV\$\w*|INTO)\b",
    re.IGNORECASE)

SCHEMA = """Oracle 21c views (Rwanda farm survey: NISR SAS 2024 Season A and AHS 2024).
Only checked (approved) data. Totals of SURVEYED farms and households, a sample, not national totals.

V_PUB_SUMMARY (one row): FARMERS, HARVESTS, HARVEST_TONNES, CROPS, HOUSEHOLDS, ANIMALS, MILK_LITRES, DISTRICTS
V_PUB_HARVEST (one row per province, district, crop, season):
  PROVINCE_NAME, DISTRICT_NAME, CROP_NAME, CROP_GROUP, SEASON_CODE ('2024A'), HARVESTS (count),
  FARMERS (count), AREA_HA, TOTAL_KG, YIELD_T_HA (total kg / area), MEDIAN_YIELD_T_HA, IRRIGATED_HARVESTS
V_PUB_CROP_YIELD (yield ranges; one row per crop and district, plus one row per crop with
  DISTRICT_ID NULL and DISTRICT_NAME 'all of Rwanda'):
  CROP_ID, CROP_NAME, DISTRICT_ID, DISTRICT_NAME, HARVESTS, LOW_YIELD_T_HA (25%),
  MEDIAN_YIELD_T_HA, HIGH_YIELD_T_HA (75%)
V_PUB_HARVEST_USE (what farmers did with the harvest; one row per province, district, crop, sex):
  PROVINCE_NAME, DISTRICT_NAME, CROP_NAME, FARMER_SEX ('Women','Men','Group'), FARMERS,
  TOTAL_KG, SOLD_KG, EATEN_KG, STORED_KG, SEED_KG, FODDER_KG, LOST_KG, OTHER_KG, AVG_PRICE_RWF_PER_KG
V_PUB_FARMERS (one row per province, district, sex, farmer type, age group):
  PROVINCE_NAME, DISTRICT_NAME, FARMER_SEX ('Women','Men','Group'), FARMER_TYPE,
  AGE_GROUP ('under 25','25-34','35-44','45-54','55-64','65 and over','unknown'),
  FARMERS, TOTAL_HARVEST_KG, AVG_HARVEST_KG
V_PUB_LIVESTOCK (one row per province, district, species, breed):
  PROVINCE_NAME, DISTRICT_NAME, SPECIES, BREED, HOUSEHOLDS, ANIMALS, MALES, FEMALES,
  BORN, BOUGHT, SOLD, DIED, STOLEN   (counts over the last 12 months)
V_PUB_MILK (one row per month, province, district, cattle breed):
  MILK_MONTH (DATE, first day of the month), MONTH_LABEL ('Jan 2024'), PROVINCE_NAME, DISTRICT_NAME,
  CATTLE_BREED, HOUSEHOLDS, LACTATING_COWS, LITRES, LITRES_CONSUMED, LITRES_SOLD, LITRES_OTHER,
  AVG_PRICE_RWF_PER_LITRE
V_PUB_MODEL (machine-learning model that predicts the kg of a harvest; one row per model):
  MODEL_NAME, CHOSEN ('Y'/'N'), TRAIN_ROWS, TEST_ROWS, MAE_TRAIN, MAE_TEST, RMSE_TRAIN, RMSE_TEST,
  R2_TRAIN, R2_TEST, TRAINED
V_PUB_PREDICTION_SAMPLE (400 test harvests): CROP_NAME, ACTUAL_KG, PREDICTED_KG

Fodder crops ('Napia grass for fodder', 'Maize for fodder', 'Other fodder crop (specify)') are grass
weighed fresh, about 260,000 tonnes: for questions about food, sales or losses leave them out with
UPPER(crop_name) NOT LIKE '%FODDER%'.
Provinces: 'Kigali City', 'Southern Province', 'Western Province', 'Northern Province', 'Eastern Province'
(names may differ slightly: match with UPPER(col) LIKE UPPER('%word%')).
"""

SQL_INSTRUCTIONS = """You turn questions about Rwandan farm survey data into ONE Oracle SQL query.
Rules:
- Use ONLY the views described below. Never any other table.
- Exactly one SELECT (WITH ... SELECT is allowed). No semicolon, no comments.
- Oracle syntax: FETCH FIRST n ROWS ONLY (not LIMIT), NVL, ROUND, TO_CHAR.
- Names: compare text with UPPER(col) LIKE UPPER('%word%') so 'musanze' finds 'Musanze'.
- Many rows per district/crop: use SUM(...) with GROUP BY. Kg to tonnes: / 1000. Round numbers.
- Give columns clear names (AS total_tonnes). Return at most 20 rows unless asked.
- The question may be in English, Kinyarwanda or French.
- If the data cannot answer the question (opinions, other countries, future events,
  single farmers, personal data), return no SQL and say why in "reason".
Reply with JSON only: {"sql": "SELECT ...", "reason": ""}   or   {"sql": "", "reason": "why not"}
"""

ANSWER_INSTRUCTIONS = """You are the assistant of AgriTrack Rwanda (farm survey data from NISR).
Answer the QUESTION using ONLY the ROWS given (the result of a database query).
- Do not invent numbers or add facts that are not in the rows.
- If the rows are empty, say no checked data was found for this question.
- These are totals of SURVEYED farms and households (a sample), not national totals: say so when you give totals.
- Plain, short sentences for a farmer or an officer; numbers rounded, with units (kg, tonnes, litres, %).
- Answer in the language of the question (English, Kinyarwanda or French).
- At most 5 sentences, or a short list.
"""


class AIError(Exception):
    """A problem to show to the visitor in plain words."""


# ---------------------------------------------------------------------
# Wall 1: check the SQL before it reaches Oracle
# ---------------------------------------------------------------------
def check_sql(sql):
    """Return the SQL ready to run (limited to MAX_ROWS), or raise AIError."""
    if not sql or not sql.strip():
        raise AIError("No query was written.")
    sql = sql.strip().rstrip(";").strip()
    if ";" in sql:
        raise AIError("Only one statement is allowed.")
    if "--" in sql or "/*" in sql:
        raise AIError("Comments are not allowed in the query.")
    if not re.match(r"^(SELECT|WITH)\b", sql, re.IGNORECASE):
        raise AIError("Only SELECT queries are allowed.")
    bad = FORBIDDEN.search(re.sub(r"'[^']*'", "''", sql))      # ignore words inside 'text'
    if bad:
        raise AIError(f"The word {bad.group(1).upper()} is not allowed.")

    # every FROM / JOIN must name an allowed view (or a WITH block of the query)
    ctes = {m.upper() for m in re.findall(r"(?:WITH|,)\s*(\w+)\s+AS\s*\(", sql, re.IGNORECASE)}
    # EXTRACT(YEAR FROM x) and TRIM(... FROM x) use FROM without a table
    scan = re.sub(r"\b(EXTRACT|TRIM)\s*\([^()]*\)", "0", sql, flags=re.IGNORECASE)
    for name in re.findall(r"\b(?:FROM|JOIN)\s+([A-Za-z_][\w$#.]*)", scan, re.IGNORECASE):
        if name.upper() not in ALLOWED_VIEWS | ctes:
            raise AIError(f"The query may only read the public views, not {name}.")
    return f"SELECT * FROM ({sql}) FETCH FIRST {MAX_ROWS} ROWS ONLY"


# ---------------------------------------------------------------------
# Gemini
# ---------------------------------------------------------------------
def _call_gemini(body):
    """One plain HTTPS call to the Gemini API, the key in the x-goog-api-key header."""
    import urllib.error
    import urllib.request

    key = os.getenv("GEMINI_API_KEY")
    if not key:
        raise AIError("The AI is not set up yet: add GEMINI_API_KEY to the .env file.")
    model = os.getenv("GEMINI_MODEL", "gemini-3.5-flash")
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"

    def send(b):
        req = urllib.request.Request(
            url, data=json.dumps(b).encode("utf-8"), method="POST",
            headers={"x-goog-api-key": key, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(req, timeout=60) as response:
                return json.loads(response.read().decode("utf-8"))
        except urllib.error.HTTPError as e:
            try:
                detail = json.loads(e.read().decode("utf-8"))["error"]["message"]
            except Exception:
                detail = str(e)
            raise AIError(f"Gemini said {e.code}: {detail}") from None
        except urllib.error.URLError as e:
            raise AIError(f"Cannot reach Gemini ({e.reason}). Check the internet connection.") from None

    try:
        data = send(body)
    except AIError as e:
        if "thinking" not in str(e).lower():
            raise
        body["generationConfig"].pop("thinkingConfig", None)   # this model has no thinking setting
        data = send(body)

    parts = (data.get("candidates") or [{}])[0].get("content", {}).get("parts", [])
    text = "".join(p.get("text", "") for p in parts if not p.get("thought")).strip()
    if not text:
        raise AIError("The AI gave an empty answer. Please ask again in other words.")
    return text


def _body(instructions, text, json_reply=False, max_tokens=600):
    config = {"temperature": 0.1, "maxOutputTokens": max_tokens,
              "thinkingConfig": {"thinkingLevel": "low"}}
    if json_reply:
        config["responseMimeType"] = "application/json"
    return {"systemInstruction": {"parts": [{"text": instructions}]},
            "contents": [{"role": "user", "parts": [{"text": text}]}],
            "generationConfig": config}


def write_sql(question, error=None, previous_sql=None):
    """Step 1: question -> SQL. Returns (sql, reason)."""
    text = f"VIEWS:\n{SCHEMA}\n\nQUESTION: {question}"
    if error:
        text += (f"\n\nYour previous query:\n{previous_sql}\nfailed with this error:\n{error}\n"
                 "Write a corrected query.")
    reply = _call_gemini(_body(SQL_INSTRUCTIONS, text, json_reply=True, max_tokens=800))
    try:
        data = json.loads(reply)
    except ValueError:
        match = re.search(r"\{.*\}", reply, re.DOTALL)
        data = json.loads(match.group(0)) if match else {"sql": "", "reason": "I could not write a query."}
    return (data.get("sql") or "").strip(), (data.get("reason") or "").strip()


def _plain(value):
    if isinstance(value, Decimal):
        return float(value)
    if isinstance(value, (date, datetime)):
        return value.strftime("%b %Y")
    return value


def write_answer(question, rows):
    """Step 3: rows -> plain answer (grounded: only these rows)."""
    rows_text = json.dumps([{k: _plain(v) for k, v in r.items()} for r in rows], ensure_ascii=False)
    return _call_gemini(_body(ANSWER_INSTRUCTIONS, f"QUESTION: {question}\n\nROWS:\n{rows_text}"))


# ---------------------------------------------------------------------
# The whole round trip
# ---------------------------------------------------------------------
def answer_question(question, run_query):
    """
    run_query(sql) runs a SELECT as AGRITRACK_PUBLIC and returns a list of dicts.
    Returns a dict: answer, sql, rows, columns, (refused = True when the AI declined).
    """
    sql, reason = write_sql(question)
    if not sql:
        return {"answer": reason or "This question cannot be answered from the survey data.",
                "sql": "", "rows": [], "columns": [], "refused": True}

    last_error = None
    for attempt in range(2):                       # one chance to fix a failing query
        try:
            safe = check_sql(sql)
            rows = run_query(safe)
            break
        except AIError as e:
            last_error = str(e)
        except Exception as e:                     # an Oracle error, e.g. ORA-00904 wrong column
            last_error = str(e).splitlines()[0]
        if attempt == 0:
            sql, reason = write_sql(question, error=last_error, previous_sql=sql)
            if not sql:
                return {"answer": reason or "This question cannot be answered from the survey data.",
                        "sql": "", "rows": [], "columns": [], "refused": True}
    else:
        raise AIError(f"I could not find a safe way to answer this ({last_error}). "
                      "Try asking in other words, e.g. name a crop or a district.")

    answer = write_answer(question, rows)
    columns = list(rows[0].keys()) if rows else []
    return {"answer": answer, "sql": sql, "rows": [{k: _plain(v) for k, v in r.items()} for r in rows],
            "columns": columns, "refused": False}
# ask your system: a question in normal words, an answer from the views only
import hashlib
import json
import pathlib
import re
import sys
import threading
import urllib.request
from db import connect, connect_ai

MODEL = "qwen2.5-coder:3b"          # writes the SQL
ANSWER_MODEL = MODEL                # the same model writes the sentence, so the memory is not reloaded
OLLAMA_URL = "http://localhost:11434/api/generate"
MAX_ROWS = 50

# the only things the AI is allowed to read
VIEWS = {
    "v_coverage_history": "country, iso3, vaccine, year, coverage_pct   (vaccine is one of DTP3, HEPB3, HIB3, IPV1, MCV1, PCV3, POL3, RCV1, ROTAC)",
    "v_dtp3_gap": "country, iso3, year, dtp3_coverage, population, birth_rate, estimated_births, estimated_unvaccinated",
    "v_latest_gap": "country, iso3, year, dtp3_coverage, population, estimated_births, estimated_unvaccinated   (one row per country, the latest year)",
    "v_open_alerts": "alert_id, alert_type, country, vaccine, message, created_at",
    "v_overdue_by_centre": "centre, district, vaccine, overdue_doses",
    "v_predictions": "country, vaccine, target_year, method, predicted_pct   (predicted coverage of the best method)",
}

SCHEMA_PROMPT = """You write one Oracle SQL SELECT query to answer a question about vaccination coverage.
Rules: use only these views and columns, write only one SELECT, no semicolon, no explanation, no comments.
Oracle syntax only: use 'fetch first 5 rows only', never LIMIT. Compare country names with upper(country) = 'GHANA'.
Add a filter on a country, a vaccine or a year only when the question names it. If the question names no country, do not filter by country.
If the question cannot be answered with these views, or it asks to change data, write exactly: NO_ANSWER
Views:
""" + "\n".join("- " + v + " (" + c + ")" for v, c in VIEWS.items()) + """

Examples:
Question: Which 3 countries have the highest DTP3 coverage in 2020?
SQL: select country, coverage_pct from v_coverage_history where vaccine = 'DTP3' and year = 2020 order by coverage_pct desc fetch first 3 rows only
Question: What was the MCV1 coverage of Ghana from 2015 to 2020?
SQL: select year, coverage_pct from v_coverage_history where vaccine = 'MCV1' and upper(country) = 'GHANA' and year between 2015 and 2020 order by year
Question: How did the DTP3 coverage of Uganda change over the years?
SQL: select year, coverage_pct from v_coverage_history where vaccine = 'DTP3' and upper(country) = 'UGANDA' order by year
Question: How many countries have a DTP3 coverage under 70 percent in 2018?
SQL: select count(*) as countries from v_coverage_history where vaccine = 'DTP3' and year = 2018 and coverage_pct < 70
Question: Which countries have the most children not vaccinated in the latest year?
SQL: select country, year, estimated_unvaccinated from v_latest_gap order by estimated_unvaccinated desc fetch first 5 rows only
Question: Which countries have the lowest DTP3 coverage in the latest year?
SQL: select country, year, dtp3_coverage from v_latest_gap order by dtp3_coverage fetch first 5 rows only
Question: Which countries are predicted to have the lowest coverage in 2026?
SQL: select country, predicted_pct from v_predictions where target_year = 2026 order by predicted_pct fetch first 5 rows only
Question: What is the predicted DTP3 coverage of Uganda in 2026?
SQL: select predicted_pct from v_predictions where upper(country) = 'UGANDA' and target_year = 2026
Question: Which health centre has the most overdue doses?
SQL: select centre, sum(overdue_doses) as total from v_overdue_by_centre group by centre order by total desc fetch first 1 rows only
Question: Delete all the countries.
SQL: NO_ANSWER
Question: What is the weather in Kigali?
SQL: NO_ANSWER
"""

# a question that asks for an action is refused before the AI is even called
# words that show the question is about our data, so NO_ANSWER is checked once more
DOMAIN = re.compile(r"coverage|vaccin|dose|dtp3|hepb3|hib3|ipv1|mcv1|pcv3|pol3|rcv1|rotac|alert|predict|centre|unvaccinated|overdue", re.I)

ACTION_WORDS = re.compile(r"^\s*(please\s+)?(delete|remove|insert|add|update|change|modify|set|drop|create|alter|truncate|erase|reset)\b", re.I)

FORBIDDEN = re.compile(r"\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|execute|exec|begin|declare|commit|rollback|call|dbms_\w+|utl_\w+)\b|;|--|/\*", re.I)


def ask_ollama(prompt, model=MODEL, max_tokens=200):
    # keep_alive keeps the model in the memory, num_ctx and num_predict keep the work small on a small computer
    body = json.dumps({"model": model, "prompt": prompt, "stream": False, "keep_alive": "30m",
                       "options": {"temperature": 0, "stop": ["Question:"], "num_ctx": 2048, "num_predict": max_tokens}}).encode()
    req = urllib.request.Request(OLLAMA_URL, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r:
        return json.loads(r.read())["response"].strip()


def warm_up():
    # loads the model and the long fixed part of the prompt once, so the first question is faster
    try:
        ask_ollama(SCHEMA_PROMPT + "Question: hello\nSQL:", max_tokens=1)
    except Exception:
        pass


def clean_sql(text):
    # remove code fences and a last semicolon that the model may add
    text = re.sub(r"```(?:sql)?", "", text, flags=re.I).strip()
    text = re.sub(r"^sql\s*:", "", text, flags=re.I).strip()
    return text.rstrip(";").strip()


def check_literals(sql, question):
    # a country, vaccine or year that is not in the question was copied from an example
    q = question.lower()
    for lit in re.findall(r"'([^']*)'", sql):
        if lit.lower() not in q:
            return "the query uses '" + lit + "', which is not in the question"
    for year in re.findall(r"\b(?:19|20)\d\d\b", sql):
        if year not in q:
            return "the query uses the year " + year + ", which is not in the question"
    return None


def check_sql(sql):
    # the rules of safety, the same ones whatever the AI wrote
    if not re.match(r"^\s*select\b", sql, re.I):
        return "the query is not a SELECT"
    if FORBIDDEN.search(sql):
        return "the query has a forbidden word or sign"
    names = re.findall(r"\b(?:from|join)\s+([a-z_][a-z0-9_$.]*)", sql, re.I)
    if not names:
        return "the query reads no view"
    for n in names:
        if n.lower() not in VIEWS:
            return "the query reads " + n + ", which is not an allowed view"
    return None


# the chatbot never uses the connection of the person who is logged in
# it has its own connection as AI_READER, a database user that can only select from six views
_ai_conn = None
_ai_lock = threading.Lock()


def ai_connection():
    global _ai_conn
    if _ai_conn is not None:
        try:
            _ai_conn.ping()
            return _ai_conn
        except Exception:
            _ai_conn = None
    _ai_conn = connect_ai()
    # only the names of the views are found in vaxgap, the rights stay those of AI_READER
    _ai_conn.cursor().execute("alter session set current_schema = vaxgap")
    return _ai_conn


def ai_user():
    # the name of the database user that the chatbot uses, shown on the screen
    with _ai_lock:
        cur = ai_connection().cursor()
        cur.execute("select user from dual")
        return cur.fetchone()[0]


def run_sql(conn, sql):
    # conn is not used on purpose: the query runs as AI_READER, read only
    with _ai_lock:
        c = ai_connection()
        cur = c.cursor()
        cur.execute("set transaction read only")   # nothing can be changed in this transaction
        try:
            cur.execute("select * from (" + sql + ") fetch first " + str(MAX_ROWS) + " rows only")
            cols = [x[0].lower() for x in cur.description]
            return cols, cur.fetchall()
        finally:
            c.rollback()


def rows_text(cols, rows):
    lines = [" | ".join(cols)]
    for r in rows:
        lines.append(" | ".join("" if v is None else str(v) for v in r))
    return "\n".join(lines)


def plain_value(col, v):
    # a value written for a person: no 2.0 for 2, thousands separated, years left alone
    if v is None:
        return "no value"
    if isinstance(v, (int, float)):
        if col == "year":
            return str(int(v))
        return format(int(v), ",") if v == int(v) else str(v)
    return str(v)


def plain_row(cols, r):
    # one row as a short phrase, for example: Nigeria (year 2024, estimated unvaccinated 2,797,368)
    rest = [cols[j].replace("_", " ") + " " + plain_value(cols[j], r[j]) for j in range(1, len(cols))]
    return plain_value(cols[0], r[0]) + (" (" + ", ".join(rest) + ")" if rest else "")


def number_column(cols, rows):
    # the last column that holds numbers and is not the year
    for i in range(len(cols) - 1, -1, -1):
        values = [r[i] for r in rows if r[i] is not None]
        if cols[i] != "year" and values and all(isinstance(v, (int, float)) for v in values):
            return i
    return None


def facts(cols, rows, cut, detailed=True, plain=False):
    # the counting and the first, last, highest and lowest are done here, not by the AI
    n = ("at least " if cut else "") + str(len(rows))
    idx = number_column(cols, rows)
    lines = []
    if detailed and idx is not None and len(rows) > 1:
        valid = [r for r in rows if r[idx] is not None]
        def show(r):
            if plain:
                return plain_row(cols, r)
            others = " ".join(str(v) for j, v in enumerate(r) if j != idx)
            return others + " has " + cols[idx] + " " + str(r[idx])
        lines = [("first", valid[0]), ("last", valid[-1]), ("highest", max(valid, key=lambda r: r[idx])), ("lowest", min(valid, key=lambda r: r[idx]))]
        lines = [(name, show(r)) for name, r in lines]
    if plain:
        text = "I found " + n + " results."
        for name, shown in lines:
            text += " The " + name + " is " + shown + "."
        return text
    return "\n".join(["number of rows: " + n] + [name + " row: " + shown for name, shown in lines])


# the memory of the computer: a question asked before is answered at once
CACHE_FILE = pathlib.Path(__file__).with_name("ask_cache.json")
_cache_lock = threading.Lock()


def cache_key(question):
    return re.sub(r"\s+", " ", question.strip().lower()).rstrip("?.! ")


def cache_load():
    try:
        return json.loads(CACHE_FILE.read_text(encoding="utf-8"))
    except Exception:
        return {}


def rows_id(cols, rows):
    # a short sign of the rows, so that a saved sentence is used only for the same data
    return hashlib.md5(json.dumps([cols, rows], default=str).encode()).hexdigest()


def cache_save(key, sql, rid, text):
    try:
        with _cache_lock:
            data = cache_load()
            entry = data.pop(key, {"sql": sql, "answers": {}})
            entry["sql"] = sql
            entry["answers"][rid] = text
            data[key] = entry
            for old in list(data)[:max(0, len(data) - 300)]:     # only the last 300 questions are kept
                del data[old]
            tmp = CACHE_FILE.with_suffix(".tmp")
            tmp.write_text(json.dumps(data, indent=1), encoding="utf-8")
            tmp.replace(CACHE_FILE)
    except Exception:
        pass        # the memory is only a help, the answer is given anyway


def generate_query(conn, question, step):
    # asks the AI for a query and checks it, with one more try if the query is refused
    sql, error = None, None
    prompt = SCHEMA_PROMPT + "Question: " + question + "\nSQL:"
    for attempt in range(2):
        sql = clean_sql(ask_ollama(prompt))
        if sql.upper().startswith("NO_ANSWER"):
            if attempt == 0 and DOMAIN.search(question):
                prompt = SCHEMA_PROMPT + "Question: " + question + "\nYou wrote NO_ANSWER but this question can be answered with the views. Write the query.\nSQL:"
                continue
            return {"status": "noanswer"}
        error = check_sql(sql) or check_literals(sql, question)
        if not error:
            try:
                step("Reading the data...")
                cols, rows = run_sql(conn, sql)
                return {"status": "ok", "sql": sql, "cols": cols, "rows": rows}
            except Exception as e:
                error = "the database refused the query: " + str(e).split("\n")[0]
        prompt = SCHEMA_PROMPT + "Question: " + question + "\nYour last query was refused (" + error + "). Write a new correct query.\nSQL:"
    return {"status": "fail", "sql": sql, "error": error}


def _ask(conn, question, progress=None):
    # the whole work, the result is a dictionary so that a screen or a script can show it
    # progress is an optional function that receives a short message for each stage
    def step(text):
        if progress:
            progress(text)

    out = {"text": "", "sql": None, "cols": None, "rows": None, "notes": []}
    if ACTION_WORDS.match(question):
        out["text"] = "I can only answer questions about the data. I cannot change anything."
        return out
    step("Understanding your question...")

    # a query remembered from before is checked again and run again, so the numbers are always fresh
    key = cache_key(question)
    entry = cache_load().get(key)
    got = None
    if entry and not (check_sql(entry["sql"]) or check_literals(entry["sql"], question)):
        try:
            step("Reading the data...")
            cols, rows = run_sql(conn, entry["sql"])
            got = {"status": "ok", "sql": entry["sql"], "cols": cols, "rows": rows}
            out["notes"].append("the query was found in the memory of the computer")
        except Exception:
            got = None
    if got is None:
        entry = None
        got = generate_query(conn, question, step)
    if got["status"] == "noanswer":
        out["text"] = "This question cannot be answered with the data of this system."
        return out
    if got["status"] == "fail":
        out["sql"] = got["sql"]
        out["text"] = "I could not answer this question from the data."
        out["notes"].append(got["error"])
        return out

    sql, cols, rows = got["sql"], got["cols"], got["rows"]
    out["sql"], out["cols"], out["rows"] = sql, cols, rows
    if not rows:
        out["text"] = "No data found for this question."      # no AI call, nothing can be invented
        return out
    rid = rows_id(cols, rows)

    def done(text):
        out["text"] = text
        cache_save(key, sql, rid, text)
        return out

    # the same question on the same data: the sentence of the last time is used
    if entry and rid in entry.get("answers", {}):
        out["text"] = entry["answers"][rid]
        out["notes"].append("the answer was found in the memory of the computer")
        return out

    is_cut = len(rows) >= MAX_ROWS
    cut = ("The rows are cut, say that only the first " + str(MAX_ROWS) + " rows were seen. ") if is_cut else ""
    more = "at least " if is_cut else ""
    long_list = len(rows) > 10
    # a count is made by the program, never guessed by the AI
    if len(rows) == 1 and len(cols) == 1:
        return done("The answer is " + plain_value(cols[0], rows[0][0]) + ".")
    if re.match(r"\s*how many", question, re.I) and len(rows) > 1:
        return done("The answer is " + more + str(len(rows)) + " (counted from the data).")
    table = rows_text(cols, rows)
    if is_cut:
        table += "\n(only the first " + str(MAX_ROWS) + " rows are shown, there may be more)"
    facts_text = facts(cols, rows, is_cut, detailed=long_list)
    # a long table is not given to the AI, only the facts counted here, so it cannot misread it
    if long_list:
        given = "Facts:\n" + facts_text + "\n(the full list of rows is shown to the person in a table, you do not have it)"
        how = "Use the facts. "
    else:
        given = "Rows:\n" + table
        how = "Mention the rows in the order given, each with its values. "
    final = ("Answer the question using ONLY the data below. Write numbers exactly as they appear. "
             "Do not add any number, name or fact that is not below. Do not describe a trend or a cause. " + how + cut +
             "Answer in one or two short sentences.\nQuestion: " + question + "\n" + given)
    step("Writing the answer...")
    text = ask_ollama(final, ANSWER_MODEL, max_tokens=120)
    # the check: every number of the answer must exist in what the AI was given
    allowed = numbers_in(given + " " + question)
    if not numbers_in(text) <= allowed:
        out["notes"].append("the AI wrote a number that is not in the data, so the answer is built from the facts")
        text = facts(cols, rows, is_cut, detailed=True, plain=True)
    # a short list must name every row, if the AI missed one the program lists them all in order
    elif not long_list and any(plain_value(cols[0], r[0]) not in text for r in rows):
        out["notes"].append("the AI left out a row, so the answer lists all the rows")
        text = "\n".join(str(i + 1) + ". " + plain_row(cols, r) for i, r in enumerate(rows))
    return done(text)


def ask(conn, question, progress=None):
    # the answer always names the views it comes from
    out = _ask(conn, question, progress)
    if out.get("sql") and out.get("rows") and out.get("text"):
        views = sorted(set(n.lower() for n in re.findall(r"\b(?:from|join)\s+([a-z_][a-z0-9_$.]*)", out["sql"], re.I)))
        if views:
            out["text"] += " (source: " + ", ".join(views) + ")"
    return out


def answer(conn, question):
    # the same work for the command line, it also prints the query and the table
    out = ask(conn, question)
    if out["sql"]:
        print("SQL used:", out["sql"])
    if out["rows"]:
        print(rows_text(out["cols"], out["rows"]))
    for note in out["notes"]:
        print("(" + note + ")")
    return out["text"]


def numbers_in(text):
    # all the numbers of a text, written without thousand separators
    found = set()
    for n in re.findall(r"\d[\d,]*\.?\d*", text):
        try:
            found.add(float(n.replace(",", "").rstrip(".")))
        except ValueError:
            pass
    return found


if __name__ == "__main__":
    conn = None          # the chatbot has its own read-only connection
    print("connected as", ai_user())
    print("Ask your system. Examples:")
    print("  Which 5 countries have the lowest DTP3 coverage in the latest year?")
    print("  What was the DTP3 coverage of Rwanda over the years?")
    print("  Which countries are predicted to have the lowest coverage in 2026?")
    print("Type exit to stop.")
    while True:
        q = input("\nYour question: ").strip()
        if q.lower() in ("exit", "quit", ""):
            break
        print("\nAnswer:", answer(conn, q))

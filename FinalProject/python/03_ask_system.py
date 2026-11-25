# ask your system: a question in normal words, an answer from the views only
import json
import re
import sys
import urllib.request
from db import connect

MODEL = "qwen2.5-coder:3b"          # writes the SQL
ANSWER_MODEL = "qwen2.5:3b"         # writes the sentence of the answer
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


def ask_ollama(prompt, model=MODEL):
    body = json.dumps({"model": model, "prompt": prompt, "stream": False, "options": {"temperature": 0, "stop": ["Question:"]}}).encode()
    req = urllib.request.Request(OLLAMA_URL, data=body, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=600) as r:
        return json.loads(r.read())["response"].strip()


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


def run_sql(conn, sql):
    cur = conn.cursor()
    cur.execute("set transaction read only")   # nothing can be changed in this transaction
    try:
        cur.execute("select * from (" + sql + ") fetch first " + str(MAX_ROWS) + " rows only")
        cols = [c[0].lower() for c in cur.description]
        return cols, cur.fetchall()
    finally:
        conn.rollback()


def rows_text(cols, rows):
    lines = [" | ".join(cols)]
    for r in rows:
        lines.append(" | ".join("" if v is None else str(v) for v in r))
    return "\n".join(lines)


def facts(cols, rows, cut, detailed=True):
    # the counting and the first, last, highest and lowest are done here, not by the AI
    out = ["number of rows: " + ("at least " if cut else "") + str(len(rows))]
    idx = None
    for i in range(len(cols) - 1, -1, -1):
        values = [r[i] for r in rows if r[i] is not None]
        if cols[i] != "year" and values and all(isinstance(v, (int, float)) for v in values):
            idx = i
            break
    if detailed and idx is not None and len(rows) > 1:
        valid = [r for r in rows if r[idx] is not None]
        def show(r):
            others = " ".join(str(v) for j, v in enumerate(r) if j != idx)
            return others + " has " + cols[idx] + " " + str(r[idx])
        out.append("first row: " + show(valid[0]))
        out.append("last row: " + show(valid[-1]))
        out.append("highest: " + show(max(valid, key=lambda r: r[idx])))
        out.append("lowest: " + show(min(valid, key=lambda r: r[idx])))
    return "\n".join(out)


def answer(conn, question):
    if ACTION_WORDS.match(question):
        return "I can only answer questions about the data. I cannot change anything."
    sql, error = None, None
    prompt = SCHEMA_PROMPT + "Question: " + question + "\nSQL:"
    for attempt in range(2):          # one more try if the first query is refused or fails
        sql = clean_sql(ask_ollama(prompt))
        if sql.upper().startswith("NO_ANSWER"):
            if attempt == 0 and DOMAIN.search(question):
                prompt = SCHEMA_PROMPT + "Question: " + question + "\nYou wrote NO_ANSWER but this question can be answered with the views. Write the query.\nSQL:"
                continue
            return "This question cannot be answered with the data of this system."
        error = check_sql(sql) or check_literals(sql, question)
        if not error:
            try:
                cols, rows = run_sql(conn, sql)
                break
            except Exception as e:
                error = "the database refused the query: " + str(e).split("\n")[0]
        prompt = SCHEMA_PROMPT + "Question: " + question + "\nYour last query was refused (" + error + "). Write a new correct query.\nSQL:"
    else:
        print("SQL tried:", sql)
        return "I could not answer this question from the data (" + error + ")."
    print("SQL used:", sql)
    if not rows:
        return "No data found for this question."      # no AI call, nothing can be invented
    table = rows_text(cols, rows)
    cut = ""
    is_cut = len(rows) >= MAX_ROWS
    if is_cut:
        table += "\n(only the first " + str(MAX_ROWS) + " rows are shown, there may be more)"
        cut = "The rows are cut, say that only the first " + str(MAX_ROWS) + " rows were seen. "
    print(table)
    long_list = len(rows) > 10
    facts_text = facts(cols, rows, is_cut, detailed=long_list)
    more = "at least " if is_cut else ""
    # a count is made by the program, never guessed by the AI
    if len(rows) == 1 and len(cols) == 1:
        return "The answer is " + str(rows[0][0]) + "."
    if re.match(r"\s*how many", question, re.I) and len(rows) > 1:
        return "The answer is " + more + str(len(rows)) + " (the number of rows found in the data).\n\nChecked facts (counted from the data):\n" + facts_text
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
    text = ask_ollama(final, ANSWER_MODEL)
    # the check: every number of the answer must exist in what the AI was given
    allowed = numbers_in(given + " " + question)
    if not numbers_in(text) <= allowed:
        print("(the AI wrote a number that is not in the data, so the answer is built from the facts)")
        text = "From the data: " + facts_text.replace("\n", "; ") + "."
    # a short list must name every row, if the AI missed one the program lists them all in order
    if not long_list and any(str(r[0]) not in text for r in rows):
        print("(the AI left out a row, so the answer lists all the rows)")
        text = "In this order: " + "; ".join(" ".join("" if v is None else str(v) for v in r) for r in rows) + "."
    return text + "\n\nChecked facts (counted from the data):\n" + facts_text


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
    conn = connect()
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
    conn.close()

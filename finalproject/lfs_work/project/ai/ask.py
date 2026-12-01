"""Ask the system a question in plain words and get a plain-text answer.

    python ai/ask.py "Which district had the highest youth unemployment in 2025?"
    python ai/ask.py                       (type questions, empty line to stop)
    python ai/ask.py --no-llm "..."        (keyword mode, without Ollama)

How it works (the AI cannot invent numbers or change data):
  1. UNDERSTAND : clear key words (district, education, sector, forecast...) decide the
                  question type at once. Free-form questions without them go to Ollama
                  (local model), which picks one type from INTENTS. Years and women/men are
                  read from the text itself. If Ollama is off, the key words are used.
  2. FETCH      : a fixed SELECT runs on the Oracle views as LFS_AI (read-only account).
  3. ANSWER     : the sentence is built from the rows Oracle returned.
"""
import json, os, re, sys
import oracledb

DSN     = os.getenv("LFS_DSN", "localhost:1521/XEPDB1")
AI_PWD  = os.getenv("LFS_AI_PASSWORD", "Ai#2026")
MODEL   = os.getenv("OLLAMA_MODEL", "qwen2.5:1.5b")
V       = "lfs_owner."          # the views belong to LFS_OWNER; LFS_AI may only SELECT them
YEARS   = range(2017, 2026)     # survey years
FUTURE  = range(2026, 2031)     # forecast years

_conn = None
def rows(sql, **binds):
    """Run one SELECT as the read-only AI account."""
    global _conn
    if _conn is None:
        _conn = oracledb.connect(user="lfs_ai", password=AI_PWD, dsn=DSN)
    with _conn.cursor() as cur:
        cur.execute(sql, binds)
        return cur.fetchall()

def latest():
    return rows(f"SELECT MAX(survey_year) FROM {V}v_q1_trend")[0][0]

# ---------------------------------------------------------------- answers
# Each function gets the year(s) / group and returns one plain-text answer.

def a_youth_rate(year, **_):
    r = rows(f"SELECT youth_rate, unemployment_rate, adult_rate FROM {V}v_q1_trend WHERE survey_year = :y", y=year)
    y, a, ad = r[0]
    return (f"In {year}, youth (16-30) unemployment was {y:.1f}% "
            f"(all ages 16+: {a:.1f}%, adults 31+: {ad:.1f}%).")

def a_trend(**_):
    r = rows(f"SELECT survey_year, youth_rate FROM {V}v_q1_trend ORDER BY survey_year")
    first, last = r[0], r[-1]
    peak = max(r, key=lambda x: x[1])
    low = min(r, key=lambda x: x[1])
    return (f"Youth unemployment was {first[1]:.1f}% in {first[0]}, peaked at {peak[1]:.1f}% in {peak[0]}, "
            f"and was {last[1]:.1f}% in {last[0]}"
            + (f", the lowest of the {len(r)} years." if low == last else f" (lowest: {low[1]:.1f}% in {low[0]})."))

def a_by_sex(year, **_):
    r = {k: round(v, 1) for k, v in rows(f"SELECT sex, youth_rate FROM {V}v_q2_by_sex WHERE survey_year = :y", y=year)}
    gap = r["Female"] - r["Male"]
    return (f"In {year}, youth unemployment was {r['Female']:.1f}% for young women and {r['Male']:.1f}% "
            f"for young men: women were {abs(gap):.1f} points {'higher' if gap > 0 else 'lower'}.")

def a_by_area(year, **_):
    r = dict(rows(f"""SELECT area, youth_rate FROM {V}v_q2_by_area
                      WHERE survey_year = :y AND area IS NOT NULL""", y=year))
    if not r:
        return f"Urban or rural area was not recorded in the {year} survey."
    hi = max(r, key=r.get)
    return (f"In {year}, youth unemployment was {r['Urban']:.1f}% in urban areas and {r['Rural']:.1f}% "
            f"in rural areas ({hi.lower()} was higher).")

def _districts(year, desc):
    r = rows(f"""SELECT district_name, youth_rate, youth_sample FROM {V}v_q2_by_district
                 WHERE survey_year = :y AND youth_rate IS NOT NULL
                 ORDER BY youth_rate {'DESC' if desc else 'ASC'} FETCH FIRST 3 ROWS ONLY""", y=year)
    return ", ".join(f"{d} ({v:.1f}%)" for d, v, _ in r)

def a_districts_high(year, **_):
    return f"In {year}, the districts with the highest youth unemployment were {_districts(year, True)}."

def a_districts_low(year, **_):
    return f"In {year}, the districts with the lowest youth unemployment were {_districts(year, False)}."

def a_education(year, **_):
    r = rows(f"""SELECT education, youth_rate FROM {V}v_q3_by_education
                 WHERE survey_year = :y ORDER BY edu_level_id""", y=year)
    top = max(r, key=lambda x: x[1])
    return (f"In {year}, youth unemployment by education was: "
            + "; ".join(f"{e} {v:.1f}%" for e, v in r)
            + f". The highest was {top[0].lower()} ({top[1]:.1f}%).")

def a_groups(year, **_):
    r = rows(f"""SELECT sex, area, education, youth_rate FROM {V}v_q4_high_risk_groups
                 WHERE survey_year = :y ORDER BY rank_in_year FETCH FIRST 3 ROWS ONLY""", y=year)
    return (f"In {year}, the young people facing the highest unemployment were: "
            + "; ".join(f"{s.lower()}, {a.lower()}, {e.lower()} ({v:.1f}%)" for s, a, e, v in r) + ".")

def a_sectors(**_):
    r = rows(f"""SELECT sector_name, growth_pct, base_year, last_year, national_growth_pct
                 FROM {V}v_q5_sector_evidence WHERE evidence_score = 3 ORDER BY jobs DESC""")
    if not r:
        return "No sector meets all three investment criteria."
    return (f"Sectors with the strongest evidence for job-creating investment ({r[0][2]}-{r[0][3]}): "
            + ", ".join(f"{s} (+{g:.0f}% jobs)" for s, g, *_ in r)
            + f". Each grew faster than all jobs (+{r[0][4]:.0f}%), employs more youth than average"
              " and pays at least the national median income.")

def a_forecast(year, group=None, **_):
    g = group or "ALL"
    r = rows(f"""SELECT predicted_value, backtest_mae, method FROM {V}v_ai_forecast
                 WHERE group_value = :g AND target_year = :y""", g=g, y=year)
    v, mae, m = r[0]
    who = {"ALL": "youth (16-30)", "Female": "young women", "Male": "young men"}[g]
    return (f"The forecast unemployment rate for {who} in {year} is {v:.1f}% (+/- {mae:.1f} points, "
            f"{m.capitalize()} method). It continues the past trend and cannot see new shocks.")

def a_compare(year, year2, **_):
    r = {k: round(v, 1) for k, v in rows(f"""SELECT survey_year, youth_rate FROM {V}v_q1_trend
                                             WHERE survey_year IN (:a, :b)""", a=year, b=year2)}
    d = r[year2] - r[year]
    return (f"Youth unemployment was {r[year]:.1f}% in {year} and {r[year2]:.1f}% in {year2}: "
            f"{'up' if d > 0 else 'down'} {abs(d):.1f} points.")

def a_method(**_):
    r = rows(f"SELECT method, backtest_mae, is_selected FROM {V}v_ai_backtest WHERE group_value = 'ALL'")
    best = [m for m, _, s in r if s == "Y"][0]
    return (f"{best.capitalize()} performed better in the backtest (predicting 2023-2025 from 2017-2022): "
            + ", ".join(f"{m.capitalize()} missed by {e:.2f} points on average" for m, e, _ in r) + ".")

INTENTS = {   # name: (answer function, what it means - shown to the model)
    "youth_rate":     (a_youth_rate,     "youth unemployment rate in one year"),
    "trend":          (a_trend,          "how youth unemployment changed over all years, peak"),
    "by_sex":         (a_by_sex,         "women vs men, female vs male, gender"),
    "by_area":        (a_by_area,        "urban vs rural, city vs village"),
    "districts_high": (a_districts_high, "districts with the highest unemployment"),
    "districts_low":  (a_districts_low,  "districts with the lowest unemployment"),
    "education":      (a_education,      "unemployment by education level, school, university"),
    "groups":         (a_groups,         "which groups of young people are most affected"),
    "sectors":        (a_sectors,        "sectors / industries to invest in, job creation"),
    "forecast":       (a_forecast,       "prediction / forecast for a future year 2026-2030"),
    "compare":        (a_compare,        "compare two years"),
    "method":         (a_method,         "which forecasting method is better, backtest, accuracy"),
}

# ---------------------------------------------------------------- understanding
KEYWORDS = [   # checked in this order; the first match wins
    ("method",         r"method|backtest|accura|reliab|mae\b"),
    ("forecast",       r"forecast|predict|future|will be|expected|next year|20(2[6-9]|30)"),
    ("sectors",        r"sector|invest|industr|job creat"),
    ("districts_low",  r"district.*(lowest|least|best)|(lowest|least|best).*district"),
    ("districts_high", r"district|where"),
    ("education",      r"educat|school|universit|secondary|primary|tvet|degree|graduat|diploma|qualif|studie"),
    ("groups",         r"group|most affected|at risk|who (is|are)"),
    ("by_sex",         r"women|woman|female|\bmen\b|\bman\b|male|sex|gender|girl|boy"),
    ("by_area",        r"urban|rural|area|city|village"),
    ("trend",          r"trend|change|since|over time|peak|history|evolv"),
    ("youth_rate",     r"unemploy|jobless|rate"),
]

def by_keywords(q):
    q = q.lower()
    return next((name for name, pattern in KEYWORDS if re.search(pattern, q)), "unknown")

def by_ollama(q):
    """Ask the local model to pick the question type. Returns None if Ollama is not available."""
    try:
        import ollama
        menu = "\n".join(f"- {k}: {d}" for k, (_, d) in INTENTS.items())
        prompt = (f"Classify this question about youth unemployment in Rwanda.\nQuestion types:\n{menu}\n"
                  f"- unknown: anything else (not about unemployment in Rwanda)\n"
                  'Examples: "Which district is worst?" -> districts_high; '
                  '"Which method is more accurate?" -> method; "Do graduates find jobs?" -> education\n\n'
                  f"Question: {q}\n"
                  'Reply with JSON only: {"intent": "<type>"}')
        reply = ollama.Client(timeout=60).generate(model=MODEL, prompt=prompt, format="json",
                                                   options={"temperature": 0})
        data = json.loads(reply["response"])
        return data if data.get("intent") in INTENTS or data.get("intent") == "unknown" else None
    except Exception:
        return None

def understand(q, use_llm=True):
    """Clear key words decide first; Ollama handles free-form questions; years and sex come from the text."""
    intent, source = by_keywords(q), "keywords"
    if use_llm and intent in ("youth_rate", "unknown"):      # no clear key word: let the model decide
        data = by_ollama(q)
        if data:
            intent, source = data["intent"], f"ollama {MODEL}"
    years = sorted({int(y) for y in re.findall(r"\b(20[1-3]\d)\b", q)})
    if len(years) == 2 and intent in ("youth_rate", "trend", "unknown"):
        intent = "compare"                       # "from 2021 to 2025" = a comparison of two years
    elif intent == "compare" and len(years) < 2:
        intent = by_keywords(q)                  # "women vs men" is not a comparison of years
    group = ("Female" if re.search(r"women|woman|female|girl", q, re.I) else
             "Male" if re.search(r"\bmen\b|\bman\b|\bmale|boy", q, re.I) else None)
    return intent, years, group, source

# ---------------------------------------------------------------- ask
def ask(question, use_llm=True):
    """Return {'answer', 'intent', 'years', 'group', 'understood_by'}."""
    intent, years, group, source = understand(question, use_llm)
    info = {"intent": intent, "years": years, "group": group, "understood_by": source}
    if intent == "unknown":
        return {**info, "answer": "I can only answer questions about youth unemployment in Rwanda "
                                  "(rates, sex, area, districts, education, groups, sectors, forecasts)."}
    last = latest()
    if intent == "forecast":
        year = years[-1] if years else last + 1
        if year in YEARS:                       # a past year: give the real value instead
            intent, info["intent"] = "youth_rate", "youth_rate"
        elif year not in FUTURE:
            return {**info, "answer": f"I only have forecasts for {FUTURE[0]}-{FUTURE[-1]}."}
    else:
        year = years[0] if years else last
        if any(y not in YEARS for y in years) or year not in YEARS:
            return {**info, "answer": f"I only have survey data for {YEARS[0]}-{YEARS[-1]} "
                                      f"(and forecasts for {FUTURE[0]}-{FUTURE[-1]})."}
    year2 = years[1] if len(years) > 1 else None
    return {**info, "answer": INTENTS[intent][0](year=year, year2=year2, group=group)}

if __name__ == "__main__":
    args = sys.argv[1:]
    use_llm = "--no-llm" not in args
    args = [a for a in args if a != "--no-llm"]
    questions = [" ".join(args)] if args else iter(lambda: input("\nQuestion: ").strip(), "")
    for q in questions:
        r = ask(q, use_llm)
        print(r["answer"])
        print(f"   (understood by {r['understood_by']}: {r['intent']}, years {r['years'] or 'latest'}"
              f"{', ' + r['group'] if r['group'] else ''})")

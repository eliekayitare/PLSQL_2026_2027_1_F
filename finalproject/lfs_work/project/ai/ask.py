"""Ask the system a question in plain words and get a plain-text answer.

    python ai/ask.py "Which district had the highest youth unemployment in 2025?"
    python ai/ask.py                       (type questions, empty line to stop)
    python ai/ask.py --no-llm "..."        (key-word mode, without Ollama)

How it works (the AI cannot invent numbers or change data):
  1. CHECK      : is the question about our data (jobs, youth, Rwanda, a district...)?
                  Is it finished ("... look like in" is not)?        If not, say so.
  2. UNDERSTAND : clear key words decide the question type; free-form questions go to
                  Ollama (local model). Years, women/men, district / province are read
                  from the text itself.
  3. FETCH      : a fixed SELECT on the answer views, as LFS_AI (read-only account).
  4. ANSWER     : one sentence built from the rows Oracle returned.
"""
import json, os, re, sys
import oracledb

DSN    = os.getenv("LFS_DSN", "localhost:1521/XEPDB1")
AI_PWD = os.getenv("LFS_AI_PASSWORD", "Ai#2026")
MODEL  = os.getenv("OLLAMA_MODEL", "qwen2.5:1.5b")
V      = "lfs_owner."          # the views belong to LFS_OWNER; LFS_AI may only SELECT them
YEARS  = range(2017, 2026)     # survey years
FUTURE = range(2026, 2031)     # forecast years

_conn = None
def rows(sql, **binds):
    """Run one SELECT as the read-only AI account."""
    global _conn
    if _conn is None:
        _conn = oracledb.connect(user="lfs_ai", password=AI_PWD, dsn=DSN)
    with _conn.cursor() as cur:
        cur.execute(sql, binds)
        return cur.fetchall()

_cache = {}
def once(key, sql):
    """Small lists read once (latest year, district names)."""
    if key not in _cache:
        _cache[key] = rows(sql)
    return _cache[key]

def latest():
    return once("latest", f"SELECT MAX(survey_year) FROM {V}v_q1_trend")[0][0]

def districts():
    return [r[0] for r in once("districts", f"SELECT DISTINCT district_name FROM {V}v_q2_by_district")]

PROVINCES = {   # words in the question -> province name in the data
    r"\bkigali\b":                 "Kigali City",
    r"\bsouth(ern)?\b":            "Southern Province",
    r"\bwest(ern)?\b":             "Western Province",
    r"\bnorth(ern)?\b":            "Northern Province",
    r"\beast(ern)?\b":             "Eastern Province",
}

# ================================================================== answers
# Each function gets what was read from the question and returns one sentence.

def a_youth_rate(year, **_):
    y, a, ad = rows(f"SELECT youth_rate, unemployment_rate, adult_rate FROM {V}v_q1_trend "
                    "WHERE survey_year = :y", y=year)[0]
    return (f"In {year}, youth (16-30) unemployment was {y:.1f}% "
            f"(all ages 16+: {a:.1f}%, adults 31+: {ad:.1f}%).")

def a_employment(year, **_):
    p, e = rows(f"SELECT youth_participation, youth_employment_ratio FROM {V}v_q1_trend "
                "WHERE survey_year = :y", y=year)[0]
    return (f"In {year}, {p:.1f}% of young people (16-30) were in the labour force "
            f"and {e:.1f}% had a job (employment-to-population ratio).")

def a_trend(**_):
    r = rows(f"SELECT survey_year, youth_rate FROM {V}v_q1_trend ORDER BY survey_year")
    first, last = r[0], r[-1]
    peak, low = max(r, key=lambda x: x[1]), min(r, key=lambda x: x[1])
    return (f"Youth unemployment was {first[1]:.1f}% in {first[0]}, peaked at {peak[1]:.1f}% in {peak[0]}, "
            f"and was {last[1]:.1f}% in {last[0]}"
            + (f", the lowest of the {len(r)} years." if low == last else f" (lowest: {low[1]:.1f}% in {low[0]})."))

def a_by_sex(year, **_):
    r = {k: round(v, 1) for k, v in rows(f"SELECT sex, youth_rate FROM {V}v_q2_by_sex "
                                         "WHERE survey_year = :y", y=year)}
    gap = r["Female"] - r["Male"]
    return (f"In {year}, youth unemployment was {r['Female']:.1f}% for young women and {r['Male']:.1f}% "
            f"for young men: women were {abs(gap):.1f} points {'higher' if gap > 0 else 'lower'}.")

def a_by_area(year, **_):
    r = dict(rows(f"SELECT area, youth_rate FROM {V}v_q2_by_area "
                  "WHERE survey_year = :y AND area IS NOT NULL", y=year))
    if not r:
        return f"Urban or rural area was not recorded in the {year} survey."
    hi = max(r, key=r.get)
    return (f"In {year}, youth unemployment was {r['Urban']:.1f}% in urban areas and {r['Rural']:.1f}% "
            f"in rural areas ({hi.lower()} was higher).")

def _top3(year, desc):
    r = rows(f"SELECT district_name, youth_rate FROM {V}v_q2_by_district "
             f"WHERE survey_year = :y AND youth_rate IS NOT NULL "
             f"ORDER BY youth_rate {'DESC' if desc else 'ASC'} FETCH FIRST 3 ROWS ONLY", y=year)
    return ", ".join(f"{d} ({v:.1f}%)" for d, v in r)

def a_districts_high(year, **_):
    return f"In {year}, the districts with the highest youth unemployment were {_top3(year, True)}."

def a_districts_low(year, **_):
    return f"In {year}, the districts with the lowest youth unemployment were {_top3(year, False)}."

def a_provinces(year, best=False, **_):
    r = rows(f"SELECT province_name, youth_rate FROM {V}v_q2_by_province "
             f"WHERE survey_year = :y AND youth_rate IS NOT NULL ORDER BY youth_rate {'ASC' if best else 'DESC'}", y=year)
    return (f"In {year}, youth unemployment by province, from {'lowest to highest' if best else 'highest to lowest'}: "
            + ", ".join(f"{p} ({v:.1f}%)" for p, v in r) + ".")

def a_place(year, place, year2=None, **_):
    """Youth unemployment in one district or province, with its rank (one or two years)."""
    kind, name = place
    view, col = ("v_q2_by_district", "district_name") if kind == "district" else ("v_q2_by_province", "province_name")
    def one(y):
        r = rows(f"SELECT {col}, youth_rate FROM {V}{view} "
                 f"WHERE survey_year = :y AND youth_rate IS NOT NULL ORDER BY youth_rate DESC", y=y)
        rank = [n for n, _ in r].index(name) + 1
        where = "the highest" if rank == 1 else "the lowest" if rank == len(r) else f"number {rank}"
        return r[rank - 1][1], f"{where} of {len(r)} {kind}s"
    v, place1 = one(year)
    if year2 is None:
        return f"In {year}, youth unemployment in {name} was {v:.1f}% ({place1})."
    v2, place2 = one(year2)
    d = round(v2, 1) - round(v, 1)
    return (f"Youth unemployment in {name} was {v:.1f}% in {year} ({place1}) and {v2:.1f}% in {year2} "
            f"({place2}): {'up' if d > 0 else 'down'} {abs(d):.1f} points.")

def a_education(year, **_):
    r = rows(f"SELECT education, youth_rate FROM {V}v_q3_by_education "
             "WHERE survey_year = :y ORDER BY edu_level_id", y=year)
    top = max(r, key=lambda x: x[1])
    return (f"In {year}, youth unemployment by education was: " + "; ".join(f"{e} {v:.1f}%" for e, v in r)
            + f". The highest was {top[0].lower()} ({top[1]:.1f}%).")

def a_groups(year, **_):
    r = rows(f"SELECT sex, area, education, youth_rate FROM {V}v_q4_high_risk_groups "
             "WHERE survey_year = :y ORDER BY rank_in_year FETCH FIRST 3 ROWS ONLY", y=year)
    return (f"In {year}, the young people facing the highest unemployment were: "
            + "; ".join(f"{s.lower()}, {a.lower()}, {e.lower()} ({v:.1f}%)" for s, a, e, v in r) + ".")

def a_sectors(**_):
    r = rows(f"SELECT sector_name, growth_pct, base_year, last_year, national_growth_pct "
             f"FROM {V}v_q5_sector_evidence WHERE evidence_score = 3 ORDER BY jobs DESC")
    if not r:
        return "No sector meets all three investment criteria."
    return (f"Sectors with the strongest evidence for job-creating investment ({r[0][2]}-{r[0][3]}): "
            + ", ".join(f"{s} (+{g:.0f}% jobs)" for s, g, *_ in r)
            + f". Each grew faster than all jobs (+{r[0][4]:.0f}%), employs more youth than average"
              " and pays at least the national median income.")

def a_forecast(year, group=None, **_):
    g = group or "ALL"
    v, mae, m = rows(f"SELECT predicted_value, backtest_mae, method FROM {V}v_ai_forecast "
                     "WHERE group_value = :g AND target_year = :y", g=g, y=year)[0]
    who = {"ALL": "youth (16-30)", "Female": "young women", "Male": "young men"}[g]
    return (f"The forecast unemployment rate for {who} in {year} is {v:.1f}% (+/- {mae:.1f} points, "
            f"{m.capitalize()} method). It continues the past trend and cannot see new shocks.")

def a_forecast_path(group=None):
    g = group or "ALL"
    r = rows(f"SELECT target_year, predicted_value, backtest_mae, method FROM {V}v_ai_forecast "
             "WHERE group_value = :g ORDER BY target_year", g=g)
    who = {"ALL": "youth (16-30)", "Female": "young women", "Male": "young men"}[g]
    (y1, v1, mae, m), (yn, vn, *_) = r[0], r[-1]
    return (f"Based on the past trend ({YEARS[0]}-{YEARS[-1]}), unemployment for {who} is forecast at {v1:.1f}% in {y1}, "
            f"going {'down' if vn < v1 else 'up'} to {vn:.1f}% in {yn} ("
            + ", ".join(f"{v:.1f}% in {y}" for y, v, *_ in r)
            + f"; +/- {mae:.1f} points, {m.capitalize()} method). The forecast cannot see new shocks.")

def a_compare(year, year2, **_):
    r = {k: round(v, 1) for k, v in rows(f"SELECT survey_year, youth_rate FROM {V}v_q1_trend "
                                         "WHERE survey_year IN (:a, :b)", a=year, b=year2)}
    d = r[year2] - r[year]
    return (f"Youth unemployment was {r[year]:.1f}% in {year} and {r[year2]:.1f}% in {year2}: "
            f"{'up' if d > 0 else 'down'} {abs(d):.1f} points.")

def a_method(**_):
    r = rows(f"SELECT method, backtest_mae, is_selected FROM {V}v_ai_backtest WHERE group_value = 'ALL'")
    best = [m for m, _, s in r if s == "Y"][0]
    return (f"{best.capitalize()} performed better in the backtest (predicting 2023-2025 from 2017-2022): "
            + ", ".join(f"{m.capitalize()} missed by {e:.2f} points on average" for m, e, _ in r) + ".")

SOURCE = {     # the Oracle view each answer is read from (named in every answer)
    "youth_rate": "V_Q1_TREND", "employment": "V_Q1_TREND", "trend": "V_Q1_TREND", "compare": "V_Q1_TREND",
    "by_sex": "V_Q2_BY_SEX", "by_area": "V_Q2_BY_AREA", "districts_high": "V_Q2_BY_DISTRICT",
    "districts_low": "V_Q2_BY_DISTRICT", "provinces": "V_Q2_BY_PROVINCE", "education": "V_Q3_BY_EDUCATION",
    "groups": "V_Q4_HIGH_RISK_GROUPS", "sectors": "V_Q5_SECTOR_EVIDENCE", "forecast": "V_AI_FORECAST",
    "method": "V_AI_BACKTEST",
}

INTENTS = {   # name: (answer function, meaning shown to the model, needs a survey year?)
    "youth_rate":     (a_youth_rate,     "youth unemployment rate in one year",                  True),
    "employment":     (a_employment,     "employment rate, labour force participation, who has a job", True),
    "trend":          (a_trend,          "how youth unemployment changed over all years, peak",  False),
    "by_sex":         (a_by_sex,         "women vs men, female vs male, gender",                 True),
    "by_area":        (a_by_area,        "urban vs rural, city vs village",                      True),
    "districts_high": (a_districts_high, "districts with the highest unemployment",              True),
    "districts_low":  (a_districts_low,  "districts with the lowest unemployment",               True),
    "provinces":      (a_provinces,      "provinces ranked by unemployment, which province is highest", True),
    "place_rate":     (a_place,          "unemployment in one named district or province",       True),
    "education":      (a_education,      "unemployment by education level, school, university",  True),
    "groups":         (a_groups,         "which groups of young people are most affected",       True),
    "sectors":        (a_sectors,        "sectors / industries to invest in, job creation",      False),
    "forecast":       (a_forecast,       "prediction / forecast for a future year 2026-2030",    False),
    "compare":        (a_compare,        "compare two years",                                    True),
    "method":         (a_method,         "which forecasting method is better, backtest, accuracy", False),
}

# ================================================================== understanding
TOPIC = (r"unempl|employ|\bjob|jobless|\bwork|labou?r|youth|young|rwanda|district|province|kigali|sector|"
         r"invest|industr|forecast|predict|backtest|method|accura|reliab|urban|rural|graduat|educat|school|universit|"
         r"women|woman|\bmen\b|\bman\b|female|\bmale|girl|boy|gender|compare|"
         r"ch[oô]mage|emploi|jeunes|ubushomeri|urubyiruko|akazi")          # French and Kinyarwanda words too

KEYWORDS = [   # checked in this order; the first match wins
    ("method",         r"method|backtest|accura|reliab|mae\b"),
    ("forecast",       r"forecast|predict|future|will be|expected|next year|coming years|outlook|20(2[6-9]|3\d)"),
    ("sectors",        r"sector|invest|industr|job creat"),
    ("employment",     r"(?<!un)employment rate|participation|employment.to.population|in the labou?r force|have a job"),
    ("provinces",      r"province|region"),
    ("districts_low",  r"(district|where).*(lowest|least|best)|(lowest|least|best).*district"),
    ("districts_high", r"district|where"),
    ("education",      r"educat|school|universit|secondary|primary|tvet|degree|graduat|diploma|qualif|studie"),
    ("groups",         r"group|most affected|at risk"),
    ("by_sex",         r"women|woman|female|\bmen\b|\bman\b|\bmale|sex|gender|girl|boy"),
    ("by_area",        r"urban|rural|\barea|\bcity\b|village|countryside|town"),
    ("trend",          r"trend|over time|peak|evolv|evolution|chang|since|history|which year|what year|worst year|best year"),
    ("youth_rate",     r"unempl|jobless|rate|ch[oô]mage|ubushomeri"),
]

def by_keywords(q):
    return next((name for name, pattern in KEYWORDS if re.search(pattern, q, re.I)), "unknown")

def by_ollama(q):
    """Ask the local model to pick the question type. None if Ollama is not available."""
    try:
        import ollama
        menu = "\n".join(f"- {k}: {d}" for k, (_, d, _) in INTENTS.items())
        prompt = (f"Classify this question about youth unemployment in Rwanda.\nQuestion types:\n{menu}\n"
                  "- unknown: anything else (not about unemployment in Rwanda)\n"
                  'Examples: "Which district is worst?" -> districts_high; '
                  '"Which method is more accurate?" -> method; "Do graduates find jobs?" -> education; '
                  '"How many youths have jobs?" -> employment\n\n'
                  f"Question: {q}\n"
                  'Reply with JSON only: {"intent": "<type>"}')
        reply = ollama.Client(timeout=60).generate(model=MODEL, prompt=prompt, format="json",
                                                   options={"temperature": 0})
        intent = json.loads(reply["response"]).get("intent")
        return {"intent": intent} if intent in INTENTS or intent == "unknown" else None
    except Exception:
        return None

def find_place(q):
    """('district', name), ('province', name) or None."""
    d = next((d for d in districts() if re.search(rf"\b{re.escape(d)}\b", q, re.I)), None)
    if d:
        return ("district", d)
    p = next((name for pattern, name in PROVINCES.items() if re.search(pattern, q, re.I)), None)
    return ("province", p) if p else None

def understand(q, use_llm=True):
    """Returns (intent, years, group, place, source)."""
    years = sorted({int(y) for y in re.findall(r"(?<![\d\w])(20\d\d)(?![\d\w])", q)})   # also "2021-2025"
    place = find_place(q)
    if not re.search(TOPIC, q, re.I) and place is None:
        return "unknown", years, None, None, "topic check"
    intent, source = by_keywords(q), "keywords"
    if use_llm and intent in ("youth_rate", "unknown"):      # no clear key word: let the model decide
        data = by_ollama(q)
        if data:
            intent, source = data["intent"], f"ollama {MODEL}"
    group = ("Female" if re.search(r"women|woman|female|girl", q, re.I) else
             "Male" if re.search(r"\bmen\b|\bman\b|\bmale|boy", q, re.I) else None)
    ranking = re.search(r"highest|lowest|most|least|worst|best|top|which|where|rank", q, re.I)
    if place and (intent in ("youth_rate", "trend", "unknown", "compare", "place_rate", "by_area")
                  or (intent in ("districts_high", "districts_low", "provinces") and not ranking)):
        intent = "place_rate"                                # "... in Gicumbi", "... in the Northern Province"
    elif len(years) == 2 and intent in ("youth_rate", "trend", "unknown"):
        intent = "compare"                                   # "from 2021 to 2025"
    elif intent == "compare" and len(years) < 2:
        intent = by_keywords(q) if by_keywords(q) != "unknown" else "youth_rate"
    return intent, years, group, place, source

UNFINISHED = r"\b(in|for|of|at|on|from|to|and|between|during|since|by|than|the)\s*[?.!]*$"

# ================================================================== ask
def ask(question, use_llm=True):
    """Return {'answer', 'intent', 'years', 'group', 'understood_by', 'source'}.
    Golden rule: a number is given only when it was read from an Oracle view (named as the source);
    anything else gets a clear "I don't have data" or "please complete the question" message."""
    question = (question or "").strip()
    try:
        intent, years, group, place, source = understand(question, use_llm)
    except oracledb.DatabaseError:
        return {"intent": "error", "years": [], "group": None, "understood_by": "-",
                "answer": "The database is not reachable right now. Check that Oracle is running."}
    view = (("V_Q2_BY_DISTRICT" if place[0] == "district" else "V_Q2_BY_PROVINCE")
            if intent == "place_rate" and place else SOURCE.get(intent))
    info = {"intent": intent, "years": years, "group": group, "understood_by": source, "source": None}
    say = lambda text: {**info, "answer": text}                      # a message, not data
    data = lambda text: {**info, "source": view,                      # an answer from Oracle: name the view
                         "answer": f"{text} [Source: Oracle view {view}]"}

    if source != "topic check":                              # numbers mixed with letters: "2018ggg", "y2025"
        for token in re.findall(r"\S*\d\S*", question):
            t = token.strip(".,;:!?()[]\"'")
            if ((re.search(r"\d[^\W\d_]", t) and not re.fullmatch(r"\d+(st|nd|rd|th|s)", t, re.I))
                    or (re.search(r"[^\W\d_]\d", t) and not re.fullmatch(r"q\d", t, re.I))):
                info["intent"] = "incomplete"
                return say(f"I did not understand \"{t}\". Please write years with 4 digits only "
                           f"(for example 2018) and check the spelling.")
    if (source != "topic check" and intent not in ("sectors", "method")
            and re.search(UNFINISHED, question, re.I)):
        info["intent"] = "incomplete"                        # same label however it was read
        return say("Your question seems unfinished. Please complete it, for example "
                   "\"... in 2024\", \"... in Gicumbi\" or \"... between 2021 and 2025\".")
    if intent != "unknown" and not re.search(r"\bage|aged|old\b", question, re.I):
        for n in re.findall(r"\b(?:in|year|for|since|from|between|and|during)\s+(\d+)", question, re.I):
            if len(n) == 4 and not re.fullmatch(r"20\d\d", n):   # "in 1999": a real year, but no data
                return say(f"I only have survey data for {YEARS[0]}-{YEARS[-1]} "
                           f"(and forecasts for {FUTURE[0]}-{FUTURE[-1]}).")
            if not re.fullmatch(r"20\d\d", n):              # "in 29", "in 202222": not a year
                return say(f"I did not understand the year \"{n}\". Please write the full year: survey data "
                           f"{YEARS[0]}-{YEARS[-1]}, forecasts {FUTURE[0]}-{FUTURE[-1]} (for example \"in 2025\").")
    if intent == "unknown":
        return say("Sorry, I don't have data about that. I can only answer questions about youth unemployment "
                   "in Rwanda (rates, employment, women and men, urban and rural, districts and provinces, "
                   "education, groups, sectors, forecasts).")
    if intent == "place_rate" and place is None:
        return say("Which district or province? For example \"youth unemployment in Gicumbi in 2024\".")

    try:
        fn, _, needs_year = INTENTS[intent]
        last = latest()
        if intent == "forecast":
            if re.search(r"next year", question, re.I):
                years = [last + 1]
            if not years:                                    # no year: the whole path to the last forecast year
                return data(a_forecast_path(group))
            targets = years
            past = [y for y in targets if y in YEARS]
            if past:                                         # a survey year: give the measured value
                view = "V_Q1_TREND"
                return data(f"{past[0]} is a survey year, so here is the measured value: " + a_youth_rate(past[0]))
            if any(y not in FUTURE for y in targets):
                return say(f"I only have forecasts for {FUTURE[0]}-{FUTURE[-1]}.")
            return data(" ".join(a_forecast(y, group) for y in targets[:5]))
        if not needs_year:
            return data(fn())
        if any(y not in YEARS for y in years):
            return say(f"I only have survey data for {YEARS[0]}-{YEARS[-1]} "
                       f"(and forecasts for {FUTURE[0]}-{FUTURE[-1]}).")
        best = bool(re.search(r"lowest|least|best|fewest", question, re.I))   # "best" = lowest unemployment
        if intent in ("compare", "place_rate") and len(years) == 2:
            return data(fn(year=years[0], year2=years[1], place=place))
        if years:                                            # one or several years: one sentence each
            return data(" ".join(fn(year=y, place=place, best=best) for y in years[:4]))
        return data(fn(year=last, place=place, best=best).replace(f"In {last},", f"In {last} (the latest survey year),", 1))
    except oracledb.DatabaseError:
        return say("The database is not reachable right now. Check that Oracle is running.")
    except (IndexError, KeyError, ValueError):
        return say("I don't have data for that combination. Try another year (2017-2025) or a different question.")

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

"""
EV Charge Watch - question answering over the read-only AI views

Answers ANY question in plain language, using ONLY the three AI views:
    v_ai_sessions_monthly, v_ai_billing_summary, v_ai_charger_health
and says "I have no data on that." when they cannot answer it.

How it works (no hard-coded questions):
  1. A language model reads the question and the description of the 3 views,
     and writes ONE SELECT (or says the views cannot answer it).
  2. check_sql() allows only a read-only SELECT on the 3 views.
  3. The query runs; if it fails, the error goes back to the model to fix
     (up to 3 tries).
  4. The model writes the answer from the returned rows only.

Language model (EV_AI_PROVIDER, default "auto" = first one available):
  * anthropic : Claude, needs ANTHROPIC_API_KEY             (pip install anthropic)
  * ollama    : free local model, needs Ollama running       (https://ollama.com)
                default model qwen2.5-coder:7b (EV_OLLAMA_MODEL to change)
  * offline   : no model; a small rule-based answerer (limited questions)

Data (EV_DATA_SOURCE): csv (default, the exports from 11b_ai_views.sql) or
oracle (live, logged in as AI_READER).

Run:
    python ask_data.py "Which month in 2019 had the highest revenue at HIGH?"
    python ask_data.py            (asks questions in a loop; empty line to stop)
"""
import json
import os
import re
import sys

import pandas as pd

DATA_SOURCE = os.environ.get("EV_DATA_SOURCE", "csv")       # "csv" or "oracle"
EXPORT_DIR = os.environ.get("EV_EXPORT_DIR", "exports")
AI_USER, AI_DSN = "ai_reader", os.environ.get("EV_DB_DSN", "localhost:1521/XEPDB1")
MODEL = os.environ.get("EV_AI_MODEL", "claude-sonnet-5-5")
PROVIDER = os.environ.get("EV_AI_PROVIDER", "auto")          # auto | anthropic | ollama | offline
OLLAMA_URL = os.environ.get("EV_OLLAMA_URL", "http://localhost:11434")
OLLAMA_MODEL = os.environ.get("EV_OLLAMA_MODEL", "qwen2.5-coder:7b")
OLLAMA_KEEP_ALIVE = os.environ.get("EV_OLLAMA_KEEP_ALIVE", "60m")   # how long the model stays in memory
OLLAMA_CTX = int(os.environ.get("EV_OLLAMA_CTX", "4096"))           # room for the view descriptions
MAX_TRIES = 3

AI_VIEWS = ["v_ai_sessions_monthly", "v_ai_billing_summary", "v_ai_charger_health"]
NO_DATA = "I have no data on that."
BLOCKED = r"\b(insert|update|delete|merge|drop|alter|create|grant|revoke|truncate|begin|declare|exec|execute|call|commit|rollback|into)\b"


# ---------------------------------------------------------------------------
# Data access: the assistant can read the three AI views, plus the
# session-level view v_ai_driver_sessions when the signed-in user's role
# allows it (only the rows that role may see are ever loaded).
# All queries run in DuckDB over these frames, never on the base tables.
# ---------------------------------------------------------------------------
PERSONAL_VIEW = "v_ai_driver_sessions"


class Views:
    def __init__(self):
        import duckdb
        self.frames = {}
        self.db = duckdb.connect()
        self.dialect = "DuckDB"
        self.personal_rule = None
        if DATA_SOURCE == "oracle":
            import getpass
            import oracledb
            pwd = os.environ.get("EV_AI_PASSWORD") or getpass.getpass("AI_READER password: ")
            conn = oracledb.connect(user=AI_USER, password=pwd, dsn=AI_DSN)
            conn.call_timeout = 120_000
            with conn.cursor() as cur:
                for v in AI_VIEWS:
                    cur.execute(f"SELECT * FROM {v}")
                    cols = [d[0].lower() for d in cur.description]
                    self.frames[v] = pd.DataFrame(cur.fetchall(), columns=cols)
            conn.close()
        else:
            for v in AI_VIEWS:
                df = pd.read_csv(os.path.join(EXPORT_DIR, f"{v}.csv"))
                df.columns = [c.strip().lower() for c in df.columns]
                self.frames[v] = df
        for v, df in self.frames.items():
            for col in ("month", "last_session"):
                if col in df.columns:
                    df[col] = pd.to_datetime(df[col])
            self.db.register(v, df)

    def set_personal(self, df=None, rule=None):
        """Offer v_ai_driver_sessions with exactly these rows (None = not offered)."""
        if PERSONAL_VIEW in self.frames:
            self.db.unregister(PERSONAL_VIEW)
            del self.frames[PERSONAL_VIEW]
        self.personal_rule = None
        if df is not None:
            df = df.copy()
            df.columns = [c.lower() for c in df.columns]
            self.frames[PERSONAL_VIEW] = df
            self.db.register(PERSONAL_VIEW, df)
            self.personal_rule = rule

    def allowed(self):
        return list(self.frames)

    def run(self, sql):
        return self.db.execute(sql).fetchdf()

    def schema(self):
        notes = {
            "v_ai_sessions_monthly": "one row per site per month. month = first day of the month (date). "
                                     "sessions = number of charging sessions, total_kwh = energy delivered, "
                                     "revenue_usd = fees billed, avg_kwh_per_session, avg_idle_min = minutes "
                                     "plugged in after charging finished.",
            "v_ai_billing_summary":  "one row per site per year, PAID period only (fees started Aug 2017, so yr "
                                     "2017-2020). paid_sessions = sessions checked; each falls in exactly one of "
                                     "ok_sessions, overstay_charged (correct extra fee), overstay_not_charged "
                                     "(fee owed but not billed), overbilled, underbilled. A billing ERROR = "
                                     "overbilled + underbilled + overstay_not_charged; error_pct = errors / "
                                     "paid_sessions * 100 (for several rows recompute it from the counts). "
                                     "*_usd columns are money amounts.",
            "v_ai_charger_health":   "one row per charger port. sessions = all-time sessions, low_kwh_pct = % of "
                                     "sessions under 0.1 kWh (a sign of a faulty charger), charger_status, "
                                     "last_session (date), open_alerts = open fault alerts.",
            PERSONAL_VIEW:           "one row per charging session with the driver: user_id, username (e.g. "
                                     "driver_283441), site, station, port_number, start_time / end_time "
                                     "(timestamps), minutes plugged in / charging / idle, energy_kwh, fee_billed "
                                     "(USD), session_status (VALID or FLAGGED), billing_result (OK, "
                                     "OVERSTAY_CHARGED, OVERSTAY_NOT_CHARGED, OVERBILLED, UNDERBILLED), "
                                     "expected_fee, billing_difference (billed - expected).",
        }
        parts = []
        for v, df in self.frames.items():
            cols = ", ".join(f"{c} {str(df[c].dtype)}" for c in df.columns)
            parts.append(f"VIEW {v} ({notes[v]})\n  columns: {cols}\n  example rows:\n"
                         + df.head(2).to_csv(index=False))
        sites = sorted(self.frames["v_ai_sessions_monthly"]["site"].unique())
        parts.append("Site names are UPPER CASE, exactly: " + ", ".join(sites))
        parts.append("Data covers July 2011 to December 2020, City of Palo Alto, USD.")
        if self.personal_rule:
            parts.append("ACCESS RULE for " + PERSONAL_VIEW + ": " + self.personal_rule)
        return "\n".join(parts)


def check_sql(sql, allowed=None):
    """Allow exactly one read-only SELECT that only reads the allowed views."""
    allowed = set(allowed or AI_VIEWS)
    s = sql.strip().rstrip(";").strip()
    low = s.lower()
    if ";" in s:
        raise ValueError("more than one statement")
    if not (low.startswith("select") or low.startswith("with")):
        raise ValueError("not a SELECT")
    if re.search(BLOCKED, low):
        raise ValueError("contains a write or control keyword")
    # FROM inside EXTRACT(... FROM x), TRIM(... FROM x), SUBSTRING(x FROM n) is not a table
    scan = re.sub(r"\b(extract|trim|substring|substr|overlay)\s*\([^()]*\)", "x", low)
    ctes = set(re.findall(r"(?:with|,)\s*([a-z_][a-z0-9_]*)\s+as\s*\(", scan))
    sources = {n.split(".")[-1] for n in re.findall(r"\b(?:from|join)\s+([a-z_][a-z0-9_$.]*)", scan)}
    bad = sources - allowed - ctes
    if bad:
        raise ValueError("reads something other than the AI views: " + ", ".join(sorted(bad)))
    return s


# ---------------------------------------------------------------------------
# Language models
# ---------------------------------------------------------------------------
class Claude:
    name = "anthropic"

    def __init__(self):
        import anthropic
        self.client = anthropic.Anthropic()
        self.label = f"Claude ({MODEL})"

    def chat(self, system, messages, max_tokens=700):
        msg = self.client.messages.create(model=MODEL, max_tokens=max_tokens, system=system, messages=messages)
        return "".join(b.text for b in msg.content if b.type == "text").strip()


class Ollama:
    name = "ollama"

    def __init__(self):
        self.label = f"Ollama ({OLLAMA_MODEL}, local)"
        tags = _http_json(f"{OLLAMA_URL}/api/tags", timeout=3)          # raises if Ollama is not running
        names = [m.get("name", "") for m in tags.get("models", [])]
        if not any(n == OLLAMA_MODEL or n.startswith(OLLAMA_MODEL + ":") for n in names):
            raise RuntimeError(f"model {OLLAMA_MODEL} not downloaded; run: ollama pull {OLLAMA_MODEL}")

        # load the model into memory now, in the background, so the first question does not wait for it
        __import__("threading").Thread(target=self._warm_up, daemon=True).start()

    def _warm_up(self):
        try:
            self.chat("Reply with OK.", [{"role": "user", "content": "OK"}], max_tokens=1)
        except Exception:
            pass

    def chat(self, system, messages, max_tokens=700):
        # the same options on every call, so Ollama keeps the loaded model (and the cached view
        # descriptions) instead of reloading it
        body = {"model": OLLAMA_MODEL, "stream": False, "keep_alive": OLLAMA_KEEP_ALIVE,
                "options": {"temperature": 0, "num_ctx": OLLAMA_CTX, "num_predict": max_tokens},
                "messages": [{"role": "system", "content": system}] + messages}
        return _http_json(f"{OLLAMA_URL}/api/chat", body, timeout=300)["message"]["content"].strip()


def _http_json(url, body=None, timeout=30):
    import urllib.request
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(url, data=data, headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode())


def pick_model():
    """The language model to use, or None for the offline answerer. Returns (model, why)."""
    order = {"auto": ["anthropic", "ollama"], "anthropic": ["anthropic"], "ollama": ["ollama"],
             "offline": []}.get(PROVIDER, ["anthropic", "ollama"])
    reasons = []
    for p in order:
        try:
            if p == "anthropic":
                if not os.environ.get("ANTHROPIC_API_KEY"):
                    raise RuntimeError("ANTHROPIC_API_KEY not set")
                return Claude(), None
            return Ollama(), None
        except Exception as e:
            reasons.append(f"{p}: {e}")
    return None, "; ".join(reasons) or "offline mode chosen"


def _json_from(text):
    text = re.sub(r"^```(?:json)?|```$", "", text.strip(), flags=re.M).strip()
    m = re.search(r"\{.*\}", text, flags=re.S)
    return json.loads(m.group(0) if m else text)


PERSONAL_WORDS = r"\b(i|me|my|mine|myself|driver|drivers|driver_\d+|user_id|username)\b"


def is_personal(question, views):
    """True when the session-level view is offered and the question is about a driver
    (I / me / my, a driver's username, or drivers in general)."""
    return PERSONAL_VIEW in views.frames and re.search(PERSONAL_WORDS, question.lower()) is not None


def ask_llm(question, views, llm):
    if PERSONAL_VIEW in views.frames:
        scope = (f"Questions about I / me / my, about a driver, or about individual sessions (dates, start or "
                 f"end times, idle / charging minutes, kWh or fee of sessions, billing result of a session) "
                 f"MUST use {PERSONAL_VIEW}: COUNT(*) for how many sessions, MIN/MAX(start_time) for first / "
                 f"last, AVG(idle_minutes) for average idle time, ORDER BY ... LIMIT n for the longest or "
                 f"largest. Use the three totals views for site, month and year totals.\n"
                 f"Example: \"How many sessions do I have?\" -> "
                 f'{{"sql": "SELECT COUNT(*) AS sessions FROM {PERSONAL_VIEW}"}}\n')
        cannot = "other cities, the future, or anything not in the columns"
    else:
        scope = ""
        cannot = "other cities, the future, single drivers or single sessions, or anything not in the columns"
    system = (
        "You turn questions about EV Charge Watch into SQL. You may ONLY use these views:\n\n"
        f"{views.schema()}\n\n"
        f"SQL dialect: {views.dialect}. Rules: one SELECT statement only (WITH is allowed); only the "
        "views above; use exact column names; filter years with EXTRACT(YEAR FROM month) on "
        "v_ai_sessions_monthly, yr on v_ai_billing_summary and EXTRACT(YEAR FROM start_time) on "
        f"{PERSONAL_VIEW}; round results sensibly.\n{scope}"
        "Reply with JSON only, nothing else:\n"
        '  {"sql": "<the SELECT>"}                     when the views can answer, or\n'
        f'  {{"no_data": "<short reason>"}}               when they cannot: {cannot}. Never guess.'
    )
    personal_q = is_personal(question, views)
    messages = [{"role": "user", "content": question}]
    sql, err = None, None
    for _ in range(MAX_TRIES):
        reply = llm.chat(system, messages, max_tokens=350)
        try:
            plan = _json_from(reply)
        except Exception:
            err = "reply was not JSON"
            messages += [{"role": "assistant", "content": reply},
                         {"role": "user", "content": 'Reply with JSON only: {"sql": ...} or {"no_data": ...}'}]
            continue
        sql = plan.get("sql")
        # a question about a driver's own sessions is answered from the session-level view
        wrong_view = sql and PERSONAL_VIEW not in sql.lower()
        refused_own = not sql and re.search(r"\b(i|me|my|mine|myself)\b", question.lower())
        if personal_q and (wrong_view or refused_own):
            err = f"did not use {PERSONAL_VIEW}"
            messages += [{"role": "assistant", "content": reply},
                         {"role": "user", "content": f"This question is about a driver's sessions. Answer it "
                                                     f"from {PERSONAL_VIEW} and reply with JSON only."}]
            continue
        if plan.get("no_data") or not sql:
            return NO_DATA, None, plan.get("no_data") or "the model found no way to answer"
        try:
            rows = views.run(check_sql(sql, views.allowed()))
            break
        except Exception as e:                               # refused by check_sql or failed in the database
            err = str(e).splitlines()[0]
            messages += [{"role": "assistant", "content": reply},
                         {"role": "user", "content": f"That query failed: {err}. Fix it and reply with JSON only."}]
    else:
        return NO_DATA, sql, f"no valid query after {MAX_TRIES} tries ({err})"

    if rows.empty:
        return NO_DATA, sql, "the query returned no rows"

    many = len(rows) > 1
    source = next((v for v in views.allowed() if v in sql.lower()), "the AI views")
    answer = llm.chat(
        "You answer questions about EV charging data. The SQL below was written for the question and "
        "the rows are its result, so they answer it. Use ONLY the numbers in the rows given; do not add "
        "facts. Answer in 1-3 plain sentences with units (sessions, kWh, USD, %, minutes). "
        + ("The rows are shown to the user as a table under your answer, so summarise them (how many rows, "
           "the highest / lowest or the pattern) instead of listing each one. " if many else "")
        + "End with (source: <view name>).",
        [{"role": "user", "content": f"Question: {question}\nSQL used: {sql}\n"
                                     f"Rows (CSV):\n{rows.head(30).to_csv(index=False)}"}],
        max_tokens=200)
    # the query returned rows, so a "no data" summary from the model is wrong: show the rows instead
    if answer.strip().lower().startswith(NO_DATA.lower()[:-1]) or not answer.strip():
        answer = (f"The query returned {len(rows):,} row{'s' if many else ''} (source: {source})."
                  if many else f"Result (source: {source}):")
        return answer + "\n\n" + rows_table(rows), sql, "the model's summary was not usable, so the rows are shown as returned"
    if many:
        answer += "\n\n" + rows_table(rows)
    return answer, sql, None


def rows_table(rows, limit=50):
    """The query result as a Markdown table (dates without seconds' fractions, numbers rounded)."""
    def cell(v):
        if v is None or (isinstance(v, float) and pd.isna(v)) or v is pd.NaT:
            return ""
        if isinstance(v, pd.Timestamp):
            return v.strftime("%Y-%m-%d %H:%M") if (v.hour or v.minute) else v.strftime("%Y-%m-%d")
        if isinstance(v, float):
            return f"{v:,.2f}"
        if isinstance(v, int) and not isinstance(v, bool) and abs(v) >= 10000:
            return f"{v:,}"
        return str(v).replace("|", "/")
    head = rows.head(limit)
    lines = ["| " + " | ".join(str(c) for c in head.columns) + " |",
             "| " + " | ".join("---" for _ in head.columns) + " |"]
    for r in head.itertuples(index=False):
        lines.append("| " + " | ".join(cell(v) for v in r) + " |")
    if len(rows) > limit:
        lines.append(f"\n(first {limit} of {len(rows):,} rows)")
    return "\n".join(lines)


def ask_ai(question, views):
    """Kept for compatibility: Claude only."""
    return ask_llm(question, views, Claude())


# ---------------------------------------------------------------------------
# Offline mode (no API key): rule-based answers over the same three views.
# It first decides WHAT kind of answer is asked for (a date, a ranking, a
# total, a rate) and refuses when it cannot tell, rather than answer a
# different question.
# ---------------------------------------------------------------------------
def has(words, text):
    return re.search(r"\b(" + "|".join(words) + r")\b", text) is not None


METRICS = [  # (words, column, label, unit, how to combine)
    (["revenue", "money", "income", "earn", "earned", "paid", "usd", "dollars"], "revenue_usd", "revenue", "USD", "sum"),
    (["idle", "overstay", "overstayed", "parked"], "avg_idle_min", "average idle time", "min per session", "mean"),
    (["kwh", "energy", "electricity", "power", "mwh", "delivered"], "total_kwh", "energy delivered", "kWh", "sum"),
    (["session", "sessions", "charge", "charges", "charging", "visits", "used", "use", "usage", "demand", "busy",
      "busiest", "quiet", "quietest"], "sessions", "sessions", "sessions", "sum"),
]


def pick_metric(q):
    for words, col, label, unit, how in METRICS:
        if has(words, q):
            return col, label, unit, how
    return None


def fmt(v, unit):
    if unit == "USD":
        return f"{v:,.2f} USD"
    if unit.startswith("min"):
        return f"{v:,.1f} {unit}"
    return f"{v:,.0f} {unit}"


def combine(d, col, how, by):
    if how == "mean":                                   # session-weighted average
        g = d.assign(_w=d[col] * d.sessions).groupby(by)
        return g._w.sum() / g.sessions.sum()
    return d.groupby(by)[col].sum()


def ask_offline(question, views):
    q = question.lower().replace("?", " ")
    m, b, h = (views.frames[v] for v in AI_VIEWS)
    m = m.assign(month=pd.to_datetime(m["month"]))
    m = m.assign(yr=m.month.dt.year)
    sites = sorted(m["site"].unique(), key=len, reverse=True)
    site = next((s for s in sites if s.lower() in q), None)
    year_match = re.search(r"\b(20[0-3]\d)\b", q)
    year = int(year_match.group(1)) if year_match else None
    where = (site or "all sites") + (f" in {year}" if year else "")
    src_m, src_b, src_h = "(source: v_ai_sessions_monthly)", "(source: v_ai_billing_summary)", "(source: v_ai_charger_health)"

    # 0) Out of scope -------------------------------------------------------
    if has(["will", "next", "future", "forecast", "predict", "tomorrow", "2021", "2022", "2023", "2024",
            "2025", "2026"], q):
        return NO_DATA, None, "the AI views hold past data only (Jul 2011 - Dec 2020)"
    if year and not 2011 <= year <= 2020:
        return NO_DATA, None, "the data covers Jul 2011 - Dec 2020"
    if site is None and has(["kigali", "rwanda", "london", "paris", "new york", "mayor", "weather", "price of",
                             "tesla", "car model", "who is", "who was"], q):
        return NO_DATA, None, "the AI views only hold Palo Alto charging data"

    ms = m[m.site == site] if site else m
    ms = ms[ms.yr == year] if year else ms

    # 1) WHEN questions -> a date --------------------------------------------
    if has(["when", "date", "first", "earliest", "start", "started", "begin", "began", "last", "latest",
            "recent", "end", "ended", "since"], q) and not has(["which site", "what site", "how many", "how much"], q):
        used = ms[ms.sessions > 0]
        if has(["fee", "fees", "pay", "paid", "billing", "billed", "price", "charged", "cost"], q):
            paid = ms[ms.revenue_usd > 0]
            if paid.empty:
                return NO_DATA, None, "no paid sessions match"
            r = paid.sort_values("month").iloc[0]
            free_before = r.month > ms[ms.sessions > 0].month.min()
            return (f"Fees for {where} started in {r.month:%B %Y}"
                    + (": before that, charging was free. " if free_before else ", the first month in the data. ")
                    + src_m, None, "the views hold monthly totals, so the answer is a month, not a day")
        if used.empty:
            return NO_DATA, None, "no sessions match"
        latest = has(["last", "latest", "recent", "end", "ended"], q)
        r = used.sort_values("month").iloc[-1 if latest else 0]
        same = used[used.month == r.month]
        who = (f"{int(same.sessions.sum()):,} sessions" if site else
               f"{int(same.sessions.sum()):,} sessions across {len(same)} site{'s' if len(same) > 1 else ''}: "
               + ", ".join(same.site))
        return (f"The {'last' if latest else 'first'} sessions for {where} were in {r.month:%B %Y} ({who}). {src_m}",
                None, "the views hold monthly totals, so the answer is a month, not a day")

    # 2) Billing --------------------------------------------------------------
    if has(["error", "errors", "overbilled", "overbill", "overcharged", "underbilled", "underbill", "billing",
            "mismatch", "refund", "wrong", "wrongly", "billed", "overstay fee", "missed"], q):
        d = b[b.site == site] if site else b
        d = d[d.yr == year] if year else d
        if d.empty:
            return NO_DATA, None, "no paid sessions match (fees started in Aug 2017)"
        if not site and has(["which site", "what site", "highest", "most", "worst", "lowest", "least", "best"], q):
            g = d.groupby("site")[["paid_sessions", "overbilled", "underbilled", "overstay_not_charged"]].sum()
            g["pct"] = 100 * (g.overbilled + g.underbilled + g.overstay_not_charged) / g.paid_sessions
            g = g.sort_values("pct", ascending=has(["lowest", "least", "best"], q))
            r = g.iloc[0]
            return (f"{g.index[0]} had the {'lowest' if has(['lowest', 'least', 'best'], q) else 'highest'} billing "
                    f"error rate{' in ' + str(year) if year else ''}: {r.pct:.1f}% of {int(r.paid_sessions):,} paid "
                    f"sessions. {src_b}", None, None)
        paid = int(d.paid_sessions.sum())
        err = int((d.overbilled + d.underbilled + d.overstay_not_charged).sum())
        return (f"{where[0].upper() + where[1:]}: {err:,} of {paid:,} paid sessions had a billing error ({100 * err / paid:.1f}%): "
                f"{int(d.overbilled.sum()):,} overbilled, {int(d.underbilled.sum()):,} underbilled and "
                f"{int(d.overstay_not_charged.sum()):,} overstays not charged (about "
                f"{d.missed_overstay_usd.sum():,.0f} USD never billed). {src_b}", None, None)

    # 3) Chargers -------------------------------------------------------------
    if has(["charger", "chargers", "port", "ports", "station", "stations", "faulty", "broken", "alert", "alerts",
            "inspection", "fault", "faults"], q) and not has(["how many sessions", "kwh", "energy", "revenue"], q):
        d = h[h.site == site] if site else h
        if d.empty:
            return NO_DATA, None, "no chargers match"
        if has(["how many"], q) and not has(["faulty", "broken", "alert", "alerts"], q):
            return (f"{site or 'All sites'} has {len(d):,} charger ports. {src_h}", None, None)
        top = d[d.sessions >= 100].sort_values("low_kwh_pct", ascending=False).head(3)
        if top.empty:
            return NO_DATA, None, "no port has 100+ sessions to judge"
        items = "; ".join(f"#{r.charger_id} {r.station} port {r.port_number}: {r.low_kwh_pct:.1f}% of "
                          f"{r.sessions:,} sessions under 0.1 kWh" for r in top.itertuples())
        return (f"Ports most likely faulty{' at ' + site if site else ''}: {items}. Open charger alerts: "
                f"{int(d.open_alerts.sum())}. {src_h}", None, None)

    # 4) Usage: rankings and totals ------------------------------------------
    metric = pick_metric(q)
    if metric:
        col, label, unit, how = metric
        if ms.empty:
            return NO_DATA, None, "no sessions match"
        low = has(["least", "lowest", "fewest", "quietest", "minimum", "smallest"], q)
        rank = low or has(["most", "highest", "busiest", "maximum", "biggest", "top", "peak", "which site",
                           "what site", "which month", "what month", "which year", "what year"], q)
        if rank and has(["month"], q):
            g = combine(ms, col, how, "month").sort_values(ascending=low)
            return (f"The {'quietest' if low else 'busiest'} month for {where} by {label} was {g.index[0]:%B %Y}: "
                    f"{fmt(g.iloc[0], unit)}. {src_m}", None, None)
        if rank and has(["year"], q):
            g = combine(ms, col, how, "yr").sort_values(ascending=low)
            return (f"The {'quietest' if low else 'busiest'} year for {where} by {label} was {int(g.index[0])}: "
                    f"{fmt(g.iloc[0], unit)}. {src_m}", None, None)
        if rank and not site:
            g = combine(ms, col, how, "site").sort_values(ascending=low)
            what = (("the fewest " if low else "the most ") + label) if col == "sessions" else \
                   (("the lowest " if low else "the highest ") + label)
            return (f"{g.index[0]} had {what}{' in ' + str(year) if year else ''}: "
                    f"{fmt(g.iloc[0], unit)}. {src_m}", None, None)
        if has(["per year", "each year", "by year", "every year", "yearly", "per-year"], q):
            g = combine(ms, col, how, "yr")
            return (f"{label[0].upper() + label[1:]} for {where} by year: "
                    + ", ".join(f"{int(y)}: {fmt(v, unit)}" for y, v in g.items()) + f". {src_m}", None, None)
        if has(["average", "avg", "mean", "per session", "typical"], q) and col == "total_kwh":
            v = ms.total_kwh.sum() / ms.sessions.sum()
            return (f"Average energy per session for {where}: {v:.2f} kWh. {src_m}", None, None)
        if how == "mean":
            v = (ms[col] * ms.sessions).sum() / ms.sessions.sum()
        else:
            v = ms[col].sum()
        return (f"{label[0].upper() + label[1:]} for {where}: {fmt(v, unit)}. {src_m}", None, None)

    return NO_DATA, None, ("offline mode understands questions about dates (first / last / when fees started), "
                           "sessions, energy, revenue, idle time, billing errors and chargers")


# ---------------------------------------------------------------------------
_LOCK = __import__("threading").Lock()


def ask(question, views, llm=None, personal=None, personal_rule=None):
    """Answer with the language model if there is one, else offline. Returns (text, sql, note, mode).
    personal: DataFrame of v_ai_driver_sessions rows this user may see (None = not offered)."""
    with _LOCK:                                      # the rows of one user never leak into another's question
        views.set_personal(personal, personal_rule)
        try:
            if llm is not None:
                try:
                    text, sql, note = ask_llm(question, views, llm)
                    return text, sql, note, llm.label
                except Exception as e:
                    text, sql, note = ask_offline(question, views)
                    return text, sql, f"language model failed ({str(e).splitlines()[0]}); offline answer", "offline rules"
            text, sql, note = ask_offline(question, views)
            return text, sql, note, "offline rules"
        finally:
            views.set_personal(None)


def answer(question, views, llm):
    text, sql, note, mode = ask(question, views, llm)
    print(f"\nQ: {question}\nA: {text}")
    if sql:
        print(f"   SQL run on the AI views: {sql}")
    if note:
        print(f"   ({note})")
    print(f"   [model: {mode} | data: {DATA_SOURCE}, read-only AI views]")


def main():
    views = Views()
    llm, why = pick_model()
    print(f"Language model: {llm.label if llm else 'none, using offline rules (' + why + ')'}")
    if len(sys.argv) > 1:
        answer(" ".join(sys.argv[1:]), views, llm)
        return
    print("Ask about EV Charge Watch (empty line to stop).")
    while True:
        q = input("\n> ").strip()
        if not q:
            break
        answer(q, views, llm)


if __name__ == "__main__":
    main()
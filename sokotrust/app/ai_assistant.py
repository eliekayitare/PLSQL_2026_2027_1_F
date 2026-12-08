"""
SokoTrust AI assistant.

Answers ordinary-language questions ONLY from the approved AI_* views, read
through the dedicated read-only Oracle account SOKO_AI.

Three layers of protection (defence in depth):
  1. validate_sql()   - only one SELECT/WITH statement, no DML/DDL/PLSQL
                        keywords, and every table it reads must be an AI_* view;
  2. SOKO_AI account  - has SELECT on AI_* views and nothing else, so even a
                        statement that slipped past layer 1 is refused by Oracle;
  3. prompt rules     - the model must answer from query results only and say
                        clearly when the database has no such information.

If ANTHROPIC_API_KEY is not set, a deterministic keyword router answers the
supported question types with fixed queries (same views, same guard).
"""
import json
import os
import re

APPROVED_VIEWS = {
    "AI_SELLER_COMPLIANCE": "One row per seller: name, district, status, Trust Score, licence status, counts of active violations, complaints and suspicious-review days.",
    "AI_TRUST_SCORE_BREAKDOWN": "Latest Trust Score per seller with the penalty for each factor (late deliveries, complaint handling, suspicious reviews, violations).",
    "AI_VIOLATIONS": "Every violation: seller, type, severity, date, status (OPEN/CONFIRMED/DISMISSED), description.",
    "AI_VIOLATIONS_BY_TYPE": "Violation counts per violation type.",
    "AI_TOP_VIOLATORS": "Sellers ranked by active violations with a count per rule broken.",
    "AI_COMPLAINT_TIMELINESS": "Average/median hours to acknowledge and days to respond, number and % of missed legal deadlines, split by complaint source.",
    "AI_SUSPICIOUS_REVIEWS": "Sellers flagged for more than the allowed number of five-star reviews in one day.",
    "AI_LATE_BY_DISTRICT": "Delivered and late orders and late % per Rwandan district.",
    "AI_LATE_VS_COMPLAINTS": "Complaint rate and average review score for late vs on-time orders.",
    "AI_MONTHLY_COMPLAINTS": "Complaints and orders per month (historical series; complete_month flag).",
    "AI_COMPLAINT_FORECAST": "Stored forecasts and back-tests: method (MOVING_AVERAGE / LINEAR_REGRESSION), target_month, predicted_value, actual_value, MAE, is_best.",
    "AI_KPIS": "One row of headline numbers: sellers, verified/unverified/suspended sellers, orders, late deliveries, complaints, open alerts...",
    "AI_TRUST_SCORE_DISTRIBUTION": "Number of sellers per Trust Score band.",
    "AI_BUSINESS_RULES": "Current business-rule thresholds and Trust Score weights.",
}

FORBIDDEN = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|GRANT|REVOKE|TRUNCATE|EXECUTE|EXEC|BEGIN|DECLARE|CALL|"
    r"COMMIT|ROLLBACK|SAVEPOINT|LOCK|RENAME|COMMENT|FLASHBACK|PURGE|DBMS_\w+|UTL_\w+|SYS\.\w+)\b",
    re.I,
)
MAX_ROWS = 200


class UnsafeQuery(ValueError):
    pass


def _strip_literals_and_comments(sql):
    sql = re.sub(r"--[^\n]*", " ", sql)
    sql = re.sub(r"/\*.*?\*/", " ", sql, flags=re.S)
    return re.sub(r"'(?:[^']|'')*'", "''", sql)


def validate_sql(sql):
    """Return a safe, row-limited SELECT or raise UnsafeQuery with the reason."""
    if not sql or not sql.strip():
        raise UnsafeQuery("Empty query")
    s = sql.strip().rstrip(";").strip()
    bare = _strip_literals_and_comments(s)
    if ";" in bare:
        raise UnsafeQuery("Only one statement is allowed")
    if not re.match(r"^\s*(SELECT|WITH)\b", bare, re.I):
        raise UnsafeQuery("Only SELECT queries are allowed")
    m = FORBIDDEN.search(bare)
    if m:
        raise UnsafeQuery(f"Keyword not allowed: {m.group(0).upper()}")
    if re.search(r"\bFOR\s+UPDATE\b", bare, re.I) or "@" in bare:
        raise UnsafeQuery("Locking or database links are not allowed")
    # names of CTEs defined in a WITH clause are allowed as sources
    ctes = {c.upper() for c in re.findall(r"(?:\bWITH|,)\s*(\w+)\s+AS\s*\(", bare, re.I)}
    sources = re.findall(r"\b(?:FROM|JOIN)\s+([\w$#\.\"]+)", bare, re.I)
    # also catch comma-separated lists: FROM a x, b y
    for frm in re.findall(r"\bFROM\s+(.*?)(?:\bWHERE\b|\bGROUP\b|\bORDER\b|\bFETCH\b|\bJOIN\b|\)|$)", bare, re.I | re.S):
        for part in frm.split(",")[1:]:
            tok = part.strip().split()
            if tok:
                sources.append(tok[0])
    if not sources:
        raise UnsafeQuery("The query must read from an approved AI_* view")
    for src in sources:
        name = src.replace('"', "").split(".")[-1].upper()
        if name.startswith("("):
            continue
        if name not in APPROVED_VIEWS and name not in ctes and name != "DUAL":
            raise UnsafeQuery(f"{name} is not an approved view")
    return f"SELECT * FROM ({s}) FETCH FIRST {MAX_ROWS} ROWS ONLY"


def run_safe(sql, run_query):
    """Validate then execute with the read-only connection. Returns (DataFrame, safe_sql)."""
    safe = validate_sql(sql)
    return run_query(safe), safe


# --------------------------------------------------------------- offline router
def _offline_plan(question):
    q = question.lower()
    m = re.search(r"seller\s*#?\s*(\d+)", q)
    if m and ("score" in q or "trust" in q or "why" in q):
        sid = int(m.group(1))
        return ("Trust Score breakdown for seller %d" % sid,
                f"SELECT * FROM ai_trust_score_breakdown WHERE seller_id = {sid}")
    if any(w in q for w in ("predict", "forecast", "next month", "expected")):
        return ("Latest complaint forecast",
                "SELECT method, target_month, predicted_value, mae, is_best, model_params FROM ai_complaint_forecast "
                "WHERE run_id = (SELECT MAX(run_id) FROM ai_complaint_forecast) AND prediction_kind = 'FORECAST'")
    if "violat" in q and any(w in q for w in ("most", "top", "worst", "often", "which seller")):
        return ("Sellers with the most active violations",
                "SELECT business_name, total_violations, response_deadline_missed, fake_reviews, refund_not_honoured, "
                "unlicensed_selling, seller_status FROM ai_top_violators ORDER BY total_violations DESC FETCH FIRST 10 ROWS ONLY")
    if "violat" in q:
        return ("Violations by type", "SELECT * FROM ai_violations_by_type ORDER BY violations DESC")
    if "suspicious" in q or "fake review" in q:
        return ("Sellers with suspicious review patterns",
                "SELECT business_name, flagged_days, max_five_star_in_one_day, seller_status FROM ai_suspicious_reviews "
                "ORDER BY flagged_days DESC FETCH FIRST 10 ROWS ONLY")
    if "late" in q and ("district" in q or "region" in q or "where" in q):
        return ("Late deliveries by district",
                "SELECT district_name, province, delivered_orders, late_orders, late_pct FROM ai_late_by_district ORDER BY late_pct DESC")
    if "late" in q:
        return ("Late vs on-time orders", "SELECT * FROM ai_late_vs_complaints")
    if "acknowledg" in q or "deadline" in q or "respond" in q or "quickly" in q:
        return ("Complaint handling timeliness", "SELECT * FROM ai_complaint_timeliness")
    if "complaint" in q and ("month" in q or "trend" in q or "history" in q):
        return ("Complaints per month", "SELECT month_start, complaints, complete_month FROM ai_monthly_complaints ORDER BY month_start")
    if "suspend" in q or "how many seller" in q or "summary" in q or "overview" in q or "compliance performance" in q:
        return ("Headline compliance figures", "SELECT * FROM ai_kpis")
    if "rule" in q or "threshold" in q:
        return ("Current business-rule settings", "SELECT * FROM ai_business_rules")
    return None


def answer_offline(question, run_query):
    plan = _offline_plan(question)
    if plan is None:
        return {"answer": "The SokoTrust database does not contain information to answer that question. "
                          "I can answer questions about sellers, licences, Trust Scores, complaints, violations, "
                          "suspicious reviews, late deliveries and complaint forecasts.",
                "sources": [], "tables": []}
    title, sql = plan
    df, safe = run_safe(sql, run_query)
    if df.empty:
        text = f"{title}: the query ran but the database returned no rows, so there is no data to report."
    else:
        text = f"{title} (from the database, {len(df)} row(s)). See the table below."
    return {"answer": text, "sources": [safe], "tables": [(title, df)]}


# ------------------------------------------------------------------ LLM mode
SYSTEM_PROMPT = """You are the SokoTrust compliance assistant for Rwanda's e-commerce consumer protection
system. Answer ONLY with facts returned by the run_sql tool. Rules:
- Use run_sql to query the approved Oracle views listed below (Oracle SQL dialect, read-only).
- Never invent numbers, sellers or dates. If the views cannot answer the question, say plainly:
  "The SokoTrust database does not contain this information." and explain what it does contain.
- Name the view(s) you used at the end, e.g. "Source: AI_TOP_VIOLATORS".
- Be concise; amounts are in Rwandan francs (RWF). Licence records and complaint-handling times of
  imported Olist data are SIMULATED test data - mention this when relevant.
- Forecasts come from AI_COMPLAINT_FORECAST: report both methods, their MAE and which is best.
Approved views (and only these):
{views}
Column names: {columns}"""

TOOLS = [{
    "name": "run_sql",
    "description": "Run ONE read-only Oracle SELECT against the approved AI_* views. Returns up to 200 rows as JSON.",
    "input_schema": {"type": "object", "properties": {"sql": {"type": "string"}}, "required": ["sql"]},
}]


def answer_with_llm(question, run_query, columns_by_view, history=None):
    import anthropic  # pip install anthropic

    client = anthropic.Anthropic()
    model = os.getenv("ANTHROPIC_MODEL", "claude-sonnet-5-5")
    views = "\n".join(f"- {k}: {v}" for k, v in APPROVED_VIEWS.items())
    system = SYSTEM_PROMPT.format(views=views, columns=json.dumps(columns_by_view))
    messages = list(history or []) + [{"role": "user", "content": question}]
    sources, tables = [], []
    for _ in range(6):
        resp = client.messages.create(model=model, max_tokens=1200, system=system, tools=TOOLS, messages=messages)
        if resp.stop_reason != "tool_use":
            text = "".join(b.text for b in resp.content if b.type == "text")
            return {"answer": text, "sources": sources, "tables": tables}
        messages.append({"role": "assistant", "content": resp.content})
        results = []
        for block in resp.content:
            if block.type != "tool_use":
                continue
            try:
                df, safe = run_safe(block.input.get("sql", ""), run_query)
                sources.append(safe)
                tables.append((f"Query {len(tables) + 1}", df))
                payload = df.head(MAX_ROWS).to_json(orient="records", date_format="iso", default_handler=str)
            except UnsafeQuery as e:
                payload = json.dumps({"error": f"Query refused by the guard: {e}"})
            except Exception as e:  # Oracle errors, e.g. ORA-00942 / ORA-01031
                payload = json.dumps({"error": f"Database error: {str(e).splitlines()[0]}"})
            results.append({"type": "tool_result", "tool_use_id": block.id, "content": payload})
        messages.append({"role": "user", "content": results})
    return {"answer": "I could not complete the analysis within the allowed number of queries.",
            "sources": sources, "tables": tables}

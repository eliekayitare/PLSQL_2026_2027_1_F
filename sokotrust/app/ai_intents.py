"""
SokoTrust AI Assistant - fast mode: the model picks the question type, never the SQL.

How a question is answered
  1. classify(): a few exact phrases are recognised in Python straight away.
     Otherwise the local model (Ollama) chooses ONE intent from a fixed list and
     returns it as JSON (Ollama's "format" option forces valid JSON). That is a
     reply of about 20 words, so it is fast even without a graphics card.
  2. Each intent has a fixed, tested SELECT on the approved AI_* views, run as
     the read-only SOKO_AI account through the same guard as keyword mode.
  3. Python writes the answer sentence from the rows, so every number in it
     comes from the database and no second model call is needed.
  Two intents leave this path:
     "not_in_data" - not about SokoTrust data: the fixed "database does not contain
                    this information" message, with no model-written text;
     "other_data" - about SokoTrust but not in the list: the model writes the SQL
                    (ai_ollama.ask), which is slower and less reliable.
"""
from __future__ import annotations

import json
import re
import urllib.request

import ai_assistant as ai
import ai_ollama as local


def _n(v):
    """A whole number with thousands separators, or a decimal with up to 2 places."""
    if v is None:
        return "not available"
    f = float(v)
    return f"{int(f):,}" if f == int(f) else f"{f:,.2f}"


def _top(df, name_col, value_col, unit="", k=3):
    return ", ".join(f"{r[name_col]} ({_n(r[value_col])}{unit})" for _, r in df.head(k).iterrows())


def _words(code):
    return str(code).replace("_", " ").lower()


# ------------------------------------------------------------------ the intents
# name: (what it covers - shown to the model, title, sql(seller_id), answer(df, seller_id))
def _kpis(df, _):
    r = df.iloc[0]
    return (f"SokoTrust has {_n(r.total_sellers)} sellers: {_n(r.verified_sellers)} with a verified licence, "
            f"{_n(r.suspended_sellers)} suspended and {_n(r.blocked_sellers)} blocked. There are "
            f"{_n(r.total_complaints)} complaints, of which {_n(r.unanswered_complaints)} are unanswered, "
            f"{_n(r.active_violations)} active violations and {_n(r.open_alerts)} open alerts. "
            f"The average Trust Score is {_n(r.avg_trust_score)}.")


def _group_counts(df):
    """{group: count} over ALL matching rows, from the intent's GROUPS query (the table may be cut)."""
    return df.attrs.get("groups", {})


def _shown(df):
    total = int(df.total_count.iloc[0])
    return "The full list is below." if len(df) >= total else f"The first {_n(len(df))} are listed below."


def _closed(df, _):
    counts = _group_counts(df)
    parts = [f"{_n(counts[s])} {s.lower()}" for s in ("SUSPENDED", "BLOCKED") if s in counts]
    return (f"{_n(df.total_count.iloc[0])} sellers can no longer sell: {' and '.join(parts)}. "
            f"For example: {', '.join(df.business_name.head(3))}. {_shown(df)}")


def _unlicensed(df, _):
    counts = _group_counts(df)
    return (f"{_n(df.total_count.iloc[0])} sellers do not have a verified RDB licence: "
            + ", ".join(f"{_n(v)} {_words(k)}" for k, v in counts.items()) + f". {_shown(df)}")


def _trust(df, sid):
    r = df.iloc[0]
    lost = {"late deliveries": r.late_penalty, "complaint handling": r.complaint_penalty,
            "suspicious reviews": r.review_penalty, "violations": r.violation_penalty}
    lost = [f"{_n(v)} for {k}" for k, v in lost.items() if v and float(v) > 0]
    return (f"Seller {sid} has a Trust Score of {_n(r.score_value)} out of 100. "
            + (f"It lost {', '.join(lost)}. " if lost else "It has lost no points. ")
            + f"It delivered {_n(r.delivered_orders)} orders, {_n(r.late_orders)} of them late, "
            f"and received {_n(r.complaints_total)} complaints.")


def _top_violators(df, _):
    return f"The sellers with the most active violations are {_top(df, 'business_name', 'total_violations')}."


def _by_type(df, _):
    return ("Violations by rule broken: "
            + ", ".join(f"{_words(r.violation_type)} {_n(r.violations)} ({_n(r.active_violations)} active)"
                        for _, r in df.iterrows()) + ".")


def _suspicious(df, _):
    return (f"{_n(df.total_count.iloc[0])} sellers were flagged for too many five-star reviews in one day. "
            f"The most flagged are {_top(df, 'business_name', 'flagged_days', ' days')}.")


def _late_district(df, _):
    return f"The districts with the highest share of late deliveries are {_top(df, 'district_name', 'late_pct', '%')}."


def _late_vs(df, _):
    g = {r.delivery_group: r for _, r in df.iterrows()}
    if "LATE" not in g or "ON TIME" not in g:
        return "Here is how late and on-time orders compare."
    late, ok = g["LATE"], g["ON TIME"]
    return (f"{_n(late.complaint_rate_pct)}% of late orders led to a complaint, against {_n(ok.complaint_rate_pct)}% "
            f"of on-time orders. Late orders average {_n(late.avg_review_score)} stars, on-time orders "
            f"{_n(ok.avg_review_score)}.")


def _timeliness(df, _):
    return " ".join(f"{_words(r.complaint_source).capitalize()} complaints: {_n(r.complaints)}, acknowledged after "
                    f"{_n(r.avg_hours_to_ack)} hours on average; {_n(r.pct_missed_ack)}% missed the acknowledgement "
                    f"deadline and {_n(r.pct_missed_response)}% the response deadline."
                    + (" (Handling times of imported complaints are simulated.)" if r.handling_simulated == "Y" else "")
                    for _, r in df.iterrows())


def _monthly(df, _):
    full = df[df.complete_month == "Y"] if "complete_month" in df else df
    if full.empty:
        return "Here are the complaints per month."
    peak = full.loc[full.complaints.idxmax()]
    return (f"The database has complaints for {_n(len(df))} months. The busiest complete month was "
            f"{peak.month_start:%B %Y} with {_n(peak.complaints)} complaints.")


def _forecast(df, _):
    best = df[df.is_best == "Y"]
    r = best.iloc[0] if not best.empty else df.iloc[0]
    others = df[df.method != r.method]
    return (f"For {r.target_month:%B %Y} the best method, {_words(r.method)}, expects {_n(r.predicted_value)} "
            f"complaints (average error {_n(r.mae)})."
            + "".join(f" {_words(o.method).capitalize()} expects {_n(o.predicted_value)} (average error {_n(o.mae)})."
                      for _, o in others.iterrows()))


def _distribution(df, _):
    return "Sellers per Trust Score band: " + ", ".join(f"{r.band}: {_n(r.sellers)}" for _, r in df.iterrows()) + "."


def _rules(df, _):
    return "These are the current business-rule settings: " + "; ".join(
        f"{r.description} = {_n(r.config_value)}" for _, r in df.head(6).iterrows()) + (
        "; and more in the table below." if len(df) > 6 else ".")


INTENTS = {
    "kpis": ("headline numbers: how many sellers, verified, suspended or blocked sellers, orders, complaints, "
             "unanswered complaints, open alerts, average Trust Score; a summary or overview",
             "Headline figures", lambda sid: "SELECT * FROM ai_kpis", _kpis),
    "closed_sellers": ("which sellers or stores are closed, suspended, blocked, banned or shut down (a list)",
                       "Suspended and blocked sellers",
                       lambda sid: "SELECT business_name, district_name, seller_status, status_reason, current_trust_score, "
                                   "COUNT(*) OVER () total_count "
                                   "FROM ai_seller_compliance WHERE seller_status IN ('SUSPENDED', 'BLOCKED') "
                                   "ORDER BY seller_status DESC, business_name", _closed),
    "unlicensed_sellers": ("which sellers have no verified RDB licence, or an expired, rejected or suspended licence",
                           "Sellers without a verified licence",
                           lambda sid: "SELECT business_name, district_name, licence_status, seller_status, "
                                       "COUNT(*) OVER () total_count "
                                       "FROM ai_seller_compliance WHERE licence_status <> 'VERIFIED' "
                                       "ORDER BY licence_status, business_name", _unlicensed),
    "seller_trust": ("why one seller, given by number, has its Trust Score; set seller_id",
                     "Trust Score breakdown",
                     lambda sid: f"SELECT * FROM ai_trust_score_breakdown WHERE seller_id = {int(sid)}", _trust),
    "top_violators": ("which sellers break the rules or have the most violations, and which rules they break",
                      "Sellers with the most active violations",
                      lambda sid: "SELECT business_name, total_violations, response_deadline_missed, fake_reviews, "
                                  "refund_not_honoured, unlicensed_selling, seller_status FROM ai_top_violators "
                                  "ORDER BY total_violations DESC FETCH FIRST 10 ROWS ONLY", _top_violators),
    "violations_by_type": ("how many violations there are of each type or rule",
                           "Violations by type",
                           lambda sid: "SELECT * FROM ai_violations_by_type ORDER BY violations DESC", _by_type),
    "suspicious_reviews": ("sellers with suspicious or fake five-star reviews",
                           "Sellers with suspicious review patterns",
                           lambda sid: "SELECT business_name, flagged_days, max_five_star_in_one_day, seller_status, "
                                       "COUNT(*) OVER () total_count FROM ai_suspicious_reviews ORDER BY flagged_days DESC FETCH FIRST 10 ROWS ONLY",
                           _suspicious),
    "late_by_district": ("which districts or regions have the most late deliveries",
                         "Late deliveries by district",
                         lambda sid: "SELECT district_name, province, delivered_orders, late_orders, late_pct "
                                     "FROM ai_late_by_district ORDER BY late_pct DESC", _late_district),
    "late_vs_complaints": ("whether late deliveries lead to more complaints or worse reviews",
                           "Late vs on-time orders", lambda sid: "SELECT * FROM ai_late_vs_complaints", _late_vs),
    "complaint_timeliness": ("how quickly sellers acknowledge and answer complaints; missed complaint deadlines",
                             "Complaint handling timeliness",
                             lambda sid: "SELECT * FROM ai_complaint_timeliness", _timeliness),
    "complaints_by_month": ("complaints per month, the complaint trend or history",
                            "Complaints per month",
                            lambda sid: "SELECT month_start, complaints, complete_month FROM ai_monthly_complaints "
                                        "ORDER BY month_start", _monthly),
    "forecast": ("how many complaints are expected or predicted next month; the complaint forecast",
                 "Latest complaint forecast",
                 lambda sid: "SELECT method, target_month, predicted_value, mae, is_best FROM ai_complaint_forecast "
                             "WHERE run_id = (SELECT MAX(run_id) FROM ai_complaint_forecast) "
                             "AND prediction_kind = 'FORECAST'", _forecast),
    "trust_distribution": ("how many sellers are in each Trust Score band or range",
                           "Sellers per Trust Score band",
                           lambda sid: "SELECT band, sellers FROM ai_trust_score_distribution ORDER BY band_order DESC",
                           _distribution),
    "business_rules": ("the business-rule settings themselves: deadlines, thresholds, Trust Score weights",
                       "Current business-rule settings",
                       lambda sid: "SELECT config_key, config_value, description FROM ai_business_rules", _rules),
}
OTHER_DATA, NOT_IN_DATA = "other_data", "not_in_data"

# Counts per group over every matching row, for intents whose list can be longer than the row limit
GROUPS = {
    "closed_sellers": "SELECT seller_status grp, COUNT(*) n FROM ai_seller_compliance "
                      "WHERE seller_status IN ('SUSPENDED', 'BLOCKED') GROUP BY seller_status",
    "unlicensed_sellers": "SELECT licence_status grp, COUNT(*) n FROM ai_seller_compliance "
                          "WHERE licence_status <> 'VERIFIED' GROUP BY licence_status ORDER BY n DESC",
}

# Exact phrases answered without asking the model (checked in this order)
CUES = [
    ("seller_trust", r"\bseller\s*#?\s*\d+\b.*\b(trust|score|why)\b|\b(trust|score|why)\b.*\bseller\s*#?\s*\d+\b"),
    ("forecast", r"\b(forecast|predict\w*|expected next month)\b"),
    ("closed_sellers", r"\b(closed|shut|banned|suspended|blocked)\b.*\b(store|shop|seller|business|vendor)s?\b"
                       r"|\b(store|shop|seller|business|vendor)s?\b.*\b(closed|shut down|banned)\b"),
    ("top_violators", r"\b(break|broke|breaking)\b.*\brules?\b|\bmost\b.*\bviolations?\b|\bviolations?\b.*\bmost\b"),
    ("suspicious_reviews", r"\b(suspicious|fake) reviews?\b"),
    ("late_by_district", r"\blate\b.*\b(district|region|province)s?\b|\b(district|region|province)s?\b.*\blate\b"),
    ("kpis", r"\bhow many sellers (are (there|suspended|blocked|verified|unverified)|does sokotrust have)\b"
             r"|\bunanswered complaints?\b|\b(overview|summary|headline figures)\b"),
    ("unlicensed_sellers", r"\b(unlicensed|without (a )?(verified )?licen[cs]e|no licen[cs]e)\b"),
]
# "how many sellers are suspended" is a count, not a list: keep it out of closed_sellers
COUNT_WORDS = re.compile(r"\bhow many\b|\bnumber of\b|\bcount\b", re.I)


def _cue(question):
    q = question.lower()
    for name, pattern in CUES:
        if re.search(pattern, q):
            if name == "closed_sellers" and COUNT_WORDS.search(q):
                return "kpis"
            return name
    return None


CLASSIFY_PROMPT = """You sort questions for SokoTrust, a website in Rwanda that checks online sellers.
Choose the ONE intent that fits the user's question best:
{intents}
- other_data: about SokoTrust sellers, orders, complaints, licences or violations, but none of the above
- not_in_data: not about SokoTrust data at all (greetings, general knowledge, weather, news, advice, maths)
Reply with JSON: {{"intent": "<name>"}}."""


def _ask_model(question):
    # A one-field JSON object: about 10 tokens, so it is quick to write. (A bare string was tried
    # and was faster, but the model then mostly picked the first name in the list.)
    schema = {"type": "object",
              "properties": {"intent": {"type": "string", "enum": list(INTENTS) + [OTHER_DATA, NOT_IN_DATA]}},
              "required": ["intent"]}
    intents = "\n".join(f"- {k}: {v[0]}" for k, v in INTENTS.items())
    payload = json.dumps({
        "model": local.OLLAMA_MODEL, "stream": False, "format": schema, "keep_alive": local.KEEP_ALIVE,
        "options": {"temperature": 0, "num_predict": 20},
        "messages": [{"role": "system", "content": CLASSIFY_PROMPT.format(intents=intents)},
                     {"role": "user", "content": question}],
    }).encode("utf-8")
    req = urllib.request.Request(f"{local.OLLAMA_URL}/api/chat", data=payload,
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=240) as resp:
        return json.loads(json.loads(resp.read())["message"]["content"])


def _seller_id(question):
    m = re.search(r"seller\s*(?:#|no\.?|number)?\s*(\d+)", question.lower())
    return int(m.group(1)) if m else None


def classify_offline(question):
    """The phrase rules only (no model): {"intent", "seller_id", "by"} or None."""
    name = _cue(question)
    return {"intent": name, "seller_id": _seller_id(question), "by": "phrase"} if name else None


def classify(question):
    """{"intent": name, "seller_id": int or None, "by": "phrase" or "model"}."""
    found = classify_offline(question)
    if found:
        return found
    try:
        name = _ask_model(question).get("intent")
    except (json.JSONDecodeError, KeyError, TypeError, AttributeError):
        name = None
    if name not in INTENTS and name not in (OTHER_DATA, NOT_IN_DATA):
        name = OTHER_DATA
    sid = _seller_id(question)            # the number is read from the question, not from the model
    if name == "seller_trust" and sid is None:
        name = OTHER_DATA                 # no seller number in the question: let the SQL path try
    return {"intent": name, "seller_id": sid if name == "seller_trust" else None, "by": "model"}


def answer(intent, seller_id, run_query):
    """Run the intent's fixed query (through the keyword-mode guard) and write the answer in Python.
    Returns {answer, sources, tables}. A question that is not about the data gets the fixed message:
    the assistant answers only from the database and never from the model's own knowledge."""
    if intent == NOT_IN_DATA:
        return {"answer": local.NO_DATA_MESSAGE, "sources": [], "tables": []}
    _, title, sql, write = INTENTS[intent]
    if intent == "seller_trust":
        title = f"{title} for seller {seller_id}"
    df, safe = ai.run_safe(sql(seller_id), run_query)
    if df.empty:
        text = (f"There is no seller {seller_id} in the database." if intent == "seller_trust"
                else f"{title}: the query ran but the database returned no rows, so there is nothing to report.")
    else:
        if intent in GROUPS:
            g, _ = ai.run_safe(GROUPS[intent], run_query)
            df.attrs["groups"] = dict(zip(g.grp, g.n))
        text = write(df, seller_id)
    df = df.drop(columns=[c for c in ("total_count",) if c in df])   # helper columns, not for display
    return {"answer": text, "sources": [safe], "tables": [(title, df)]}

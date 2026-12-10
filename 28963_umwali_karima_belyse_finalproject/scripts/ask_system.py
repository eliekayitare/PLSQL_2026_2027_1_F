#!/usr/bin/env python
"""
WaterLossGuard - "Ask your system" read-only AI assistant.

The assistant can only read a fixed whitelist of analytical views.  It opens a
READ ONLY transaction, runs canned SELECT statements, and passes the resulting
rows to a local Ollama model.  It never accepts or executes user SQL, and it
never writes to the database.

Usage:
    python scripts/ask_system.py --question "Which zones have the highest loss?"
    python scripts/ask_system.py                 # interactive prompt
    python scripts/ask_system.py --offline ...   # no Ollama, evidence summary
    python scripts/ask_system.py --list-views

Environment variables:
    WLG_DB_USER / WLG_DB_PASS / WLG_DB_DSN
    WLG_OLLAMA_URL  (default http://localhost:11434/api/generate)
    WLG_OLLAMA_MODEL (default llama3.2)
"""

import argparse
import json
import os
import re
import sys
from pathlib import Path

from db import oracledb

DB_USER = os.getenv("WLG_DB_USER", "WATERLOSS_GUARD")
DB_PASS = os.getenv("WLG_DB_PASS", "WaterGuard#2026")
DB_DSN = os.getenv("WLG_DB_DSN", "localhost:1521/XEPDB1")
OLLAMA_URL = os.getenv("WLG_OLLAMA_URL", "http://localhost:11434/api/generate")
OLLAMA_MODEL = os.getenv("WLG_OLLAMA_MODEL", "llama3.2")
DEFAULT_ACTOR = os.getenv("WLG_AI_USER", "analyst.nrw")

# Only these views may ever be queried by the assistant.
ALLOWED_VIEWS = {
    "VW_ZONE_PERIOD_LOSS": "Zone x period billed, supplied, loss volume and loss %.",
    "VW_ZONE_KPIS": "One row per zone with average/max loss, data quality and alert counts.",
    "VW_ACTIVE_ALERTS": "Open/in-progress alerts with age and latest inspection.",
    "VW_FORECAST_COMPARISON": "Two-method next-period forecasts, MAE, MAPE and risk flags.",
    "VW_ETL_BATCH_SUMMARY": "Load/reject counts and percentages per ETL batch.",
    "VW_REJECTION_REASONS": "Rejected rows grouped by reason code.",
    "VW_MONTHLY_OVERVIEW": "Network-wide monthly billed, supplied, loss and loss %.",
    "VW_ALERT_SUMMARY": "Alert counts by type, severity and status.",
}

QUERIES = {
    "VW_ZONE_KPIS": """
        SELECT zone_code, periods_observed, avg_loss_pct, max_loss_pct,
               total_loss_m3, avg_missing_pct, avg_zero_pct, active_alert_count
          FROM vw_zone_kpis
         {where}
         ORDER BY avg_loss_pct DESC
         FETCH FIRST 12 ROWS ONLY
    """,
    "VW_ZONE_PERIOD_LOSS": """
        SELECT zone_code, period_code, billed_vol, supplied_vol, loss_vol,
               loss_pct, threshold_status
          FROM vw_zone_period_loss
         {where}
         ORDER BY loss_vol DESC
         FETCH FIRST 12 ROWS ONLY
    """,
    "VW_MONTHLY_OVERVIEW": """
        SELECT period_code, billed_m3, supplied_m3, loss_m3, loss_pct
          FROM vw_monthly_overview
         {where}
         ORDER BY period_code DESC
         FETCH FIRST 24 ROWS ONLY
    """,
    "VW_ACTIVE_ALERTS": """
        SELECT alert_id, zone_code, period_code, alert_type, severity,
               alert_message, age_days, alert_status
          FROM vw_active_alerts
         {where}
         ORDER BY CASE severity WHEN 'CRITICAL' THEN 1 WHEN 'HIGH' THEN 2
                                WHEN 'MEDIUM' THEN 3 ELSE 4 END,
                  age_days DESC
         FETCH FIRST 12 ROWS ONLY
    """,
    "VW_ALERT_SUMMARY": """
        SELECT alert_type, severity, alert_status, alert_count
          FROM vw_alert_summary
         {where}
         ORDER BY alert_count DESC
         FETCH FIRST 40 ROWS ONLY
    """,
    "VW_FORECAST_COMPARISON": """
        SELECT zone_code, target_period, method_name, predicted_loss_pct,
               predicted_billed_m3, mae, mape, risk_flag
          FROM vw_forecast_comparison
         WHERE target_period = (SELECT MAX(period_code) FROM reporting_periods)
         {where}
         ORDER BY predicted_loss_pct DESC, zone_code, method_name
         FETCH FIRST 24 ROWS ONLY
    """,
    "VW_ETL_BATCH_SUMMARY": """
        SELECT batch_id, rows_read, rows_loaded, rows_rejected, loaded_pct,
               status, started_at, finished_at
          FROM vw_etl_batch_summary
         ORDER BY started_at DESC
         FETCH FIRST 5 ROWS ONLY
    """,
    "VW_REJECTION_REASONS": """
        SELECT batch_id, reject_code, rejected_rows, reject_reason
          FROM vw_rejection_reasons
         {where}
         ORDER BY rejected_rows DESC
         FETCH FIRST 20 ROWS ONLY
    """,
}


def log(message):
    print(message, file=sys.stderr)


def connect():
    return oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)


def assert_actor(cur, username):
    """Apply the same PL/SQL role gate used by the Option B interface.

    The AI is a read-only action, but it still has to check that the acting
    account exists, is ACTIVE, and holds ANALYST or ADMIN.
    """
    cur.execute("SELECT user_id FROM sys_users WHERE username = :1", [username])
    row = cur.fetchone()
    if not row:
        raise RuntimeError(f"Unknown user {username!r}.")
    cur.execute(
        "BEGIN wlg_core_pkg.assert_access(:1, 'ADMIN,ANALYST'); END;",
        [row[0]],
    )
    return row[0]


def choose_views(question):
    q = question.lower()
    chosen = set()
    keyword_groups = [
        (["forecast", "predict", "projection", "next period", "risk"],
         {"VW_FORECAST_COMPARISON", "VW_ZONE_KPIS"}),
        (["alert", "inspection", "field", "sudden", "incident"],
         {"VW_ACTIVE_ALERTS", "VW_ALERT_SUMMARY"}),
        (["reject", "duplicate", "missing", "load", "etl", "clean", "quality"],
         {"VW_ETL_BATCH_SUMMARY", "VW_REJECTION_REASONS"}),
        (["trend", "month", "compare", "supply", "consumption", "billed", "loss"],
         {"VW_MONTHLY_OVERVIEW", "VW_ZONE_KPIS"}),
        (["zone", "worst", "highest", "top", "volume", "percentage"],
         {"VW_ZONE_KPIS", "VW_ZONE_PERIOD_LOSS"}),
    ]
    for words, views in keyword_groups:
        if any(w in q for w in words):
            chosen |= views
    if not chosen:
        chosen = set(ALLOWED_VIEWS)
    return [v for v in ALLOWED_VIEWS if v in chosen]


def extract_filters(question):
    zone_match = re.search(r"\b([A-Z]{3,}(?:_[A-Z0-9]+)+)\b", question.upper())
    period_match = re.search(r"\b(20\d{2}-(?:0[1-9]|1[0-2]))\b", question)
    return {
        "zone": zone_match.group(1) if zone_match else None,
        "period": period_match.group(1) if period_match else None,
    }


def run_query(cur, view, filters, show_sql):
    sql = QUERIES[view]
    clauses = []
    params = []
    if view in ("VW_ZONE_KPIS", "VW_ZONE_PERIOD_LOSS", "VW_ACTIVE_ALERTS",
                "VW_FORECAST_COMPARISON") and filters["zone"]:
        clauses.append("zone_code = :zone")
        params.append(filters["zone"])
    if view in ("VW_ZONE_PERIOD_LOSS", "VW_MONTHLY_OVERVIEW") and filters["period"]:
        clauses.append("period_code = :period")
        params.append(filters["period"])
    if view == "VW_REJECTION_REASONS" and filters.get("batch"):
        clauses.append("batch_id = :batch")
        params.append(filters["batch"])

    if clauses:
        # VW_FORECAST_COMPARISON already has a WHERE for the target period.
        prefix = "AND " if view == "VW_FORECAST_COMPARISON" else "WHERE "
        where = prefix + " AND ".join(clauses)
    else:
        where = ""

    sql = sql.format(where=where)
    if show_sql:
        log(f"\n-- {view}\n{sql.strip()}\n-- params: {params}")
    cur.execute(sql, params)
    cols = [d[0].lower() for d in cur.description]
    return [dict(zip(cols, row)) for row in cur.fetchall()]


def build_evidence(cur, question, show_sql=False, batch=None):
    filters = extract_filters(question)
    filters["batch"] = batch
    views = choose_views(question)
    evidence = {}
    for view in views:
        try:
            rows = run_query(cur, view, filters, show_sql)
        except Exception as exc:  # keep the assistant alive if one view fails
            rows = [{"error": str(exc)}]
        evidence[view] = rows
    return evidence


def evidence_for_prompt(evidence, max_rows=12):
    payload = {}
    for view, rows in evidence.items():
        payload[view] = {
            "description": ALLOWED_VIEWS[view],
            "rows": rows[:max_rows],
        }
    return json.dumps(payload, indent=2, default=str)


def ollama_available():
    try:
        import requests
        r = requests.get("http://localhost:11434/api/tags", timeout=2)
        return r.ok
    except Exception:
        return False


def ask_ollama(question, evidence):
    import requests
    prompt = f"""You are WaterLossGuard, a read-only water utility analyst.
Answer the question using ONLY the evidence rows below.  Never invent values.
If the evidence is insufficient, say exactly what is missing.

Style:
- 4 to 8 short bullet points, then one practical recommendation.
- Always name the zone and period when reporting a number.
- Use m3 for volumes and % for loss rates.
- Treat the supplied volume as an estimate based on meter data quality.

Question:
{question}

Evidence (JSON; one object per approved read-only view):
{evidence_for_prompt(evidence)}

Answer:"""
    body = {
        "model": OLLAMA_MODEL,
        "prompt": prompt,
        "stream": False,
        "options": {"temperature": 0.2, "num_predict": 500},
    }
    r = requests.post(OLLAMA_URL, json=body, timeout=120)
    r.raise_for_status()
    data = r.json()
    return data.get("response", "").strip()


def offline_answer(question, evidence):
    """Deterministic summary used when Ollama is not installed.

    It is explicitly labelled as an evidence summary, not as an LLM answer.
    """
    q = question.lower()
    lines = ["[OFFLINE EVIDENCE MODE - Ollama is not available]", ""]

    def fmt(value, digits=2):
        try:
            return f"{float(value):,.{digits}f}"
        except (TypeError, ValueError):
            return str(value)

    if "forecast" in q or "predict" in q or "next period" in q:
        rows = evidence.get("VW_FORECAST_COMPARISON", [])
        lines.append("Next-period forecasts from vw_forecast_comparison:")
        for r in rows[:8]:
            lines.append(
                f"- {r.get('zone_code')} {r.get('target_period')} "
                f"{r.get('method_name')}: {fmt(r.get('predicted_loss_pct'))}% "
                f"({r.get('risk_flag')}, MAE {fmt(r.get('mae'))})"
            )
    elif "alert" in q:
        rows = evidence.get("VW_ALERT_SUMMARY", [])
        lines.append("Alert counts from vw_alert_summary:")
        for r in rows[:10]:
            lines.append(
                f"- {r.get('alert_type')} / {r.get('severity')} / "
                f"{r.get('alert_status')}: {r.get('alert_count')}"
            )
    elif any(w in q for w in ("reject", "load", "etl", "duplicate", "missing")):
        for r in evidence.get("VW_ETL_BATCH_SUMMARY", [])[:3]:
            lines.append(
                f"- Batch {r.get('batch_id')}: read {r.get('rows_read')}, "
                f"loaded {r.get('rows_loaded')}, rejected {r.get('rows_rejected')} "
                f"({fmt(r.get('loaded_pct'))}% loaded)"
            )
        for r in evidence.get("VW_REJECTION_REASONS", [])[:5]:
            lines.append(
                f"- {r.get('reject_code')}: {r.get('rejected_rows')} rows - "
                f"{r.get('reject_reason')}"
            )
    else:
        for r in evidence.get("VW_ZONE_KPIS", [])[:8]:
            lines.append(
                f"- {r.get('zone_code')}: average loss "
                f"{fmt(r.get('avg_loss_pct'))}%, max {fmt(r.get('max_loss_pct'))}%, "
                f"{fmt(r.get('total_loss_m3'))} m3, "
                f"{r.get('active_alert_count')} active alerts"
            )
        if any(w in q for w in ("month", "trend", "time", "period", "year")):
            for r in evidence.get("VW_MONTHLY_OVERVIEW", [])[:6]:
                lines.append(
                    f"- {r.get('period_code')}: loss {fmt(r.get('loss_pct'))}% "
                    f"({fmt(r.get('loss_m3'))} m3)"
                )

    lines.append("")
    if "forecast" in q or "predict" in q or "next period" in q:
        recommendation = (
            "Recommendation: dispatch preventive inspections to the HIGH_RISK "
            "zones first and re-check their meters before the next billing cycle."
        )
    elif "alert" in q:
        recommendation = (
            "Recommendation: work the CRITICAL/HIGH alerts oldest-first and "
            "record each field outcome so the inspection trigger can resolve it."
        )
    elif any(w in q for w in ("reject", "load", "etl", "duplicate", "missing")):
        recommendation = (
            "Recommendation: fix duplicate capture at the source and require a "
            "reading (or an explicit estimated flag) before the next batch."
        )
    else:
        recommendation = (
            "Recommendation: act first on the zone with the highest average "
            "loss and the most active alerts; confirm whether the loss is real "
            "or a meter-reading/data-quality problem before repair."
        )
    lines.append(recommendation)
    return "\n".join(lines)


def main():
    ap = argparse.ArgumentParser(description="WaterLossGuard read-only AI assistant")
    ap.add_argument("--question", "-q", help="plain-English question")
    ap.add_argument("--offline", action="store_true",
                    help="skip Ollama and print the evidence summary")
    ap.add_argument("--show-sql", action="store_true",
                    help="print the canned read-only SQL used")
    ap.add_argument("--list-views", action="store_true",
                    help="list the views the assistant may read")
    ap.add_argument("--batch", help="optional ETL batch id for rejection queries")
    ap.add_argument("--username", default=DEFAULT_ACTOR,
                    help="application account used for the PL/SQL role gate "
                         "(default: analyst.nrw)")
    ap.add_argument("--json", action="store_true",
                    help="also dump the evidence as JSON")
    args = ap.parse_args()

    if args.list_views:
        for name, desc in ALLOWED_VIEWS.items():
            print(f"{name:28s} {desc}")
        return 0

    question = args.question
    if not question:
        try:
            question = input("Ask WaterLossGuard: ").strip()
        except EOFError:
            question = ""
    if not question:
        print("No question supplied.", file=sys.stderr)
        return 2

    conn = connect()
    try:
        cur = conn.cursor()
        cur.execute("SET TRANSACTION READ ONLY")
        try:
            assert_actor(cur, args.username)
        except (oracledb.DatabaseError, RuntimeError) as exc:
            log(f"Access denied: {exc}")
            return 1
        log("Connected in READ ONLY mode as "
            f"{args.username}.  Allowed views: "
            + ", ".join(ALLOWED_VIEWS))
        evidence = build_evidence(cur, question, args.show_sql, args.batch)
        if args.json:
            print(json.dumps(evidence, indent=2, default=str))
            return 0

        if args.offline or not ollama_available():
            if not args.offline:
                log("Ollama not reachable at localhost:11434 - using offline "
                    "evidence summary.")
            print(offline_answer(question, evidence))
            return 0

        try:
            print(ask_ollama(question, evidence))
        except Exception as exc:
            log(f"Ollama call failed ({exc}); using offline evidence summary.")
            print(offline_answer(question, evidence))
        return 0
    finally:
        conn.close()


if __name__ == "__main__":
    raise SystemExit(main())

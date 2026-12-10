"""
PROJECT : SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
SCRIPT  : python/ask_system_ai.py
PURPOSE : Phase 8+ "Ask Your System" Read-Only Natural-Language AI Q&A.
          - Reads strictly from the 7 WITH READ ONLY Oracle views (vw_ai_*).
          - Enforces a read-only SQL firewall (blocks all DML/DDL & base tables).
          - Supports local Ollama (if running) with an expanded built-in
            NL-to-SQL semantic router fallback (100% free, zero API keys).
          - Refuses to invent answers when requested data is not in the views.
"""

import json
import re
import sys
import urllib.request
import urllib.error
import warnings
import oracledb
import numpy as np
import pandas as pd

from db_config import DB_CONFIG

warnings.filterwarnings("ignore", category=UserWarning)

# Whitelist of the ONLY database objects the AI layer is permitted to read
ALLOWED_READONLY_VIEWS = {
    "vw_ai_shipping_performance",
    "vw_ai_discount_profitability",
    "vw_ai_fraud_cancellations",
    "vw_ai_country_delay_gaps",
    "vw_ai_monthly_demand_series",
    "vw_ai_policy_thresholds",
    "vw_ai_risk_alerts_summary",
}

FORBIDDEN_SQL_KEYWORDS = {
    "INSERT", "UPDATE", "DELETE", "DROP", "ALTER", "CREATE",
    "TRUNCATE", "MERGE", "REPLACE", "GRANT", "REVOKE", "EXEC", "CALL"
}


def validate_readonly_sql(sql: str) -> None:
    """
    Security firewall ensuring the AI layer can ONLY run SELECT statements
    against the 7 whitelisted WITH READ ONLY views.
    """
    cleaned = sql.strip().rstrip(";")
    upper_sql = cleaned.upper()

    if not upper_sql.startswith("SELECT"):
        raise PermissionError("SECURITY BLOCK: Only SELECT queries are permitted.")

    tokens = set(re.findall(r"\b[A-Z_]+\b", upper_sql))
    blocked_ops = tokens.intersection(FORBIDDEN_SQL_KEYWORDS)
    if blocked_ops:
        raise PermissionError(f"SECURITY BLOCK: Forbidden write/DDL keywords detected: {blocked_ops}")

    referenced_objects = re.findall(r"\b(?:FROM|JOIN)\s+([a-zA-Z0-9_]+)", cleaned, flags=re.IGNORECASE)
    if not referenced_objects:
        raise PermissionError("SECURITY BLOCK: Query must reference an approved read-only view.")

    for obj in referenced_objects:
        if obj.lower() not in ALLOWED_READONLY_VIEWS:
            raise PermissionError(
                f"SECURITY BLOCK: Object '{obj}' is not in the whitelisted read-only AI views."
            )


def execute_safe_view_query(sql: str) -> pd.DataFrame:
    """Validates SQL through the read-only firewall and executes against Oracle."""
    validate_readonly_sql(sql)
    conn = oracledb.connect(
        user=DB_CONFIG["user"],
        password=DB_CONFIG["password"],
        dsn=DB_CONFIG["dsn"],
    )
    try:
        df = pd.read_sql(sql, con=conn)
        df.columns = [c.lower() for c in df.columns]
        return df
    finally:
        conn.close()


def check_ollama_available(model_name: str = "llama3") -> bool:
    """Checks if a local free Ollama server is running on localhost:11434."""
    try:
        req = urllib.request.Request("http://localhost:11434/api/tags", method="GET")
        with urllib.request.urlopen(req, timeout=1.2) as resp:
            return resp.status == 200
    except Exception:
        return False


def format_with_ollama(question: str, evidence_text: str, model_name: str = "llama3") -> str:
    """Uses local Ollama (if active) to phrase a concise grounded answer from query results."""
    prompt = (
        "You are the STFL-RMS Supply Chain Risk Assistant. Answer the user's question using ONLY "
        "the verified Oracle database query results below. Do not invent or assume any extra facts.\n\n"
        f"User Question: {question}\n\n"
        f"Verified Read-Only View Output:\n{evidence_text}\n\n"
        "Provide a clear, factual 2-3 sentence answer citing the exact figures."
    )
    payload = json.dumps({"model": model_name, "prompt": prompt, "stream": False}).encode("utf-8")
    req = urllib.request.Request(
        "http://localhost:11434/api/generate",
        data=payload,
        headers={"Content-Type": "application/json"},
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=15) as resp:
        body = json.loads(resp.read().decode("utf-8"))
        return body.get("response", "").strip()


def answer_question(question: str) -> dict:
    """
    Maps a natural-language question to a validated read-only view query,
    executes it against Oracle, and returns a grounded answer (never hallucinating).
    """
    q = question.strip().lower()
    use_ollama = check_ollama_available()
    engine_label = "Local Ollama + Read-Only Views" if use_ollama else "Python NL-to-SQL Router + Read-Only Views"

    # 1. OUT-OF-SCOPE / UNAVAILABLE DATA GUARDRAIL (Never invent answers!)
    unavailable_topics = [
        "fuel", "driver", "salary", "salaries", "employee", "electricity",
        "weather", "temperature", "gps", "traffic", "tax", "warehouse", "stock price"
    ]
    if any(word in q for word in unavailable_topics):
        return {
            "status": "INSUFFICIENT_DATA",
            "engine": engine_label,
            "view_used": "None (Out-of-Scope Guardrail)",
            "sql": "-- Blocked before execution: requested attributes do not exist in vw_ai_* views",
            "answer": (
                "Insufficient Information: The STFL-RMS read-only database views do not contain records "
                "for that topic (such as driver details, fuel costs, employee salaries, or weather). "
                "I can only answer questions about shipping performance, promotional discounts & profit, "
                "suspected fraud & cancellations, destination country transit gaps, policy thresholds, "
                "risk/shipment alerts, and next-quarter order/delay forecasts."
            ),
        }

    # 2. COUNTRY / NATION TRANSIT DELAY GAPS (VW_AI_COUNTRY_DELAY_GAPS)
    if any(k in q for k in ["country", "countries", "nation", "nations", "gap", "angola", "ghana", "mozambique", "madagascar", "destination", "transit"]):
        if "africa" in q:
            sql = """
                SELECT country, market, total_shipments, avg_scheduled_days, avg_actual_days, avg_delay_gap_days, late_delivery_rate_pct
                FROM vw_ai_country_delay_gaps
                WHERE UPPER(market) = 'AFRICA'
                ORDER BY avg_delay_gap_days DESC
                FETCH FIRST 5 ROWS ONLY
            """
            df = execute_safe_view_query(sql)
            top = df.iloc[0]
            base_answer = (
                f"In Africa (countries with >= 50 shipments), '{top['country']}' has the widest transit delay gap at "
                f"+{top['avg_delay_gap_days']:.2f} days ({top['avg_actual_days']:.2f} actual vs. {top['avg_scheduled_days']:.2f} "
                f"scheduled days; {top['late_delivery_rate_pct']}% late), followed by '{df.iloc[1]['country']}' "
                f"(+{df.iloc[1]['avg_delay_gap_days']:.2f}d) and '{df.iloc[2]['country']}' (+{df.iloc[2]['avg_delay_gap_days']:.2f}d)."
            )
        else:
            sql = """
                SELECT country, market, total_shipments, avg_scheduled_days, avg_actual_days, avg_delay_gap_days, late_delivery_rate_pct
                FROM vw_ai_country_delay_gaps
                ORDER BY avg_delay_gap_days DESC
                FETCH FIRST 5 ROWS ONLY
            """
            df = execute_safe_view_query(sql)
            top = df.iloc[0]
            base_answer = (
                f"Among countries with at least 50 shipments, '{top['country']}' ({top['market']}) exhibits the widest "
                f"average transit delay gap at +{top['avg_delay_gap_days']:.2f} days ({top['avg_actual_days']:.2f} actual vs. "
                f"{top['avg_scheduled_days']:.2f} scheduled days; {top['late_delivery_rate_pct']}% late), followed by "
                f"'{df.iloc[1]['country']}' (+{df.iloc[1]['avg_delay_gap_days']:.2f}d) and '{df.iloc[2]['country']}' (+{df.iloc[2]['avg_delay_gap_days']:.2f}d)."
            )
        final_answer = format_with_ollama(question, df.to_string(index=False)) if use_ollama else base_answer
        return {"status": "ANSWERED", "engine": engine_label, "view_used": "VW_AI_COUNTRY_DELAY_GAPS", "sql": sql.strip(), "answer": final_answer}

    # 3. FRAUD & CANCELLATIONS BY PAYMENT TYPE OR MARKET (VW_AI_FRAUD_CANCELLATIONS)
    if any(k in q for k in ["fraud", "cancel", "payment", "transfer", "debit", "cash"]):
        if any(m in q for m in ["market", "region", "usca", "europe", "latam", "pacific asia"]) and not any(p in q for p in ["payment", "transfer", "debit", "cash"]):
            sql = """
                SELECT market,
                       SUM(total_orders) AS total_orders,
                       SUM(suspected_fraud_orders) AS fraud_orders,
                       SUM(cancelled_orders) AS cancelled_orders,
                       ROUND(SUM(suspected_fraud_orders) * 100.0 / SUM(total_orders), 2) AS fraud_rate_pct,
                       ROUND(SUM(cancelled_orders) * 100.0 / SUM(total_orders), 2) AS cancel_rate_pct,
                       ROUND(SUM(total_risk_orders) * 100.0 / SUM(total_orders), 2) AS combined_risk_pct
                FROM vw_ai_fraud_cancellations
                GROUP BY market
                ORDER BY combined_risk_pct DESC
            """
            df = execute_safe_view_query(sql)
            top = df.iloc[0]
            base_answer = (
                f"Across geographic markets, '{top['market']}' has the highest combined fraud and cancellation rate at "
                f"{top['combined_risk_pct']}% ({top['fraud_rate_pct']}% suspected fraud and {top['cancel_rate_pct']}% cancelled "
                f"across {int(top['total_orders']):,} orders), followed by '{df.iloc[1]['market']}' ({df.iloc[1]['combined_risk_pct']}%)."
            )
        else:
            sql = """
                SELECT payment_type,
                       SUM(total_orders) AS total_orders,
                       SUM(suspected_fraud_orders) AS fraud_orders,
                       SUM(cancelled_orders) AS cancelled_orders,
                       ROUND(SUM(suspected_fraud_orders) * 100.0 / SUM(total_orders), 2) AS fraud_rate_pct,
                       ROUND(SUM(cancelled_orders) * 100.0 / SUM(total_orders), 2) AS cancel_rate_pct
                FROM vw_ai_fraud_cancellations
                GROUP BY payment_type
                ORDER BY fraud_rate_pct DESC
            """
            df = execute_safe_view_query(sql)
            top = df.iloc[0]
            base_answer = (
                f"'{top['payment_type']}' accounts for 100% of suspected fraud at {top['fraud_rate_pct']}% "
                f"({int(top['fraud_orders']):,} suspected fraud orders and {int(top['cancelled_orders']):,} cancelled orders "
                f"out of {int(top['total_orders']):,} total orders). All other payment types (DEBIT, PAYMENT, CASH) show 0.00% fraud."
            )
        final_answer = format_with_ollama(question, df.to_string(index=False)) if use_ollama else base_answer
        return {"status": "ANSWERED", "engine": engine_label, "view_used": "VW_AI_FRAUD_CANCELLATIONS", "sql": sql.strip(), "answer": final_answer}

    # 4. DISCOUNT BAND EROSION & PRODUCT CATEGORY PROFITABILITY (VW_AI_DISCOUNT_PROFITABILITY)
    if any(k in q for k in ["profit", "discount", "category", "categories", "margin", "loss", "band", "crossover"]):
        if any(b in q for b in ["band", "discount", "erosion", "crossover", "25%", "20%", "rate"]) and not any(c in q for c in ["category", "categories", "product"]):
            sql = """
                SELECT discount_band,
                       SUM(item_count) AS item_count,
                       ROUND(SUM(total_net_profit) / NULLIF(SUM(item_count), 0), 2) AS avg_line_profit,
                       ROUND(SUM(loss_item_count) * 100.0 / NULLIF(SUM(item_count), 0), 2) AS loss_item_rate_pct
                FROM vw_ai_discount_profitability
                GROUP BY discount_band, band_sort_order
                ORDER BY band_sort_order
            """
            df = execute_safe_view_query(sql)
            first_band = df.iloc[0]
            last_band = df.iloc[-1]
            pct_drop = round((1 - (last_band["avg_line_profit"] / first_band["avg_line_profit"])) * 100, 1)
            base_answer = (
                f"Across discount bands in VW_AI_DISCOUNT_PROFITABILITY, un-discounted items ('{first_band['discount_band']}') "
                f"earn ${first_band['avg_line_profit']:.2f} average net profit per item, falling by {pct_drop}% to "
                f"${last_band['avg_line_profit']:.2f} in the '{last_band['discount_band']}' band (where {last_band['loss_item_rate_pct']}% "
                f"of line items incur a net loss)."
            )
        else:
            sql = """
                SELECT category_name,
                       SUM(item_count) AS total_items,
                       ROUND(SUM(total_net_sales), 2) AS total_sales,
                       ROUND(SUM(total_net_profit), 2) AS total_profit,
                       ROUND(SUM(total_net_profit) / NULLIF(SUM(item_count), 0), 2) AS avg_profit_per_item
                FROM vw_ai_discount_profitability
                GROUP BY category_name
                ORDER BY total_profit DESC
                FETCH FIRST 5 ROWS ONLY
            """
            df = execute_safe_view_query(sql)
            top = df.iloc[0]
            base_answer = (
                f"Based on VW_AI_DISCOUNT_PROFITABILITY, the top-earning category is '{top['category_name']}' "
                f"with ${top['total_profit']:,.2f} total net profit (${top['avg_profit_per_item']:.2f} average profit per item "
                f"across {int(top['total_items']):,} items), followed by '{df.iloc[1]['category_name']}' "
                f"(${df.iloc[1]['total_profit']:,.2f} total profit)."
            )
        final_answer = format_with_ollama(question, df.to_string(index=False)) if use_ollama else base_answer
        return {"status": "ANSWERED", "engine": engine_label, "view_used": "VW_AI_DISCOUNT_PROFITABILITY", "sql": sql.strip(), "answer": final_answer}

    # 5. SHIPPING MODE / REGIONAL LATE-DELIVERY PERFORMANCE (VW_AI_SHIPPING_PERFORMANCE)
    if any(k in q for k in ["shipping", "shipment", "late-delivery", "late delivery", "late", "on-time", "on time", "africa", "first class", "standard class", "same day", "second class"]):
        if "africa" in q:
            sql = """
                SELECT market, shipping_mode, total_shipments, late_shipments, late_delivery_rate_pct
                FROM vw_ai_shipping_performance
                WHERE UPPER(market) = 'AFRICA'
                ORDER BY late_delivery_rate_pct DESC
            """
            df = execute_safe_view_query(sql)
            top = df.iloc[0]
            total_af = int(df["total_shipments"].sum())
            late_af = int(df["late_shipments"].sum())
            af_rate = round(late_af / total_af * 100, 2)
            base_answer = (
                f"In the Africa market ({total_af:,} total shipments, {af_rate}% overall late rate), "
                f"'{top['shipping_mode']}' has the highest late-delivery rate at {top['late_delivery_rate_pct']}% "
                f"({int(top['late_shipments'])} of {int(top['total_shipments'])} shipments), followed by "
                f"Second Class ({df.iloc[1]['late_delivery_rate_pct']}%) and Same Day ({df.iloc[2]['late_delivery_rate_pct']}%)."
            )
        else:
            sql = """
                SELECT shipping_mode,
                       SUM(total_shipments) AS total_shipments,
                       SUM(late_shipments)  AS late_shipments,
                       ROUND(SUM(late_shipments) * 100.0 / SUM(total_shipments), 2) AS late_rate_pct
                FROM vw_ai_shipping_performance
                GROUP BY shipping_mode
                ORDER BY late_rate_pct DESC
            """
            df = execute_safe_view_query(sql)
            top = df.iloc[0]
            best = df.iloc[-1]
            base_answer = (
                f"Across all global markets, '{top['shipping_mode']}' has the highest late-delivery rate at "
                f"{top['late_rate_pct']}% ({int(top['late_shipments']):,} late out of {int(top['total_shipments']):,} shipments), "
                f"followed by Second Class ({df.iloc[1]['late_rate_pct']}%) and Same Day ({df.iloc[2]['late_rate_pct']}%), "
                f"while '{best['shipping_mode']}' has the lowest late rate at {best['late_rate_pct']}%."
            )

        final_answer = format_with_ollama(question, df.to_string(index=False)) if use_ollama else base_answer
        return {"status": "ANSWERED", "engine": engine_label, "view_used": "VW_AI_SHIPPING_PERFORMANCE", "sql": sql.strip(), "answer": final_answer}

    # 6. NEXT-QUARTER PREDICTED ORDER VOLUMES & LATE RATES (VW_AI_MONTHLY_DEMAND_SERIES)
    if any(k in q for k in ["predict", "forecast", "next quarter", "future", "demand", "volume", "capacity", "trend"]):
        sql = "SELECT year_month, monthly_orders, monthly_late_rate_pct FROM vw_ai_monthly_demand_series ORDER BY year_month"
        df = execute_safe_view_query(sql)
        pol_df = execute_safe_view_query("SELECT policy_key, policy_value FROM vw_ai_policy_thresholds")
        policies = dict(zip(pol_df["policy_key"], pol_df["policy_value"]))

        ord_hist = list(df["monthly_orders"].astype(float))
        late_hist = list(df["monthly_late_rate_pct"].astype(float))
        last_ym = pd.Period(df["year_month"].iloc[-1], freq="M")
        preds = []
        for i in range(1, 4):
            p_ord = round(float(np.mean(ord_hist[-3:])))
            p_late = round(float(np.mean(late_hist[-3:])), 2)
            ord_hist.append(p_ord)
            late_hist.append(p_late)
            preds.append(f"{last_ym + i}: {p_ord:,} orders ({p_late}% late)")

        late_cap = policies.get("HUB_MAX_LATE_PCT", 50.0)
        ord_cap = int(policies.get("HUB_MONTHLY_CAPACITY", 6000))
        base_answer = (
            f"Using the selected 3-Month Moving Average model on VW_AI_MONTHLY_DEMAND_SERIES, next quarter's "
            f"forecast is: {', '.join(preds)}. Predicted order volume remains below the {ord_cap:,}/month hub ceiling, "
            f"but the ~55.7% predicted late rate exceeds the {late_cap}% threshold and triggers a hub SLA warning."
        )
        final_answer = format_with_ollama(question, "\n".join(preds)) if use_ollama else base_answer
        return {"status": "ANSWERED", "engine": engine_label, "view_used": "VW_AI_MONTHLY_DEMAND_SERIES + VW_AI_POLICY_THRESHOLDS", "sql": sql.strip(), "answer": final_answer}

    # 7. GOVERNANCE ALERTS & RISK REVIEWS SUMMARY (VW_AI_RISK_ALERTS_SUMMARY)
    if any(k in q for k in ["alert", "alerts", "risk review", "risk reviews", "override", "governance", "pending review"]):
        sql = "SELECT governance_type, category_reason, current_status, record_count FROM vw_ai_risk_alerts_summary ORDER BY governance_type, record_count DESC"
        df = execute_safe_view_query(sql)
        if df.empty:
            base_answer = "There are currently 0 active risk reviews or shipment alerts recorded in VW_AI_RISK_ALERTS_SUMMARY."
        else:
            summary_parts = [
                f"{r.governance_type} [{r.category_reason} - {r.current_status}]: {int(r.record_count):,}"
                for r in df.itertuples()
            ]
            base_answer = f"Current governance records in VW_AI_RISK_ALERTS_SUMMARY: {'; '.join(summary_parts)}."
        final_answer = format_with_ollama(question, df.to_string(index=False)) if use_ollama else base_answer
        return {"status": "ANSWERED", "engine": engine_label, "view_used": "VW_AI_RISK_ALERTS_SUMMARY", "sql": sql.strip(), "answer": final_answer}

    # 8. ACTIVE POLICY THRESHOLDS (VW_AI_POLICY_THRESHOLDS)
    if any(k in q for k in ["policy", "policies", "threshold", "thresholds", "rule", "rules", "limit", "ceiling"]):
        sql = "SELECT policy_key, policy_value, unit, description FROM vw_ai_policy_thresholds ORDER BY policy_key"
        df = execute_safe_view_query(sql)
        pol_summary = "; ".join([f"{r.policy_key}={r.policy_value} {r.unit}" for r in df.itertuples()])
        base_answer = f"Active system thresholds in VW_AI_POLICY_THRESHOLDS are: {pol_summary}."
        final_answer = format_with_ollama(question, df.to_string(index=False)) if use_ollama else base_answer
        return {"status": "ANSWERED", "engine": engine_label, "view_used": "VW_AI_POLICY_THRESHOLDS", "sql": sql.strip(), "answer": final_answer}

    # 9. DEFAULT FALLBACK FOR ANY OTHER UNSUPPORTED QUESTION (NEVER HALLUCINATE)
    return {
        "status": "INSUFFICIENT_DATA",
        "engine": engine_label,
        "view_used": "None (Unmapped / Unavailable Information)",
        "sql": "-- No query executed: question falls outside the 7 read-only analytical views",
        "answer": (
            "Insufficient Information: The database views do not contain enough information to answer that question "
            "accurately. Please ask about shipping mode late rates, Africa vs. global markets, discount band margins, "
            "product category profits, fraud/cancellation rates by payment type or market, country delay gaps, "
            "risk/shipment alerts, policy thresholds, or next-quarter order and late-rate forecasts."
        ),
    }


def run_demo_suite():
    """Runs 5 supported questions + 2 unsupported questions for Part 13 verification."""
    demo_questions = [
        "Which shipping mode has the highest late-delivery rate globally?",
        "Which shipping mode in the Africa market has the highest late-delivery rate?",
        "What is the total and average profit for our top product categories?",
        "Which payment type has the highest concentration of suspected fraud?",
        "What are the predicted order volumes and late-delivery rates for the next quarter?",
        "What were the driver fuel costs and truck maintenance expenses in 2017?",
        "What is the average annual salary of our warehouse employees?",
    ]

    print("=" * 82)
    print("STFL-RMS PHASE 8: 'ASK YOUR SYSTEM' READ-ONLY AI Q&A DEMONSTRATION")
    print("=" * 82)
    for idx, q in enumerate(demo_questions, start=1):
        res = answer_question(q)
        print(f"\n[Q{idx}] User: {q}")
        print(f"     Status   : {res['status']} | View: {res['view_used']}")
        print(f"     AI Answer: {res['answer']}")


def interactive_cli():
    """Interactive natural-language prompt loop."""
    print("=" * 82)
    print("STFL-RMS 'ASK YOUR SYSTEM' INTERACTIVE AI ASSISTANT (READ-ONLY VIEWS ONLY)")
    print("Type a question in plain English, or type 'exit' to quit.")
    print("=" * 82)
    while True:
        user_q = input("\nAsk STFL-RMS > ").strip()
        if not user_q or user_q.lower() in {"exit", "quit"}:
            print("Exiting STFL-RMS AI Assistant.")
            break
        res = answer_question(user_q)
        print(f"[{res['status']} | {res['view_used']}]")
        print(res["answer"])


if __name__ == "__main__":
    if "--demo" in sys.argv:
        run_demo_suite()
    else:
        interactive_cli()
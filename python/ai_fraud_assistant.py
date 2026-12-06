import re
import sys
import requests
import oracledb

ALLOWED_VIEWS = {
    "vw_hourly_fraud_trends",
    "vw_txn_type_risk_summary",
    "vw_high_risk_wallets",
    "vw_agent_cashout_analytics",
    "vw_compliance_audit_trail",
    "vw_dispute_operations_board",
}

FORBIDDEN_KEYWORDS = re.compile(
    r"\b(INSERT|UPDATE|DELETE|DROP|ALTER|TRUNCATE|CREATE|MERGE|GRANT|REVOKE|EXEC|EXECUTE|CALL|BEGIN|DECLARE)\b",
    re.IGNORECASE,
)

SCHEMA_PROMPT = """You are a read-only Oracle SQL generator for MoMo-Guard.
Convert the user question into ONE valid Oracle SELECT query using ONLY these views:
1. vw_txn_type_risk_summary(txn_type, total_txns, total_amount, confirmed_fraud_txns, confirmed_fraud_amount, fraud_rate_pct, pct_of_total_fraud_loss, fraud_loss_rank)
2. vw_hourly_fraud_trends(step_hour, total_txns, total_volume, fraud_txns, fraud_volume, system_flagged_txns, fraud_rate_pct, fraud_delta_prev_hr, fraud_3hr_moving_avg, cumulative_fraud_loss)
3. vw_high_risk_wallets(risk_rank, wallet_id, account_code, holder_name, wallet_status, current_balance, total_outflow, distinct_incoming_senders, total_alerts, open_alerts, dynamic_risk_score, freeze_reason)
4. vw_agent_cashout_analytics(agent_id, agent_code, agent_name, district, agent_status, daily_cashout_limit, total_cashout_txns, total_cashout_volume, fraud_cashout_txns, fraud_cashout_volume, district_volume_rank)
5. vw_compliance_audit_trail(audit_id, action_timestamp, action_type, target_table, target_record_id, old_value, new_value, justification, staff_user_id, staff_username, staff_full_name, staff_role)
6. vw_dispute_operations_board(dispute_id, priority, dispute_status, logged_at, wallet_account, customer_name, wallet_status, txn_id, txn_type, disputed_amount, txn_status, logged_by_staff, customer_statement)
Rules: If the question cannot be answered using ONLY the columns above (e.g., weather, stock prices, or unrelated topics), return ONLY the word UNSUPPORTED. Otherwise return ONLY the SQL query without markdown fences or semicolons. Always limit large outputs with FETCH FIRST 10 ROWS ONLY."""


def fallback_nl_to_sql(question: str) -> str:
    q = question.lower()
    if "audit" in q or "override" in q or "compliance" in q or "officer" in q:
        return "SELECT audit_id, action_type, target_table, old_value, new_value, staff_full_name, staff_role, justification FROM vw_compliance_audit_trail ORDER BY audit_id"
    if "channel" in q or "type" in q or "transfer" in q:
        return "SELECT * FROM vw_txn_type_risk_summary ORDER BY fraud_loss_rank"
    if "wallet" in q or "frozen" in q or "risk" in q:
        return "SELECT risk_rank, account_code, wallet_status, total_outflow, open_alerts, dynamic_risk_score, freeze_reason FROM vw_high_risk_wallets FETCH FIRST 10 ROWS ONLY"
    if any(k in q for k in ("agent", "district", "cash", "cashout", "limit")) or (
        any(city in q for city in ("kigali", "musanze"))
        and any(ctx in q for ctx in ("fraud", "txn", "transaction", "volume", "risk", "momo"))
    ):
        return "SELECT * FROM vw_agent_cashout_analytics ORDER BY district, district_volume_rank"
    if "dispute" in q or "complaint" in q:
        return "SELECT * FROM vw_dispute_operations_board ORDER BY dispute_id"
    if any(k in q for k in ("hour", "trend", "spike", "volume", "fraud", "loss", "step")):
        return "SELECT * FROM vw_hourly_fraud_trends ORDER BY fraud_txns DESC FETCH FIRST 10 ROWS ONLY"
    return "UNSUPPORTED"


def generate_sql(question: str) -> tuple[str, str]:
    try:
        resp = requests.post(
            "http://localhost:11434/api/generate",
            json={
                "model": "qwen2.5-coder:3b",
                "prompt": f"{SCHEMA_PROMPT}\n\nQuestion: {question}\nSQL:",
                "stream": False,
            },
            timeout=8,
        )
        if resp.status_code == 200:
            raw_sql = resp.json().get("response", "").strip()
            raw_sql = raw_sql.replace("```sql", "").replace("```", "").strip().rstrip(";")
            return raw_sql, "Ollama (qwen2.5-coder:3b)"
    except Exception:
        pass
    return fallback_nl_to_sql(question), "Built-in Semantic Router"


def validate_read_only_sql(sql: str) -> None:
    cleaned = sql.strip()
    if ";" in cleaned:
        raise ValueError("Blocked: Multiple SQL statements or semicolons are not permitted.")
    if not cleaned.upper().startswith("SELECT"):
        raise ValueError("Blocked: Only SELECT queries are allowed.")
    if FORBIDDEN_KEYWORDS.search(cleaned):
        raise ValueError("Blocked: Mutating or administrative SQL keyword detected.")

    referenced_tables = re.findall(r"\b(?:FROM|JOIN)\s+([a-zA-Z0-9_]+)", cleaned, re.IGNORECASE)
    if not referenced_tables:
        raise ValueError("Blocked: Query must select from an approved VW_* view.")
    for tbl in referenced_tables:
        if tbl.lower() not in ALLOWED_VIEWS:
            raise ValueError(f"Blocked: Access to '{tbl}' denied. Only approved VW_* views are accessible.")


def summarize_from_rows(cols: list[str], rows: list[tuple], source_view: str) -> str:
    if not rows:
        return f"AI Answer (Source: {source_view}): No matching records were found in this view."

    records = [dict(zip([c.upper() for c in cols], r)) for r in rows]
    top = records[0]
    v = source_view.upper()

    if v == "VW_TXN_TYPE_RISK_SUMMARY":
        second = records[1] if len(records) > 1 else None
        msg = (
            f"AI Answer (Source: {source_view}): {top['TXN_TYPE']} transactions have the highest fraud loss at "
            f"{float(top['CONFIRMED_FRAUD_AMOUNT']):,.2f} across {int(top['CONFIRMED_FRAUD_TXNS']):,} confirmed fraud cases "
            f"({top['PCT_OF_TOTAL_FRAUD_LOSS']}% of total fraud losses, {top['FRAUD_RATE_PCT']}% fraud rate)"
        )
        if second:
            msg += (
                f", followed by {second['TXN_TYPE']} with {float(second['CONFIRMED_FRAUD_AMOUNT']):,.2f} "
                f"across {int(second['CONFIRMED_FRAUD_TXNS']):,} cases."
            )
        return msg + "."

    if v == "VW_HIGH_RISK_WALLETS":
        return (
            f"AI Answer (Source: {source_view}): Found {len(records)} high-risk wallet(s). "
            f"The highest-risk account is {top['ACCOUNT_CODE']} ({top['HOLDER_NAME']}), currently {top['WALLET_STATUS']} "
            f"with a risk score of {top['DYNAMIC_RISK_SCORE']}, {top['OPEN_ALERTS']} open alert(s), "
            f"and total outflow of {float(top['TOTAL_OUTFLOW']):,.2f} (Reason: {top['FREEZE_REASON'] or 'Under monitoring'})."
        )

    if v == "VW_AGENT_CASHOUT_ANALYTICS":
        return (
            f"AI Answer (Source: {source_view}): Across {len(records)} agent record(s), "
            f"{top['AGENT_NAME']} ({top['AGENT_CODE']}) in {top['DISTRICT']} ranks #{top['DISTRICT_VOLUME_RANK']} in its district "
            f"with {int(top['TOTAL_CASHOUT_TXNS']):,} cash-out transactions totaling {float(top['TOTAL_CASHOUT_VOLUME']):,.2f} "
            f"and {int(top['FRAUD_CASHOUT_TXNS']):,} flagged fraud cash-outs."
        )

    if v == "VW_HOURLY_FRAUD_TRENDS":
        return (
            f"AI Answer (Source: {source_view}): Peak fraud activity occurred at hour step {top['STEP_HOUR']}, "
            f"recording {int(top['FRAUD_TXNS']):,} confirmed fraud transactions worth {float(top['FRAUD_VOLUME']):,.2f} "
            f"({top['FRAUD_RATE_PCT']}% fraud rate)."
        )

    if v == "VW_COMPLIANCE_AUDIT_TRAIL":
        return (
            f"AI Answer (Source: {source_view}): Found {len(records)} compliance audit entry(ies). "
            f"Record #{top['AUDIT_ID']} was a {top['ACTION_TYPE']} action on {top['TARGET_TABLE']} "
            f"performed by {top['STAFF_FULL_NAME']} ({top['STAFF_ROLE']}) — '{top['JUSTIFICATION']}'."
        )

    if v == "VW_DISPUTE_OPERATIONS_BOARD":
        return (
            f"AI Answer (Source: {source_view}): Found {len(records)} customer dispute(s). "
            f"Dispute #{top['DISPUTE_ID']} ({top['PRIORITY']} priority, status: {top['DISPUTE_STATUS']}) was logged for "
            f"{top['CUSTOMER_NAME']} ({top['WALLET_ACCOUNT']}) regarding a {top['TXN_TYPE']} of {float(top['DISPUTED_AMOUNT']):,.2f}."
        )

    highlights = ", ".join(f"{k.lower().replace('_', ' ')} is {val}" for k, val in list(top.items())[:4])
    return f"AI Answer (Source: {source_view}): Based on {len(records)} returned row(s), {highlights}."


def run_query(cursor, question: str):
    print(f"\n[Question] {question}")
    sql, engine = generate_sql(question)
    print(f"[Engine]   {engine}")

    if sql.strip().upper().startswith("UNSUPPORTED"):
        print("AI Answer: I do not have that data. I can only answer questions using the authorized read-only MoMo-Guard views (VW_*).")
        return

    print(f"[SQL]      {sql}")
    validate_read_only_sql(sql)
    match = re.search(r"\bFROM\s+([a-zA-Z0-9_]+)", sql, re.IGNORECASE)
    source_view = match.group(1).upper() if match else "VW_UNKNOWN"
    print(f"[Source]   {source_view}")

    cursor.execute(sql)
    cols = [d[0] for d in cursor.description]
    rows = cursor.fetchall()

    print(" | ".join(cols))
    print("-" * 80)
    for row in rows[:10]:
        print(" | ".join(str(v) for v in row))
    print(summarize_from_rows(cols, rows, source_view))


if __name__ == "__main__":
    conn = oracledb.connect(user="momo_ai_ro", password="MomoRead2026", dsn="localhost:1521/XEPDB1")
    cur = conn.cursor()

    print("============================================================")
    print("  MOMO-GUARD READ-ONLY AI FRAUD & COMPLIANCE ASSISTANT")
    print("============================================================")

    if "--demo" in sys.argv:
        demo_questions = [
            "Which transaction channels have the highest fraud loss?",
            "Show the top high-risk wallets and their freeze reasons.",
            "Show the compliance audit log of wallet overrides and staff actions.",
        ]
        for q in demo_questions:
            run_query(cur, q)

        print("\n[Security Test] Attempting unauthorized DELETE query...")
        try:
            validate_read_only_sql("DELETE FROM compliance_audit_log")
        except ValueError as e:
            print(f"[Guardrail Passed] {e}")
    else:
        print("Type a question in plain English (or 'exit' to quit):")
        while True:
            user_q = input("\nAsk MoMo-Guard > ").strip()
            if not user_q or user_q.lower() in {"exit", "quit"}:
                break
            try:
                run_query(cur, user_q)
            except ValueError as e:
                print(f"[Security Guardrail] {e}")

    cur.close()
    conn.close()
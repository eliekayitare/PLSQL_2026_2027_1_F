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
Rules: Return ONLY the SQL query without markdown fences or semicolons. Always limit large outputs with FETCH FIRST 10 ROWS ONLY."""


def fallback_nl_to_sql(question: str) -> str:
    q = question.lower()
    if "audit" in q or "override" in q or "compliance" in q or "officer" in q:
        return "SELECT audit_id, action_type, target_table, old_value, new_value, staff_full_name, staff_role, justification FROM vw_compliance_audit_trail ORDER BY audit_id"
    if "channel" in q or "type" in q or "transfer" in q:
        return "SELECT * FROM vw_txn_type_risk_summary ORDER BY fraud_loss_rank"
    if "wallet" in q or "frozen" in q or "risk" in q:
        return "SELECT risk_rank, account_code, wallet_status, total_outflow, open_alerts, dynamic_risk_score, freeze_reason FROM vw_high_risk_wallets FETCH FIRST 10 ROWS ONLY"
    if "agent" in q or "kigali" in q or "musanze" in q or "cash" in q:
        return "SELECT * FROM vw_agent_cashout_analytics ORDER BY district, district_volume_rank"
    if "dispute" in q or "complaint" in q:
        return "SELECT * FROM vw_dispute_operations_board ORDER BY dispute_id"
    return "SELECT * FROM vw_hourly_fraud_trends ORDER BY fraud_txns DESC FETCH FIRST 10 ROWS ONLY"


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


def summarize_from_rows(cols: list[str], rows: list[tuple]) -> str:
    if not rows:
        return "AI Answer: No matching records were found in the approved MoMo-Guard views."
    top = dict(zip(cols, rows[0]))
    highlights = ", ".join(f"{k}={v}" for k, v in list(top.items())[:5])
    return f"AI Answer (Grounded in {len(rows)} view row(s)): Top record -> {highlights}."


def run_query(cursor, question: str):
    print(f"\n[Question] {question}")
    sql, engine = generate_sql(question)
    print(f"[Engine]   {engine}")
    print(f"[SQL]      {sql}")

    validate_read_only_sql(sql)
    cursor.execute(sql)
    cols = [d[0] for d in cursor.description]
    rows = cursor.fetchall()

    print(" | ".join(cols))
    print("-" * 80)
    for row in rows[:10]:
        print(" | ".join(str(v) for v in row))
    print(summarize_from_rows(cols, rows))


if __name__ == "__main__":
    conn = oracledb.connect(user="momo_guard", password="Momoguard2026", dsn="localhost:1521/XEPDB1")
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
import os
import re
import json
import datetime
import urllib.request
import pandas as pd
import oracledb

ORACLE_DSN = os.getenv("ORACLE_DSN", "localhost:1521/XEPDB1")
ADMIN_USER = "RHF_MSTS_ADMIN"
ADMIN_PASS = "RwandaHealth2026#"
AI_USER    = "RHF_AI_READONLY"
AI_PASS    = "AiReadOnly2026#"


def get_admin_conn():
    return oracledb.connect(user=ADMIN_USER, password=ADMIN_PASS, dsn=ORACLE_DSN)


def get_ai_conn():
    return oracledb.connect(user=AI_USER, password=AI_PASS, dsn=ORACLE_DSN)


def format_oracle_error(err: Exception) -> str:
    msg = str(err)
    match = re.search(r"(ORA-20\d{3}:[^\n]+)", msg)
    if match:
        return match.group(1).strip()
    return msg.splitlines()[0]


def fetch_df(sql: str, params: dict | None = None, use_ai: bool = False) -> pd.DataFrame:
    conn = get_ai_conn() if use_ai else get_admin_conn()
    try:
        return pd.read_sql(sql, conn, params=params)
    finally:
        conn.close()


def call_create_consultation(
    app_user: str,
    patient_id: int,
    facility_id: int,
    triage_priority: str,
    wait_mins: int,
    temp_c: float,
    systolic_bp: int,
    diastolic_bp: int,
    hr_bpm: int,
    diagnosis_code: str,
    clinical_notes: str,
    prescribed_plan: str,
    finalize_now: bool,
) -> int:
    conn = get_admin_conn()
    try:
        with conn.cursor() as cur:
            out_id = cur.var(oracledb.NUMBER)
            cur.callproc(
                "pkg_clinical.create_consultation",
                [
                    app_user,
                    int(patient_id),
                    int(facility_id),
                    datetime.datetime.now(),
                    triage_priority,
                    int(wait_mins),
                    float(temp_c),
                    int(systolic_bp),
                    int(diastolic_bp),
                    int(hr_bpm),
                    diagnosis_code,
                    clinical_notes,
                    prescribed_plan,
                    out_id,
                ],
            )
            cons_id = int(out_id.getvalue())
            if finalize_now:
                cur.callproc(
                    "pkg_clinical.finalize_consultation",
                    [app_user, cons_id, diagnosis_code, prescribed_plan],
                )
            conn.commit()
            return cons_id
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def call_dispense_medicine(
    app_user: str,
    consultation_id: int,
    facility_id: int,
    medicine_id: int,
    quantity: int,
) -> int:
    conn = get_admin_conn()
    try:
        with conn.cursor() as cur:
            out_id = cur.var(oracledb.NUMBER)
            cur.callproc(
                "pkg_pharmacy.dispense_medicine",
                [
                    app_user,
                    int(consultation_id),
                    int(facility_id),
                    int(medicine_id),
                    int(quantity),
                    out_id,
                ],
            )
            conn.commit()
            return int(out_id.getvalue())
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


def call_approve_requisition(
    app_user: str,
    requisition_id: int,
    remarks: str,
) -> None:
    conn = get_admin_conn()
    try:
        with conn.cursor() as cur:
            cur.callproc(
                "pkg_pharmacy.approve_stock_requisition",
                [app_user, int(requisition_id), remarks],
            )
            conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


VIEW_SCHEMA_CONTEXT = """
You are a read-only Oracle SQL assistant for Rwanda National Health Facility & Medical Supply Tracking System (RHF-MSTS).
You may ONLY query these 6 views in schema RHF_MSTS_ADMIN using Oracle SELECT syntax (FETCH FIRST N ROWS ONLY):
1. RHF_MSTS_ADMIN.VW_FACILITY_COVERAGE_BY_DISTRICT (PROVINCE_NAME, DISTRICT_ID, DISTRICT_NAME, TOTAL_POPULATION, HOSPITAL_ACCESS_60M_PCT, PHC_ACCESS_60M_PCT, IS_RURAL_PRIORITY, TOTAL_FACILITIES, HOSPITAL_COUNT, HEALTH_CENTER_COUNT, CLINIC_COUNT, PHARMACY_COUNT)
2. RHF_MSTS_ADMIN.VW_CLINICAL_TRIAGE_PERFORMANCE (FACILITY_ID, FACILITY_NAME, FACILITY_TYPE, DISTRICT_NAME, TRIAGE_PRIORITY, TOTAL_CONSULTATIONS, AVG_WAIT_MINUTES, MAX_WAIT_MINUTES, FINALIZED_COUNT)
3. RHF_MSTS_ADMIN.VW_PHARMACY_STOCK_HEALTH (INVENTORY_ID, FACILITY_ID, FACILITY_NAME, FACILITY_TYPE, DISTRICT_NAME, CATEGORY_NAME, MEDICINE_ID, DRUG_CODE, GENERIC_NAME, UNIT_OF_MEASURE, QUANTITY_ON_HAND, REORDER_THRESHOLD, STOCK_STATUS, STOCK_VALUE_RWF)
4. RHF_MSTS_ADMIN.VW_MONTHLY_MEDICINE_DEMAND (DISPENSATION_MONTH, CATEGORY_NAME, MEDICINE_ID, DRUG_CODE, GENERIC_NAME, DISPENSATION_TRANSACTIONS, TOTAL_UNITS_DISPENSED, TOTAL_DISPENSED_VALUE_RWF)
5. RHF_MSTS_ADMIN.VW_SHORTAGE_FORECAST_RISK (PREDICTION_ID, FACILITY_ID, FACILITY_NAME, MEDICINE_ID, DRUG_CODE, GENERIC_NAME, TARGET_MONTH, MODEL_NAME, PREDICTED_DEMAND, MODEL_MAE, CURRENT_STOCK_ON_HAND, PROJECTED_NET_BALANCE, SHORTAGE_RISK_FLAG)
6. RHF_MSTS_ADMIN.VW_SYSTEM_ALERTS_SUMMARY (ALERT_ID, FACILITY_NAME, MEDICINE_OR_AREA, ALERT_TYPE, SEVERITY, ALERT_MESSAGE, IS_RESOLVED, CREATED_AT)

Rules:
- Output ONLY a single valid Oracle SELECT statement (no markdown, no explanation, no semicolon).
- If the question cannot be answered from these 6 views, output exactly: OUT_OF_SCOPE
"""


def _generate_sql_with_llm(question: str) -> str | None:
    prompt = f"{VIEW_SCHEMA_CONTEXT}\n\nUser Question: {question}\nSQL:"
    try:
        req = urllib.request.Request(
            "http://localhost:11434/api/generate",
            data=json.dumps({"model": os.getenv("OLLAMA_MODEL", "llama3.2"), "prompt": prompt, "stream": False}).encode(),
            headers={"Content-Type": "application/json"},
        )
        with urllib.request.urlopen(req, timeout=4) as resp:
            sql = json.loads(resp.read().decode()).get("response", "").strip()
            if sql:
                return sql
    except Exception:
        pass

    api_key = os.getenv("GEMINI_API_KEY")
    if api_key:
        try:
            url = f"https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key={api_key}"
            body = {"contents": [{"parts": [{"text": prompt}]}]}
            req = urllib.request.Request(url, data=json.dumps(body).encode(), headers={"Content-Type": "application/json"})
            with urllib.request.urlopen(req, timeout=8) as resp:
                data = json.loads(resp.read().decode())
                return data["candidates"][0]["content"]["parts"][0]["text"].strip()
        except Exception:
            pass
    return None


def _fallback_sql_router(question: str) -> str:
    q = question.lower()
    if any(w in q for w in ["wait", "triage", "emergency", "urgent", "routine", "consultation", "visit", "finalized"]):
        return """
            SELECT triage_priority, SUM(total_consultations) AS total_visits,
                   ROUND(AVG(avg_wait_minutes), 1) AS avg_wait_mins,
                   MAX(max_wait_minutes) AS peak_wait_mins,
                   SUM(finalized_count) AS finalized_visits
              FROM RHF_MSTS_ADMIN.vw_clinical_triage_performance
             GROUP BY triage_priority
             ORDER BY avg_wait_mins DESC
        """
    if any(w in q for w in ["forecast", "predict", "next month", "shortage risk", "mae", "regression", "moving average"]):
        return """
            SELECT facility_name, generic_name, target_month, model_name,
                   predicted_demand, current_stock_on_hand, projected_net_balance, shortage_risk_flag
              FROM RHF_MSTS_ADMIN.vw_shortage_forecast_risk
             ORDER BY projected_net_balance ASC
        """
    if any(w in q for w in ["dispens", "monthly", "consumption", "usage", "trend", "cost", "value", "medicine", "drug", "antimalarial", "antibiotic"]):
        return """
            SELECT category_name, generic_name,
                   SUM(total_units_dispensed) AS total_units_dispensed,
                   SUM(total_dispensed_value_rwf) AS total_value_rwf
              FROM RHF_MSTS_ADMIN.vw_monthly_medicine_demand
             GROUP BY category_name, generic_name
             ORDER BY total_units_dispensed DESC
             FETCH FIRST 10 ROWS ONLY
        """
    if any(w in q for w in ["low", "stock", "inventory", "reorder", "shelf", "threshold", "out of stock", "supply"]):
        return """
            SELECT facility_name, district_name, category_name, generic_name,
                   quantity_on_hand, reorder_threshold, stock_status
              FROM RHF_MSTS_ADMIN.vw_pharmacy_stock_health
             ORDER BY quantity_on_hand ASC
             FETCH FIRST 10 ROWS ONLY
        """
    if any(w in q for w in ["alert", "warning", "critical", "surge", "unresolved"]):
        return """
            SELECT facility_name, medicine_or_area, alert_type, severity, alert_message, is_resolved
              FROM RHF_MSTS_ADMIN.vw_system_alerts_summary
             ORDER BY created_at DESC
             FETCH FIRST 10 ROWS ONLY
        """
    if any(w in q for w in ["province", "district", "facilit", "hospital", "clinic", "health center", "access", "rural", "population", "60"]):
        return """
            SELECT province_name, COUNT(*) AS districts,
                   SUM(total_facilities) AS total_facilities,
                   SUM(hospital_count) AS hospitals,
                   SUM(health_center_count) AS health_centers,
                   ROUND(AVG(hospital_access_60m_pct), 1) AS avg_hosp_access_60m_pct
              FROM RHF_MSTS_ADMIN.vw_facility_coverage_by_district
             GROUP BY province_name
             ORDER BY total_facilities DESC
        """
    return "OUT_OF_SCOPE"


def ask_system_readonly(question: str) -> tuple[str | None, pd.DataFrame | None, str]:
    sql = _generate_sql_with_llm(question) or _fallback_sql_router(question)
    sql = re.sub(r"^```sql\s*|\s*```$", "", sql, flags=re.IGNORECASE).strip().rstrip(";")

    if sql == "OUT_OF_SCOPE" or not sql.upper().startswith("SELECT"):
        return None, None, "Data Unavailable / Out of Scope: That question cannot be answered from the RHF-MSTS read-only analytical views. No data was fabricated."

    if re.search(r"\b(INSERT|UPDATE|DELETE|DROP|ALTER|TRUNCATE|MERGE|GRANT|REVOKE)\b", sql, re.IGNORECASE):
        return None, None, "Security Block: Only read-only SELECT queries are permitted."

    try:
        df = fetch_df(sql, use_ai=True)
        if df.empty:
            return sql, df, "Query executed cleanly on RHF_AI_READONLY views, but 0 matching records were found."
        return sql, df, f"Verified Database Answer ({len(df)} rows returned via RHF_AI_READONLY):"
    except Exception as e:
        return sql, None, f"Read-Only Query Error: {format_oracle_error(e)}"
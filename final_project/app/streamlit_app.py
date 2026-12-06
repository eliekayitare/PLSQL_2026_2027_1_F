import os
import re
import requests
import pandas as pd
import oracledb
import streamlit as st

# =====================================================================
# CONFIGURATION (Environment variables override defaults for deployment)
# =====================================================================
DB_DSN        = os.getenv("ORA_DSN", "localhost:1521/XEPDB1")
DB_APP_USER   = os.getenv("ORA_APP_USER", "climate_dev")
DB_APP_PASS   = os.getenv("ORA_APP_PASS", "climate_dev") # Set your CLIMATE_DEV password
DB_AI_USER    = os.getenv("ORA_AI_USER", "ai_reader")
DB_AI_PASS    = os.getenv("ORA_AI_PASS", "AiRead_28750#")
OLLAMA_URL    = os.getenv("OLLAMA_URL", "http://localhost:11434/api/generate")
OLLAMA_MODEL  = os.getenv("OLLAMA_MODEL", "qwen2.5-coder:3b")

# Map the 3 assignment roles to your APP_USERS IDs (adjust IDs if needed)
USERS = {
    "System Administrator (User #1 — ADMIN)": {"id": 1, "role": "ADMIN"},
    "Lead Agronomist (User #2 — AGRONOMIST)": {"id": 2, "role": "AGRONOMIST"},
    "Field Agent (User #3 — FIELD_AGENT)":    {"id": 3, "role": "FIELD_AGENT"},
}

SCHEMA_PROMPT = """You are an Oracle 21c SQL assistant for the Rwanda Coffee & Tea Climate Advisor.
Output ONLY a single valid Oracle SELECT query (no markdown fences, no explanation, no trailing semicolon).

Available read-only views and their EXACT columns:
- ai_sites(site_code, site_name, cooperative_name, district_name, crop_name, latitude, longitude)
- ai_weather_recent(site_code, site_name, crop_name, weather_date, temp_max, temp_min, rain_mm, et0_mm)
- ai_alerts(alert_id, site_code, site_name, crop_name, alert_source, severity, status, reading_value, detail, created_at)
- ai_advisories(advisory_id, site_code, site_name, crop_name, status, message_text, approved_at)
- ai_forecasts(site_code, target_date, variable, method, predicted_value, best_method)
- ai_annual_summary(site_code, site_name, crop_name, yr, avg_temp_max, total_rain_mm, rainy_days)
- ai_heat_days(site_code, site_name, crop_name, yr, heat_days)
- ai_best_method(variable, method, mean_abs_error)

CRITICAL RULES:
1. ai_forecasts ONLY has: site_code, target_date, variable, method, predicted_value, best_method.
2. In ai_forecasts, variable is ONLY 'RAIN_MM' or 'TEMP_MAX', and best_method is ONLY 'YES' or 'no'.
3. To filter ai_forecasts by district_name or crop_name, JOIN ai_forecasts f JOIN ai_sites s ON s.site_code = f.site_code.
4. Use FETCH FIRST 10 ROWS ONLY when returning lists.
5. Never reference tables outside the list above.
"""

FORBIDDEN_KEYWORDS = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|EXEC|EXECUTE|CALL)\b",
    re.IGNORECASE,
)

# =====================================================================
# PAGE CONFIG & DARK CONTRASTING STYLING
# =====================================================================
st.set_page_config(
    page_title="Rwanda Coffee & Tea Climate Advisor",
    page_icon="🌱",
    layout="wide",
)

st.markdown("""
<style>
    .stApp {
        background-color: #0b1120;
        color: #f1f5f9;
    }
    .hero-banner {
        background: linear-gradient(90deg, #1e3a8a 0%, #065f46 100%);
        padding: 1.25rem 1.5rem;
        border-radius: 12px;
        margin-bottom: 1.2rem;
        border: 1px solid #1e40af;
    }
    .hero-banner h2 {
        margin: 0;
        color: #ffffff;
        font-size: 1.5rem;
    }
    .hero-banner p {
        margin: 0.25rem 0 0 0;
        color: #cbd5e1;
        font-size: 0.92rem;
    }
    .role-card {
        background-color: #111827;
        border: 1px solid #1f2937;
        border-radius: 12px;
        padding: 1rem;
        margin-bottom: 0.75rem;
        min-height: 115px;
    }
    .role-card-active {
        border: 1px solid #10b981;
        box-shadow: 0 0 12px rgba(16, 185, 129, 0.15);
    }
    .badge {
        display: inline-block;
        padding: 0.25rem 0.75rem;
        border-radius: 999px;
        font-weight: 700;
        font-size: 0.8rem;
        margin-bottom: 0.4rem;
    }
    .badge-all   { background-color: #2563eb; color: #ffffff; }
    .badge-admin { background-color: #d97706; color: #ffffff; }
    .badge-agro  { background-color: #7c3aed; color: #ffffff; }
    .badge-agent { background-color: #059669; color: #ffffff; }
    .role-hint-ok  { color: #34d399; font-size: 0.82rem; font-weight: 600; }
    .role-hint-no  { color: #94a3b8; font-size: 0.82rem; }
    div.stButton > button {
        width: 100%;
        background-color: #1e293b;
        color: #f8fafc;
        border: 1px solid #334155;
        border-radius: 8px;
        padding: 0.55rem 0.75rem;
        font-weight: 600;
        text-align: left;
        transition: all 0.15s ease;
    }
    div.stButton > button:hover {
        background-color: #334155;
        border-color: #10b981;
        color: #ffffff;
    }
</style>
""", unsafe_allow_html=True)

# =====================================================================
# DATABASE HELPERS
# =====================================================================
def query_df(sql: str, params: dict = None, use_ai_reader: bool = False) -> pd.DataFrame:
    user = DB_AI_USER if use_ai_reader else DB_APP_USER
    pwd  = DB_AI_PASS if use_ai_reader else DB_APP_PASS
    with oracledb.connect(user=user, password=pwd, dsn=DB_DSN) as conn:
        with conn.cursor() as cur:
            cur.execute(sql, params or {})
            cols = [d[0] for d in cur.description]
            rows = cur.fetchall()
            return pd.DataFrame(rows, columns=cols)

def call_proc(plsql_block: str, params: dict = None):
    with oracledb.connect(user=DB_APP_USER, password=DB_APP_PASS, dsn=DB_DSN) as conn:
        with conn.cursor() as cur:
            cur.execute(plsql_block, params or {})
        conn.commit()

def clean_ora_error(err: Exception) -> str:
    msg = str(err)
    first_line = msg.splitlines()[0]
    return f"Database refused action: {first_line}"

def generate_ai_sql(question: str) -> str:
    resp = requests.post(
        OLLAMA_URL,
        json={
            "model": OLLAMA_MODEL,
            "prompt": f"{SCHEMA_PROMPT}\nQuestion: {question}\nSQL:",
            "stream": False,
        },
        timeout=90,
    )
    resp.raise_for_status()
    raw = resp.json()["response"]
    sql = re.sub(r"```sql|```|;", "", raw).strip()
    if not sql.upper().startswith(("SELECT", "WITH")):
        raise ValueError(f"Blocked non-SELECT output: {sql}")
    if FORBIDDEN_KEYWORDS.search(sql) or "--" in sql:
        raise ValueError(f"Blocked unsafe SQL keyword in: {sql}")
    return sql

# =====================================================================
# HEADER BANNER
# =====================================================================
st.markdown("""
<div class="hero-banner">
  <h2>🌱 Rwanda Coffee & Tea Climate Advisor — Interactive Control & AI Desk</h2>
  <p>Oracle 21c PL/SQL Role-Enforced Operations + Read-Only Local Ollama Text-to-SQL Assistant</p>
</div>
""", unsafe_allow_html=True)

# =====================================================================
# STEP 1: WHO ARE YOU?
# =====================================================================
st.markdown("### 1 · Who are you?")
selected_label = st.selectbox(
    "Select active user session (enforced inside Oracle PL/SQL via pkg_security):",
    list(USERS.keys()),
    label_visibility="collapsed",
)
current_user = USERS[selected_label]
uid  = current_user["id"]
role = current_user["role"]

# =====================================================================
# STEP 2: WHAT DO YOU WANT TO DO? (4-Column Role Matrix)
# =====================================================================
st.markdown("### 2 · What do you want to do?")

if "action_output" not in st.session_state:
    st.session_state.action_output = None

col_all, col_admin, col_agro, col_agent = st.columns(4)

# --- COLUMN 1: FOR EVERYONE ---
with col_all:
    st.markdown("""
    <div class="role-card role-card-active">
      <span class="badge badge-all">For everyone</span><br/>
      <span class="role-hint-ok">✓ your read-only views</span>
    </div>
    """, unsafe_allow_html=True)

    if st.button("📊 Site Climate Summary"):
        try:
            df = query_df("SELECT * FROM v_site_year_summary ORDER BY yr DESC, total_rain_mm DESC FETCH FIRST 15 ROWS ONLY")
            st.session_state.action_output = ("df", "Annual Site Climate Summary (2020–2025)", df)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

    if st.button("🚨 Open Alerts Queue"):
        try:
            df = query_df("""
                SELECT a.alert_id, s.site_code, s.site_name, a.alert_source, a.severity, a.status, a.reading_value, a.detail
                FROM alerts a JOIN sites s ON s.site_id = a.site_id
                WHERE a.status <> 'RESOLVED'
                ORDER BY a.alert_id DESC FETCH FIRST 15 ROWS ONLY
            """)
            st.session_state.action_output = ("df", "Active Unresolved Alerts", df)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

    if st.button("🌦️ Next-Week Forecast"):
        try:
            df = query_df("SELECT * FROM v_forecast_next_week WHERE best_method = 'YES' ORDER BY variable, predicted_value DESC")
            st.session_state.action_output = ("df", "Winning Forecast Model Predictions (Next Week)", df)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

    if st.button("📜 Audit Log History"):
        try:
            df = query_df("SELECT * FROM v_audit_log FETCH FIRST 15 ROWS ONLY")
            st.session_state.action_output = ("df", "Immutable Trigger Audit Trail (v_audit_log)", df)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

# --- COLUMN 2: SYSTEM ADMIN ---
with col_admin:
    is_admin = (role == "ADMIN")
    st.markdown(f"""
    <div class="role-card {'role-card-active' if is_admin else ''}">
      <span class="badge badge-admin">System Admin</span><br/>
      <span class="{'role-hint-ok' if is_admin else 'role-hint-no'}">
        {'✓ your tools' if is_admin else '🔒 not your role - try it, the database will refuse'}
      </span>
    </div>
    """, unsafe_allow_html=True)

    if st.button("🔮 Run Weekly Forecast"):
        try:
            call_proc("BEGIN pkg_forecast.run_forecast(:p_uid); END;", {"p_uid": uid})
            st.session_state.action_output = ("ok", f"Forecast executed successfully by User #{uid} ({role}).", None)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

    if st.button("⏱️ Escalate Overdue Tasks"):
        try:
            call_proc("BEGIN pkg_alert_flow.escalate_overdue(:p_uid); END;", {"p_uid": uid})
            st.session_state.action_output = ("ok", f"Overdue task escalation checked by User #{uid} ({role}).", None)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

    if st.button("🧹 Quarantine & Load Report"):
        try:
            df = query_df("SELECT reason_code, COUNT(*) AS rejected_count FROM rejected_rows GROUP BY reason_code ORDER BY rejected_count DESC")
            st.session_state.action_output = ("df", "ETL Dirty-Data Quarantine Breakdown", df)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

# --- COLUMN 3: AGRONOMIST ---
with col_agro:
    is_agro = (role == "AGRONOMIST")
    st.markdown(f"""
    <div class="role-card {'role-card-active' if is_agro else ''}">
      <span class="badge badge-agro">Agronomist</span><br/>
      <span class="{'role-hint-ok' if is_agro else 'role-hint-no'}">
        {'✓ your tools' if is_agro else '🔒 not your role - try it, the database will refuse'}
      </span>
    </div>
    """, unsafe_allow_html=True)

    target_alert_agro = st.number_input("Alert ID (Agronomist)", min_value=1, value=1, step=1, key="agro_aid")

    if st.button("📢 Publish Crop Advisory"):
        try:
            call_proc("""
                DECLARE
                  v_id NUMBER;
                BEGIN
                  pkg_advice.create_advisory(:p_uid, :p_aid, 'Apply shade mulch and monitor soil moisture immediately.');
                  SELECT MAX(advisory_id) INTO v_id FROM advisories WHERE alert_id = :p_aid;
                  pkg_advice.approve_advisory(:p_uid, v_id);
                  pkg_advice.publish_advisory(:p_uid, v_id);
                END;
            """, {"p_uid": uid, "p_aid": int(target_alert_agro)})
            st.session_state.action_output = ("ok", f"Advisory created, approved & PUBLISHED for Alert #{target_alert_agro} by User #{uid}.", None)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

    if st.button("✅ Resolve Alert & Close Tasks"):
        try:
            call_proc("BEGIN pkg_alert_flow.resolve_alert(:p_uid, :p_aid); END;", {"p_uid": uid, "p_aid": int(target_alert_agro)})
            st.session_state.action_output = ("ok", f"Alert #{target_alert_agro} RESOLVED and phone tasks closed by User #{uid}.", None)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

# --- COLUMN 4: FIELD AGENT ---
with col_agent:
    is_agent = (role == "FIELD_AGENT")
    st.markdown(f"""
    <div class="role-card {'role-card-active' if is_agent else ''}">
      <span class="badge badge-agent">Field Agent</span><br/>
      <span class="{'role-hint-ok' if is_agent else 'role-hint-no'}">
        {'✓ your tools' if is_agent else '🔒 not your role - try it, the database will refuse'}
      </span>
    </div>
    """, unsafe_allow_html=True)

    target_alert_agent = st.number_input("Alert ID (Field Agent)", min_value=1, value=1, step=1, key="agent_aid")

    if st.button("📞 Acknowledge Alert"):
        try:
            call_proc("BEGIN pkg_alert_flow.acknowledge_alert(:p_uid, :p_aid); END;", {"p_uid": uid, "p_aid": int(target_alert_agent)})
            st.session_state.action_output = ("ok", f"Alert #{target_alert_agent} ACKNOWLEDGED by User #{uid} ({role}).", None)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

    if st.button("📋 Log Cooperative Call Note"):
        try:
            call_proc("BEGIN pkg_alert_flow.record_action(:p_uid, :p_aid, 'Called cooperative agronomist lead to confirm field readiness.'); END;",
                      {"p_uid": uid, "p_aid": int(target_alert_agent)})
            st.session_state.action_output = ("ok", f"Field call action logged on Alert #{target_alert_agent} by User #{uid}.", None)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

# Render action output panel
if st.session_state.action_output:
    kind, title, payload = st.session_state.action_output
    st.markdown("---")
    if kind == "err":
        st.error(f"🚫 {title}")
    elif kind == "ok":
        st.success(f"✅ {title}")
    elif kind == "df":
        st.subheader(title)
        st.dataframe(payload, use_container_width=True, hide_index=True)

# =====================================================================
# STEP 3: ASK-YOUR-SYSTEM AI CHATBOT (Read-Only AI_READER + Ollama)
# =====================================================================
st.markdown("---")
st.markdown("### 3 · Ask Your System (Plain-Text AI Assistant)")
st.caption("Queries run strictly through the read-only `AI_READER` Oracle user (`SELECT`-only synonyms) powered by local Ollama.")

if "chat_history" not in st.session_state:
    st.session_state.chat_history = [
        {
            "role": "assistant",
            "content": "Ask me anything about Rwanda coffee & tea sites, 2020–2025 weather trends, open alerts, published advisories, or next-week forecasts!",
            "sql": None,
            "df": None,
        }
    ]

for msg in st.session_state.chat_history:
    with st.chat_message(msg["role"]):
        st.write(msg["content"])
        if msg.get("sql"):
            with st.expander("View Generated Read-Only Oracle SQL"):
                st.code(msg["sql"], language="sql")
        if msg.get("df") is not None:
            st.dataframe(msg["df"], use_container_width=True, hide_index=True)

prompt = st.chat_input("e.g., Which coffee sites have the highest predicted temperature next week?")
if prompt:
    st.session_state.chat_history.append({"role": "user", "content": prompt})
    with st.chat_message("user"):
        st.write(prompt)

    with st.chat_message("assistant"):
        with st.spinner("Translating question to Oracle SQL and querying AI_READER..."):
            try:
                generated_sql = generate_ai_sql(prompt)
                result_df = query_df(generated_sql, use_ai_reader=True)
                reply = f"Found **{len(result_df)}** row(s) from the read-only `AI_READER` schema:"
                st.write(reply)
                with st.expander("View Generated Read-Only Oracle SQL", expanded=True):
                    st.code(generated_sql, language="sql")
                st.dataframe(result_df, use_container_width=True, hide_index=True)
                st.session_state.chat_history.append({
                    "role": "assistant",
                    "content": reply,
                    "sql": generated_sql,
                    "df": result_df,
                })
            except Exception as exc:
                err_msg = f"Could not complete AI query: {exc}"
                st.error(err_msg)
                st.session_state.chat_history.append({
                    "role": "assistant",
                    "content": err_msg,
                    "sql": None,
                    "df": None,
                })
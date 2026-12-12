import json
import os
import re
import time
import urllib.error
import urllib.request
import pandas as pd
import oracledb
import streamlit as st

# Fetch CLOB/BLOB columns directly as Python str/bytes before connection closes
oracledb.defaults.fetch_lobs = False

# =====================================================================
# CONFIGURATION
# =====================================================================
DB_DSN        = os.getenv("ORA_DSN", "localhost:1521/XEPDB1")
DB_APP_USER   = os.getenv("ORA_APP_USER", "climate_dev")
DB_APP_PASS   = os.getenv("ORA_APP_PASS", "ChangeMe_Dev_1")
DB_AI_USER    = os.getenv("ORA_AI_USER", "ai_reader")
DB_AI_PASS    = os.getenv("ORA_AI_PASS", "AiRead_28750#")
OLLAMA_URL    = os.getenv("OLLAMA_URL", "http://localhost:11434").rstrip("/")
OLLAMA_MODEL  = os.getenv("OLLAMA_MODEL", "qwen2.5-coder:3b")
MAX_ROWS      = 50
ROWS_TO_MODEL = 20
QUERY_TIMEOUT_MS = 20_000

USERS = {
    "System Administrator (User #1 — ADMIN)":       {"id": 1, "role": "ADMIN"},
    "Lead Agronomist (User #2 — AGRONOMIST)":       {"id": 2, "role": "AGRONOMIST"},
    "Cooperative Manager (User #3 — COOP_MANAGER)": {"id": 3, "role": "COOP_MANAGER"},
}

FORBIDDEN_KEYWORDS = re.compile(
    r"\b(INSERT|UPDATE|DELETE|MERGE|DROP|ALTER|CREATE|TRUNCATE|GRANT|REVOKE|EXEC|EXECUTE|CALL|APP_USERS|PASSWORD|PASSWORDS|USER_ID|PHONE|EMAIL|AUDIT_LOG|REJECTED_ROWS)\b",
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
    .stApp { background-color: #0b1120; color: #f1f5f9; }
    .hero-banner {
        background: linear-gradient(90deg, #1e3a8a 0%, #065f46 100%);
        padding: 1.25rem 1.5rem;
        border-radius: 12px;
        margin-bottom: 1.2rem;
        border: 1px solid #1e40af;
    }
    .hero-banner h2 { margin: 0; color: #ffffff; font-size: 1.5rem; }
    .hero-banner p { margin: 0.25rem 0 0 0; color: #cbd5e1; font-size: 0.92rem; }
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
    .badge-coop  { background-color: #059669; color: #ffffff; }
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
def query_df(sql: str, params: dict = None) -> pd.DataFrame:
    with oracledb.connect(user=DB_APP_USER, password=DB_APP_PASS, dsn=DB_DSN) as conn:
        with conn.cursor() as cur:
            cur.execute(sql, params or {})
            cols = [d[0] for d in cur.description]
            rows = cur.fetchall()
            return pd.DataFrame(rows, columns=cols)

def run_ai_readonly(sql: str) -> tuple[list[str], list[tuple]]:
    """Execute ONE SELECT as AI_READER inside a kernel-enforced READ ONLY transaction."""
    with oracledb.connect(user=DB_AI_USER, password=DB_AI_PASS, dsn=DB_DSN) as conn:
        conn.call_timeout = QUERY_TIMEOUT_MS
        with conn.cursor() as cur:
            cur.execute("SET TRANSACTION READ ONLY")
            cur.execute(sql)
            columns = [d[0] for d in cur.description]
            rows = cur.fetchmany(MAX_ROWS)
        conn.rollback()
    return columns, rows

def call_proc(plsql_block: str, params: dict = None):
    with oracledb.connect(user=DB_APP_USER, password=DB_APP_PASS, dsn=DB_DSN) as conn:
        with conn.cursor() as cur:
            cur.execute(plsql_block, params or {})
        conn.commit()

def clean_ora_error(err: Exception) -> str:
    return f"Database refused action: {str(err).splitlines()[0]}"

# =====================================================================
# LIVE SCHEMA INTROSPECTION & FEW-SHOT AI ASSISTANT
# =====================================================================
@st.cache_data(ttl=300)
def get_live_ai_schema() -> tuple[str, dict[str, list[str]], list[str]]:
    views = [
        "V_AI_SITES", "V_AI_WEATHER_RECENT", "V_AI_ALERTS", "V_AI_ADVISORIES",
        "V_AI_FORECASTS", "V_SITE_YEAR_SUMMARY", "V_HEAT_DAYS_BY_SITE_YEAR",
        "V_HEAVY_RAIN_DAYS_BY_SITE_YEAR", "V_MONTHLY_RAIN_BY_CROP", "V_BEST_METHOD",
    ]
    syn_map = {
        "V_AI_SITES": "ai_sites",
        "V_AI_WEATHER_RECENT": "ai_weather_recent",
        "V_AI_ALERTS": "ai_alerts",
        "V_AI_ADVISORIES": "ai_advisories",
        "V_AI_FORECASTS": "ai_forecasts",
        "V_SITE_YEAR_SUMMARY": "ai_annual_summary",
        "V_HEAT_DAYS_BY_SITE_YEAR": "ai_heat_days",
        "V_HEAVY_RAIN_DAYS_BY_SITE_YEAR": "ai_heavy_rain_days",
        "V_MONTHLY_RAIN_BY_CROP": "ai_monthly_rain",
        "V_BEST_METHOD": "ai_best_method",
    }
    schema_lines = []
    col_dict: dict[str, list[str]] = {}
    crop_vals = ["COFFEE", "TEA"]
    try:
        df_cols = query_df("""
            SELECT table_name, column_name
            FROM   all_tab_columns
            WHERE  owner = UPPER(:owner)
            AND    table_name IN (
              'V_AI_SITES','V_AI_WEATHER_RECENT','V_AI_ALERTS','V_AI_ADVISORIES',
              'V_AI_FORECASTS','V_SITE_YEAR_SUMMARY','V_HEAT_DAYS_BY_SITE_YEAR',
              'V_HEAVY_RAIN_DAYS_BY_SITE_YEAR','V_MONTHLY_RAIN_BY_CROP','V_BEST_METHOD'
            )
            ORDER  BY table_name, column_id
        """, {"owner": DB_APP_USER})
        for v in views:
            cols = df_cols[df_cols["TABLE_NAME"] == v]["COLUMN_NAME"].str.lower().tolist()
            if cols:
                syn = syn_map[v]
                col_dict[syn] = cols
                schema_lines.append(f"- {syn}({', '.join(cols)})")

        _, crop_rows = run_ai_readonly("SELECT DISTINCT crop_name FROM ai_sites")
        if crop_rows:
            crop_vals = [r[0] for r in crop_rows if r[0]]
    except Exception:
        pass
    return "\n".join(schema_lines), col_dict, crop_vals

def build_examples(col_dict: dict[str, list[str]]) -> list[tuple[str, str]]:
    """Build exact few-shot examples dynamically matched to live view column names."""
    ann_cols = col_dict.get("ai_annual_summary", [])
    yr_col = "yr" if "yr" in ann_cols else ("year" if "year" in ann_cols else "weather_year")
    rain_col = next((c for c in ann_cols if "rain" in c and "day" not in c), "total_rain_mm")

    heat_cols = col_dict.get("ai_heat_days", [])
    h_yr_col = "yr" if "yr" in heat_cols else ("year" if "year" in heat_cols else yr_col)
    h_val_col = next((c for c in heat_cols if "heat" in c or "hot" in c or "day" in c), "heat_days")

    return [
        ("How many monitored sites are there in the project?",
         "SELECT COUNT(*) AS monitored_sites FROM ai_sites"),
        ("What is the average rainfall per site in the year 2023?",
         f"SELECT site_code, {rain_col} FROM ai_annual_summary WHERE {yr_col} = 2023 ORDER BY {rain_col} DESC"),
        ("How many heat days did each coffee site have in 2025?",
         f"SELECT h.site_code, s.site_name, h.{h_val_col} FROM ai_heat_days h "
         f"JOIN ai_sites s ON s.site_code = h.site_code "
         f"WHERE UPPER(s.crop_name) = 'COFFEE' AND h.{h_yr_col} = 2025 ORDER BY h.{h_val_col} DESC"),
        ("What is the forecast next week for the first 5 sites?",
         "SELECT f.site_code, s.site_name, f.target_date, f.variable, f.method, f.predicted_value "
         "FROM ai_forecasts f JOIN ai_sites s ON s.site_code = f.site_code "
         "WHERE f.best_method = 'YES' ORDER BY f.site_code, f.variable FETCH FIRST 10 ROWS ONLY"),
        ("Which forecast method won the backtest?",
         "SELECT variable, method, mean_abs_error FROM ai_best_method ORDER BY variable"),
    ]

def build_system_prompt() -> tuple[str, list[tuple[str, str]]]:
    schema_txt, col_dict, crop_vals = get_live_ai_schema()
    crops_formatted = ", ".join(f"'{c}'" for c in crop_vals)
    examples = build_examples(col_dict)
    prompt = f"""You write ONE Oracle 21c SQL SELECT statement for the Rwanda Coffee & Tea Climate Advisor.
First classify the user's question into ONE of two outcomes (output ONLY the token or SQL — no markdown, no explanation, no semicolon):

1) If the question is NOT about Rwanda coffee/tea farms, cooperatives, weather, rainfall, temperature, heat days, alerts, advisories, or climate forecasts (e.g., cars, sports, math, general trivia), output literally:
OUT_OF_CONTEXT

2) Otherwise, output ONLY a single valid Oracle SELECT query using ONLY these exact read-only views and columns:
{schema_txt}

STRICT RULES:
- Handle typos gracefully (e.g., "sytem" = system, "head days" = heat days).
- Exact CROP_NAME values are {crops_formatted}. Always filter with UPPER(crop_name) = 'COFFEE' or UPPER(crop_name) = 'TEA'.
- ALWAYS qualify columns with table aliases (e.g., h.site_code, s.crop_name) whenever joining two views to avoid ORA-00918.
- ai_heat_days and ai_annual_summary are ALREADY aggregated (one row per site per year). Select the metric column directly — NEVER use COUNT(*) on them.
- ai_forecasts already holds ONLY next week's forecast (target_date = 2025-12-29). NEVER filter ai_forecasts with SYSDATE! Filter with best_method = 'YES' unless asked for both methods.
- Limit lists with FETCH FIRST 20 ROWS ONLY."""
    return prompt, examples

NO_DATA_HINT = (
    "That query returned 0 rows. Check your filters: do NOT filter ai_forecasts by SYSDATE "
    "(ai_forecasts already contains next week's forecast), use UPPER(crop_name) = 'COFFEE' or 'TEA', "
    "and verify the year value (2020 to 2025). Write a corrected SELECT query."
)

ANSWER_PROMPT = """Answer the user's climate/agronomic question in 1-3 clear, concise sentences using ONLY the returned database rows below.
Use exact numbers and site codes from the rows. Do not invent facts outside the rows.
If 0 rows were returned, state clearly that no matching records were found for those filters.

Question: {question}
SQL executed: {sql}
Columns: {columns}
Rows ({shown} of {total}):
{rows}"""

def ollama_chat(messages: list[dict], max_tokens: int = 300) -> str:
    body = json.dumps({
        "model": OLLAMA_MODEL,
        "messages": messages,
        "stream": False,
        "options": {"temperature": 0, "num_predict": max_tokens},
    }).encode()
    req = urllib.request.Request(
        f"{OLLAMA_URL}/api/chat",
        data=body,
        headers={"Content-Type": "application/json"},
    )
    try:
        with urllib.request.urlopen(req, timeout=120) as resp:
            return json.loads(resp.read())["message"]["content"]
    except urllib.error.URLError as exc:
        raise RuntimeError(f"Local Ollama at {OLLAMA_URL} is not reachable ({exc.reason}). Start Ollama first.") from None

def check_ollama_status() -> str | None:
    try:
        with urllib.request.urlopen(f"{OLLAMA_URL}/api/tags", timeout=2) as resp:
            names = {m.get("name") for m in json.loads(resp.read()).get("models", [])}
    except Exception:
        return f"Ollama is not running at {OLLAMA_URL}. Start Ollama to enable AI Q&A."
    if OLLAMA_MODEL not in names and f"{OLLAMA_MODEL}:latest" not in names:
        return f"Ollama is running, but model `{OLLAMA_MODEL}` is not pulled. Run: `ollama pull {OLLAMA_MODEL}`"
    return None

def extract_clean_sql(raw: str) -> str:
    return re.sub(r"```sql|```|;", "", raw).strip()

def format_rows_for_llm(columns: list[str], rows: list[tuple]) -> str:
    def cell(v):
        return v.strftime("%Y-%m-%d") if hasattr(v, "strftime") else str(v)
    return "\n".join("; ".join(f"{c}={cell(v)}" for c, v in zip(columns, r)) for r in rows) or "(no rows)"

def ask_ai_assistant(question: str):
    started = time.perf_counter()
    cleaned_q = re.sub(r'^["\']+|["\']+$', "", question.strip()).strip()

    # Layer 1: Security & PII guard before touching LLM or DB
    restricted_pattern = re.compile(
        r"\b(app_users|password|passwords|credentials|admin\s+pass|users?\s+does\s+the\s+system|all\s+users|user\s+roles|phone\s+number|audit\s+log|rejected)\b",
        re.IGNORECASE,
    )
    if restricted_pattern.search(cleaned_q) or FORBIDDEN_KEYWORDS.search(cleaned_q):
        return (
            "denied",
            "🔒 **Access Denied:** I operate through the least-privilege `AI_READER` Oracle account inside a `READ ONLY` transaction, with **zero access** to `APP_USERS`, user accounts, passwords, phone numbers, or write operations.",
            None,
            None,
            time.perf_counter() - started,
        )

    sys_prompt, examples = build_system_prompt()
    messages = [{"role": "system", "content": sys_prompt}]
    for eq, esql in examples:
        messages += [{"role": "user", "content": eq}, {"role": "assistant", "content": esql}]
    messages.append({"role": "user", "content": cleaned_q})

    raw_reply = ollama_chat(messages)
    if "OUT_OF_CONTEXT" in raw_reply.upper():
        return (
            "out_of_context",
            "🧭 **Out of Context:** That question is outside the Rwanda Coffee & Tea Climate Advisor domain. Ask me about monitored coffee/tea sites, 2020–2025 rainfall or heat days, open alerts, published advisories, or next-week forecasts.",
            None,
            None,
            time.perf_counter() - started,
        )

    sql = extract_clean_sql(raw_reply)
    if not sql.upper().startswith(("SELECT", "WITH")):
        return (
            "out_of_context",
            "🧭 **Out of Context / Unclear Request:** I couldn't map that to a climate or agricultural query. Try asking about site rainfall, heat days, open alerts, or next-week forecasts.",
            None,
            None,
            time.perf_counter() - started,
        )

    # Layer 2 & 3: SQL guard + READ ONLY transaction + 1 self-healing retry on ORA- error OR 0 rows
    cols, rows, last_err = [], [], None
    for attempt in (1, 2):
        if FORBIDDEN_KEYWORDS.search(sql) or "--" in sql or not sql.upper().startswith(("SELECT", "WITH")):
            return (
                "denied",
                "🔒 **Blocked Unsafe SQL:** The generated query referenced a restricted object or non-read-only keyword and was blocked before execution.",
                sql,
                None,
                time.perf_counter() - started,
            )
        try:
            cols, rows = run_ai_readonly(sql)
            last_err = None
        except oracledb.DatabaseError as db_err:
            last_err = str(db_err).splitlines()[0]
            if "ORA-00942" in last_err or "ORA-01031" in last_err:
                return (
                    "denied",
                    f"🔒 **Oracle Security Enforced (`{last_err}`):** `AI_READER` does not have privileges to access that table or view.",
                    sql,
                    None,
                    time.perf_counter() - started,
                )

        is_empty = (last_err is None) and (len(rows) == 0 or all(v is None for r in rows for v in r))
        if attempt == 2 or (last_err is None and not is_empty):
            break

        # Second chance: feed exact Oracle error or empty-result hint back to model
        retry_hint = f"That failed with Oracle error: {last_err}. Write a corrected SELECT query." if last_err else NO_DATA_HINT
        retry_msgs = messages + [{"role": "assistant", "content": sql}, {"role": "user", "content": retry_hint}]
        sql = extract_clean_sql(ollama_chat(retry_msgs))

    elapsed = time.perf_counter() - started
    if last_err:
        return (
            "error",
            f"⚠️ **Could not execute query (`{last_err}`):** Try rephrasing your question slightly.",
            sql,
            None,
            elapsed,
        )

    df = pd.DataFrame(rows, columns=cols)
    summary = ollama_chat(
        [{
            "role": "user",
            "content": ANSWER_PROMPT.format(
                question=cleaned_q,
                sql=sql,
                columns=", ".join(cols),
                shown=min(len(rows), ROWS_TO_MODEL),
                total=len(rows),
                rows=format_rows_for_llm(cols, rows[:ROWS_TO_MODEL]),
            ),
        }],
        max_tokens=200,
    ).strip()

    elapsed = time.perf_counter() - started
    return ("ok", summary, sql, df, elapsed)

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

col_all, col_admin, col_agro, col_coop = st.columns(4)

with col_all:
    st.markdown("""
    <div class="role-card role-card-active">
      <span class="badge badge-all">For everyone</span><br/>
      <span class="role-hint-ok">✓ your read-only views</span>
    </div>
    """, unsafe_allow_html=True)

    if st.button("📊 Site Climate Summary"):
        try:
            df_sum = query_df("SELECT * FROM v_site_year_summary WHERE yr = 2025 ORDER BY total_rain_mm DESC")
            df_heat = query_df("SELECT * FROM v_heat_days_by_site_year WHERE yr = 2025")

            # Identify the metric column in v_heat_days_by_site_year dynamically
            heat_metric_col = next(
                (c for c in df_heat.columns if c not in ("SITE_ID", "SITE_CODE", "SITE_NAME", "CROP_NAME", "YR")),
                None,
            )
            if heat_metric_col and "SITE_CODE" in df_heat.columns:
                df_heat_clean = df_heat[["SITE_CODE", heat_metric_col]].rename(columns={heat_metric_col: "HEAT_DAYS"})
                df = df_sum.merge(df_heat_clean, on="SITE_CODE", how="left")
                df["HEAT_DAYS"] = df["HEAT_DAYS"].fillna(0)
            else:
                df = df_sum.copy()
                df["HEAT_DAYS"] = 0

            st.session_state.action_output = ("chart_df", "2025 Climate Findings: Rainfall & Heat Days Across 20 Sites", df)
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

with col_coop:
    is_coop = (role == "COOP_MANAGER")
    st.markdown(f"""
    <div class="role-card {'role-card-active' if is_coop else ''}">
      <span class="badge badge-coop">Cooperative Manager</span><br/>
      <span class="{'role-hint-ok' if is_coop else 'role-hint-no'}">
        {'✓ your tools' if is_coop else '🔒 not your role - try it, the database will refuse'}
      </span>
    </div>
    """, unsafe_allow_html=True)

    target_alert_coop = st.number_input("Alert ID (Coop Manager)", min_value=1, value=1, step=1, key="coop_aid")

    if st.button("📞 Acknowledge Alert"):
        try:
            call_proc("BEGIN pkg_alert_flow.acknowledge_alert(:p_uid, :p_aid); END;", {"p_uid": uid, "p_aid": int(target_alert_coop)})
            st.session_state.action_output = ("ok", f"Alert #{target_alert_coop} ACKNOWLEDGED by User #{uid} ({role}).", None)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

    if st.button("📋 Log Cooperative Call Note"):
        try:
            call_proc("BEGIN pkg_alert_flow.record_action(:p_uid, :p_aid, 'Called cooperative agronomist lead to confirm field readiness.'); END;",
                      {"p_uid": uid, "p_aid": int(target_alert_coop)})
            st.session_state.action_output = ("ok", f"Field call action logged on Alert #{target_alert_coop} by User #{uid}.", None)
        except Exception as e:
            st.session_state.action_output = ("err", clean_ora_error(e), None)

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
    elif kind == "chart_df":
        st.subheader(title)
        c1, c2 = st.columns(2)
        with c1:
            st.caption("Total 2025 Rainfall by Site (mm)")
            st.bar_chart(payload.set_index("SITE_CODE")["TOTAL_RAIN_MM"])
        with c2:
            st.caption("2025 Extreme Heat Days by Site")
            st.bar_chart(payload.set_index("SITE_CODE")["HEAT_DAYS"])
        st.dataframe(payload, use_container_width=True, hide_index=True)

# =====================================================================
# STEP 3: ASK-YOUR-SYSTEM AI CHATBOT (Read-Only AI_READER + Ollama)
# =====================================================================
st.markdown("---")
st.markdown("### 3 · Ask Your System (Plain-Text AI Assistant)")
st.caption(f"Runs strictly as `{DB_AI_USER}` inside `SET TRANSACTION READ ONLY` • Local model: `{OLLAMA_MODEL}`")

ollama_warning = check_ollama_status()
if ollama_warning:
    st.warning(ollama_warning)

if "chat_history" not in st.session_state:
    st.session_state.chat_history = [
        {
            "role": "assistant",
            "status": "ok",
            "content": "Ask me anything about Rwanda coffee & tea sites, 2020–2025 rainfall or heat days, open alerts, published advisories, or next-week forecasts!",
            "sql": None,
            "df": None,
            "meta": None,
        }
    ]

for msg in st.session_state.chat_history:
    with st.chat_message(msg["role"]):
        if msg.get("status") == "denied":
            st.warning(msg["content"])
        elif msg.get("status") == "out_of_context":
            st.info(msg["content"])
        elif msg.get("status") == "error":
            st.error(msg["content"])
        else:
            st.write(msg["content"])

        if msg.get("meta"):
            st.caption(msg["meta"])
        if msg.get("sql"):
            with st.expander("View Executed Read-Only Oracle SQL"):
                st.code(msg["sql"], language="sql")
        if msg.get("df") is not None and not msg["df"].empty:
            st.dataframe(msg["df"], use_container_width=True, hide_index=True)

prompt = st.chat_input("e.g., What is the average rainfall per site in the year of 2023?")
if prompt:
    st.session_state.chat_history.append({"role": "user", "content": prompt})
    with st.chat_message("user"):
        st.write(prompt)

    with st.chat_message("assistant"):
        with st.spinner("Generating read-only SQL, querying Oracle, and summarizing answer..."):
            try:
                status, reply, generated_sql, result_df, elapsed = ask_ai_assistant(prompt)
                meta_txt = f"({elapsed:.1f}s • {OLLAMA_MODEL} • read-only as {DB_AI_USER})"
                if status == "denied":
                    st.warning(reply)
                elif status == "out_of_context":
                    st.info(reply)
                elif status == "error":
                    st.error(reply)
                else:
                    st.write(reply)

                st.caption(meta_txt)
                if generated_sql:
                    with st.expander("View Executed Read-Only Oracle SQL", expanded=False):
                        st.code(generated_sql, language="sql")
                if result_df is not None and not result_df.empty:
                    st.dataframe(result_df, use_container_width=True, hide_index=True)

                st.session_state.chat_history.append({
                    "role": "assistant",
                    "status": status,
                    "content": reply,
                    "sql": generated_sql,
                    "df": result_df,
                    "meta": meta_txt,
                })
            except Exception as exc:
                err_msg = f"⚠️ **Error:** {exc}"
                st.error(err_msg)
                st.session_state.chat_history.append({
                    "role": "assistant",
                    "status": "error",
                    "content": err_msg,
                    "sql": None,
                    "df": None,
                    "meta": None,
                })
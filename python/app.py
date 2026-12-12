import re
import streamlit as st
import oracledb
import pandas as pd

st.set_page_config(page_title="Smart Transit Operations Center", layout="wide")

DB_USER = "smarttransit"
DB_PASSWORD = "Transit2026#"
AI_DB_USER = "smarttransit_ai"
AI_DB_PASSWORD = "ReadOnly2026#"
DB_DSN = "localhost:1521/XEPDB1"

ALLOWED_VIEWS = (
    "SMARTTRANSIT.VW_ROUTE_DELAY_SUMMARY",
    "SMARTTRANSIT.VW_STOP_CONGESTION",
    "SMARTTRANSIT.VW_ACTIVE_ALERTS",
)

def format_duration(minutes_val) -> str:
    """Convert decimal minutes (e.g., 64.1 or 2.40) into human-readable '1 hr 4 mins' or '2 mins 24 secs'."""
    if pd.isna(minutes_val):
        return "0 secs"
    total_seconds = int(round(float(minutes_val) * 60))
    sign = "-" if total_seconds < 0 else ""
    total_seconds = abs(total_seconds)

    hours, rem = divmod(total_seconds, 3600)
    mins, secs = divmod(rem, 60)

    if hours > 0:
        min_part = f" {mins} min{'s' if mins != 1 else ''}" if mins > 0 else ""
        return f"{sign}{hours} hr{'s' if hours != 1 else ''}{min_part}"
    if mins > 0:
        sec_part = f" {secs} sec{'s' if secs != 1 else ''}" if secs > 0 else ""
        return f"{sign}{mins} min{'s' if mins != 1 else ''}{sec_part}"
    return f"{sign}{secs} sec{'s' if secs != 1 else ''}"

def get_conn():
    return oracledb.connect(user=DB_USER, password=DB_PASSWORD, dsn=DB_DSN)

def get_ai_readonly_conn():
    return oracledb.connect(user=AI_DB_USER, password=AI_DB_PASSWORD, dsn=DB_DSN)

def get_view_columns(conn) -> dict[str, list[str]]:
    cols_df = pd.read_sql("""
        SELECT 'SMARTTRANSIT.' || TABLE_NAME AS FULL_VIEW_NAME, COLUMN_NAME
        FROM ALL_TAB_COLUMNS
        WHERE OWNER = 'SMARTTRANSIT'
          AND TABLE_NAME IN ('VW_ROUTE_DELAY_SUMMARY', 'VW_STOP_CONGESTION', 'VW_ACTIVE_ALERTS')
        ORDER BY TABLE_NAME, COLUMN_ID
    """, conn)
    schema = {v: [] for v in ALLOWED_VIEWS}
    for _, row in cols_df.iterrows():
        schema[row["FULL_VIEW_NAME"]].append(row["COLUMN_NAME"])
    return schema

def validate_view_only_sql(sql: str) -> tuple[bool, str]:
    upper_sql = sql.strip().upper()
    if not upper_sql.startswith("SELECT"):
        return False, "Only read-only SELECT queries on approved views are allowed."
    forbidden = ("INSERT", "UPDATE", "DELETE", "DROP", "ALTER", "TRUNCATE", "MERGE", "GRANT", "EXEC", "BUS_TRIP_LOGS", "SYSTEM_USERS", "AUDIT_HISTORY")
    for word in forbidden:
        if re.search(rf"\b{word}\b", upper_sql):
            return False, f"Restricted access: '{word}' cannot be queried."
    if not any(v in upper_sql for v in ALLOWED_VIEWS):
        return False, "Query must read only from approved transit views."
    return True, "OK"

def pick_col(cols: list[str], candidates: list[str]) -> str | None:
    for c in candidates:
        if c in cols:
            return c
    for c in candidates:
        for col in cols:
            if c in col:
                return col
    return None

def ai_ask_views(question: str, schema: dict[str, list[str]]) -> tuple[str | None, str, str]:
    q = question.strip()
    ql = q.lower()

    out_of_scope = ("subway", "train", "flight", "salary", "payroll", "weather", "ticket", "fare", "uber", "taxi", "password", "user")
    if any(k in ql for k in out_of_scope):
        return (
            None,
            "OUT_OF_SCOPE",
            "I don't have data on that. I can only answer questions about bus route delays, stop congestion, and active delay alerts."
        )

    top_n_match = re.search(r"\btop\s+(\d+)\b|\bfirst\s+(\d+)\b|(\d+)\s+(?:most|worst|bus|route|stop|alert)", ql)
    limit_n = int(next((g for g in top_n_match.groups() if g), 5)) if top_n_match else 5
    limit_n = max(1, min(limit_n, 25))

    route_match = re.search(r"\b([MBQX]\d{1,3}(?:-SBS)?|S\d{2,3})\b", q.upper())
    route_filter = route_match.group(1) if route_match else None

    sev_filter = "CRITICAL" if "critical" in ql else ("HIGH" if "high" in ql else None)
    wants_count = any(w in ql for w in ("how many", "count", "total number", "number of"))

    r_cols = schema.get("SMARTTRANSIT.VW_ROUTE_DELAY_SUMMARY", [])
    s_cols = schema.get("SMARTTRANSIT.VW_STOP_CONGESTION", [])
    a_cols = schema.get("SMARTTRANSIT.VW_ACTIVE_ALERTS", [])

    r_name = pick_col(r_cols, ["PUBLISHED_LINE_NAME", "ROUTE", "LINE"])
    r_delay = pick_col(r_cols, ["AVG_DELAY", "MEAN_DELAY", "DELAY"])
    s_name = pick_col(s_cols, ["STOP_NAME", "STOP"])
    s_delay = pick_col(s_cols, ["AVG_DELAY", "MEAN_DELAY", "DELAY"])
    a_route = pick_col(a_cols, ["PUBLISHED_LINE_NAME", "ROUTE", "LINE"])
    a_sev = pick_col(a_cols, ["SEVERITY"])
    a_id = pick_col(a_cols, ["ALERT_ID"])

    if ("alert" in ql and ("route" in ql or "line" in ql or "bus" in ql)) or "combine" in ql:
        if r_name and a_route and r_delay:
            sql = f"""
                SELECT r.{r_name} AS ROUTE,
                       ROUND(AVG(r.{r_delay}), 2) AS AVG_DELAY_MIN,
                       COUNT(a.{a_id or '*'}) AS ACTIVE_ALERTS
                FROM SMARTTRANSIT.VW_ROUTE_DELAY_SUMMARY r
                LEFT JOIN SMARTTRANSIT.VW_ACTIVE_ALERTS a ON r.{r_name} = a.{a_route}
                GROUP BY r.{r_name}
                ORDER BY AVG_DELAY_MIN DESC FETCH FIRST {limit_n} ROWS ONLY
            """
            return sql, "COMBINED", "combined"

    if route_filter:
        if "alert" in ql and a_route:
            sql = f"SELECT * FROM SMARTTRANSIT.VW_ACTIVE_ALERTS WHERE UPPER({a_route}) = '{route_filter}' FETCH FIRST {limit_n} ROWS ONLY"
            return sql, "ALERTS", f"alerts for {route_filter}"
        if r_name:
            sql = f"SELECT * FROM SMARTTRANSIT.VW_ROUTE_DELAY_SUMMARY WHERE UPPER({r_name}) = '{route_filter}'"
            return sql, "ROUTES", f"performance for {route_filter}"

    if "alert" in ql or "severe" in ql or "critical" in ql or "incident" in ql:
        where_clause = f"WHERE UPPER({a_sev}) = '{sev_filter}'" if (sev_filter and a_sev) else ""
        if wants_count:
            sql = f"SELECT COUNT(*) AS TOTAL_ALERTS FROM SMARTTRANSIT.VW_ACTIVE_ALERTS {where_clause}"
            return sql, "ALERTS_COUNT", "alert count"
        order_clause = f"ORDER BY {a_id} DESC" if a_id else ""
        sql = f"SELECT * FROM SMARTTRANSIT.VW_ACTIVE_ALERTS {where_clause} {order_clause} FETCH FIRST {limit_n} ROWS ONLY"
        return sql, "ALERTS", "active alerts"

    if "stop" in ql or "congestion" in ql or "station" in ql or "hotspot" in ql or "crowded" in ql:
        if wants_count:
            sql = "SELECT COUNT(*) AS MONITORED_STOPS FROM SMARTTRANSIT.VW_STOP_CONGESTION"
            return sql, "STOPS_COUNT", "stop count"
        order_clause = f"ORDER BY {s_delay} DESC" if s_delay else ""
        sql = f"SELECT * FROM SMARTTRANSIT.VW_STOP_CONGESTION {order_clause} FETCH FIRST {limit_n} ROWS ONLY"
        return sql, "STOPS", "congested stops"

    if any(w in ql for w in ("route", "bus", "line", "delay", "late", "slow", "fast", "best", "worst", "average", "performance")):
        if wants_count:
            sql = "SELECT COUNT(*) AS TOTAL_ROUTES FROM SMARTTRANSIT.VW_ROUTE_DELAY_SUMMARY"
            return sql, "ROUTES_COUNT", "route count"
        direction = "ASC" if any(w in ql for w in ("best", "fastest", "least", "lowest", "on time")) else "DESC"
        order_clause = f"ORDER BY {r_delay} {direction}" if r_delay else ""
        sql = f"SELECT * FROM SMARTTRANSIT.VW_ROUTE_DELAY_SUMMARY {order_clause} FETCH FIRST {limit_n} ROWS ONLY"
        return sql, "ROUTES", "route delays"

    return (
        None,
        "UNCLEAR",
        "I couldn't match that to our bus transit data. Try asking about bus route delays, specific lines (like M1 or X10), congested stops, or active alerts."
    )

def format_natural_answer(df: pd.DataFrame, mode: str) -> str:
    if df.empty:
        return "No matching records were found in the transit views for your question."

    if mode.endswith("_COUNT"):
        val = int(df.iloc[0, 0])
        label = df.columns[0].replace("_", " ").lower()
        return f"There are currently **{val:,}** {label} recorded in the system."

    if mode == "COMBINED":
        top = df.iloc[0]
        lines = [f"**{row['ROUTE']}** ({format_duration(row['AVG_DELAY_MIN'])} avg delay, {int(row['ACTIVE_ALERTS'])} active alerts)" for _, row in df.iterrows()]
        return f"Route **{top['ROUTE']}** leads with an average delay of **{format_duration(top['AVG_DELAY_MIN'])}** and **{int(top['ACTIVE_ALERTS'])}** active alerts. Summary: " + "; ".join(lines) + "."

    if mode == "STOPS":
        s_name = pick_col(list(df.columns), ["STOP_NAME", "STOP"]) or df.columns[0]
        s_delay = pick_col(list(df.columns), ["AVG_DELAY", "MEAN_DELAY", "DELAY"])
        top = df.iloc[0]
        if s_delay:
            items = [f"**{row[s_name]}** ({format_duration(row[s_delay])})" for _, row in df.iterrows()]
            return f"The most congested stop is **{top[s_name]}** with an average delay of **{format_duration(top[s_delay])}**. Top stops: " + ", ".join(items) + "."
        return f"Found **{len(df)}** congested stops, led by **{top[s_name]}**."

    if mode == "ALERTS":
        a_msg = pick_col(list(df.columns), ["ALERT_MSG", "MESSAGE"])
        a_sev = pick_col(list(df.columns), ["SEVERITY"])
        top = df.iloc[0]
        if a_msg and a_sev:
            return f"Showing **{len(df)}** active alerts. Latest ({top[a_sev]}): **{top[a_msg]}**."
        return f"Found **{len(df)}** active delay alerts."

    r_name = pick_col(list(df.columns), ["PUBLISHED_LINE_NAME", "ROUTE", "LINE"]) or df.columns[0]
    r_delay = pick_col(list(df.columns), ["AVG_DELAY", "MEAN_DELAY", "DELAY"])
    top = df.iloc[0]
    if r_delay:
        items = [f"**{row[r_name]}** ({format_duration(row[r_delay])})" for _, row in df.iterrows()]
        return f"Route **{top[r_name]}** ranks first with an average delay of **{format_duration(top[r_delay])}**. Results: " + ", ".join(items) + "."
    return f"Found **{len(df)}** matching route records, led by **{top[r_name]}**."

st.title("Smart Transit: Bus Route Delay Tracking & Demand System")
st.caption("Connected live to Oracle Database 21c XE (SMARTTRANSIT Schema)")

conn = get_conn()
ai_conn = get_ai_readonly_conn()
view_schema = get_view_columns(ai_conn)

kpi_df = pd.read_sql('''
    SELECT 
        (SELECT COUNT(*) FROM BUS_TRIP_LOGS) AS CLEAN_TRIPS,
        (SELECT ROUND(AVG(DELAY_MINUTES), 2) FROM BUS_TRIP_LOGS) AS AVG_DELAY,
        (SELECT COUNT(*) FROM DELAY_ALERTS WHERE IS_RESOLVED = 'N') AS OPEN_ALERTS,
        (SELECT COUNT(*) FROM DISPATCH_ASSIGNMENTS) AS DISPATCHES
    FROM DUAL
''', conn)

c1, c2, c3, c4 = st.columns(4)
c1.metric("Cleaned Telemetry Logs", f"{int(kpi_df['CLEAN_TRIPS'][0]):,}")
c2.metric("Network Mean Delay", format_duration(kpi_df['AVG_DELAY'][0]))
c3.metric("Active Unresolved Alerts", f"{int(kpi_df['OPEN_ALERTS'][0]):,}")
c4.metric("Backup Buses Dispatched", f"{int(kpi_df['DISPATCHES'][0]):,}")

tab1, tab2, tab3, tab4 = st.tabs([
    "Route Performance & Alerts",
    "ML Delay & Demand Predictions",
    "Backup Bus Dispatch",
    "Ask SmartTransit"
])

with tab1:
    st.subheader("Top Delayed Routes & Active Severe Delay Alerts")
    col_a, col_b = st.columns(2)
    with col_a:
        routes_df = pd.read_sql('''
            SELECT r.PUBLISHED_LINE_NAME AS ROUTE, r.DIRECTION_REF AS DIR,
                   COUNT(*) AS TOTAL_TRIPS,
                   ROUND(AVG(t.DELAY_MINUTES), 2) AS AVG_DELAY_MIN,
                   ROUND(MAX(t.DELAY_MINUTES), 2) AS PEAK_DELAY_MIN
            FROM BUS_TRIP_LOGS t
            JOIN BUS_ROUTES r ON t.ROUTE_ID = r.ROUTE_ID
            GROUP BY r.PUBLISHED_LINE_NAME, r.DIRECTION_REF
            HAVING COUNT(*) >= 10
            ORDER BY AVG_DELAY_MIN DESC FETCH FIRST 15 ROWS ONLY
        ''', conn)
        routes_display = routes_df.copy()
        routes_display["AVG_DELAY"] = routes_display["AVG_DELAY_MIN"].apply(format_duration)
        routes_display["PEAK_DELAY"] = routes_display["PEAK_DELAY_MIN"].apply(format_duration)
        st.dataframe(routes_display[["ROUTE", "DIR", "TOTAL_TRIPS", "AVG_DELAY", "PEAK_DELAY"]], use_container_width=True)
    with col_b:
        alerts_df = pd.read_sql('''
            SELECT ALERT_ID, ALERT_TYPE, SEVERITY, ALERT_MSG, CREATED_AT
            FROM DELAY_ALERTS
            WHERE IS_RESOLVED = 'N'
            ORDER BY ALERT_ID DESC FETCH FIRST 15 ROWS ONLY
        ''', conn)
        st.dataframe(alerts_df, use_container_width=True)

with tab2:
    st.subheader("Machine Learning Delay & Risk Forecasts (DELAY_PREDICTIONS)")
    pred_df = pd.read_sql('''
        SELECT p.PREDICTION_ID, r.PUBLISHED_LINE_NAME AS ROUTE, p.TARGET_HOUR AS HOUR,
               p.DAY_TYPE, p.PREDICTED_DELAY_MIN, p.RISK_LEVEL, p.MODEL_NAME
        FROM DELAY_PREDICTIONS p
        JOIN BUS_ROUTES r ON p.ROUTE_ID = r.ROUTE_ID
        ORDER BY p.PREDICTED_DELAY_MIN DESC
    ''', conn)
    pred_display = pred_df.copy()
    pred_display["PREDICTED_DELAY"] = pred_display["PREDICTED_DELAY_MIN"].apply(format_duration)
    st.dataframe(pred_display[["PREDICTION_ID", "ROUTE", "HOUR", "DAY_TYPE", "PREDICTED_DELAY", "RISK_LEVEL", "MODEL_NAME"]], use_container_width=True)

with tab3:
    st.subheader("Backup Bus Dispatch")
    users_df = pd.read_sql("SELECT USER_ID, USERNAME, ROLE_NAME FROM SYSTEM_USERS ORDER BY USER_ID", conn)
    open_alerts = pd.read_sql("SELECT ALERT_ID, ALERT_MSG FROM DELAY_ALERTS WHERE IS_RESOLVED = 'N' FETCH FIRST 25 ROWS ONLY", conn)
    fleet_df = pd.read_sql("SELECT VEHICLE_REF FROM BUS_FLEET WHERE STATUS = 'ACTIVE' ORDER BY VEHICLE_REF FETCH FIRST 50 ROWS ONLY", conn)

    user_choice = st.selectbox("Operator:", users_df["USERNAME"] + " (" + users_df["ROLE_NAME"] + ")")
    selected_user_id = int(users_df.loc[(users_df["USERNAME"] + " (" + users_df["ROLE_NAME"] + ")") == user_choice, "USER_ID"].values[0])

    alert_choice = st.selectbox("Active Delay Alert:", open_alerts["ALERT_ID"].astype(str) + " - " + open_alerts["ALERT_MSG"])
    selected_alert_id = int(alert_choice.split(" - ")[0])

    backup_veh = st.selectbox("Backup Vehicle:", fleet_df["VEHICLE_REF"])
    notes = st.text_input("Dispatch Notes:", value="Dispatched from Operations Center")

    if st.button("Dispatch Backup Bus", type="primary"):
        try:
            cur = conn.cursor()
            cur.callproc("PKG_SMART_TRANSIT.ASSIGN_BACKUP_BUS", [selected_alert_id, backup_veh, selected_user_id, notes])
            st.success(f"Backup bus {backup_veh} dispatched for Alert #{selected_alert_id}.")
        except Exception as e:
            clean_err = str(e).splitlines()[0]
            st.error(f"Dispatch Blocked: {clean_err}")

with tab4:
    st.subheader("Ask SmartTransit")
    st.caption("Connected via read-only Oracle user (SMARTTRANSIT_AI) — restricted strictly to approved views.")

    if "ai_query" not in st.session_state:
        st.session_state.ai_query = ""

    b1, b2, b3, b4 = st.columns(4)
    if b1.button("Worst delayed routes"):
        st.session_state.ai_query = "Which bus routes have the worst delays?"
    if b2.button("Top congested stops"):
        st.session_state.ai_query = "Show the top 5 congested stops"
    if b3.button("Routes + active alerts"):
        st.session_state.ai_query = "Combine delayed routes and active alerts"
    if b4.button("Critical alerts count"):
        st.session_state.ai_query = "How many critical alerts are active?"

    user_question = st.text_input(
        "Ask a question:",
        value=st.session_state.ai_query,
        placeholder="e.g., How delayed is route M1? or Show top 3 congested stops"
    )

    if st.button("Answer", type="primary") and user_question.strip():
        st.session_state.ai_query = user_question
        generated_sql, mode, fallback_msg = ai_ask_views(user_question, view_schema)

        if generated_sql is None:
            st.warning(fallback_msg)
        else:
            is_safe, msg = validate_view_only_sql(generated_sql)
            if not is_safe:
                st.error(msg)
            else:
                res_df = pd.read_sql(generated_sql, ai_conn)
                answer_text = format_natural_answer(res_df, mode)
                st.success(answer_text)
                with st.expander("View SQL & Data"):
                    st.code(generated_sql.strip(), language="sql")
                    display_df = res_df.copy()
                    for col in display_df.columns:
                        if "DELAY" in col.upper() and pd.api.types.is_numeric_dtype(display_df[col]):
                            display_df[col] = display_df[col].apply(format_duration)
                    st.dataframe(display_df, use_container_width=True)

ai_conn.close()
conn.close()
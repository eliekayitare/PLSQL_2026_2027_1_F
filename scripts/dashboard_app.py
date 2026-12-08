import os
import oracledb
import pandas as pd
import streamlit as st
from sklearn.ensemble import RandomForestRegressor

st.set_page_config(
    page_title="Rwanda EV Station & Energy Management System",
    page_icon="⚡",
    layout="wide"
)

DB_USER = os.getenv("ORACLE_USER", "lecturer")
DB_PASS = os.getenv("ORACLE_PASS", "auca2026")
DB_DSN  = os.getenv("ORACLE_DSN", "localhost:1521/XEPDB1")


@st.cache_data(ttl=120)
def load_readonly_data():
    with oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN) as conn:
        # 1. PL/SQL SYS_REFCURSOR KPI Report
        with conn.cursor() as cur:
            out_cursor = cur.var(oracledb.CURSOR)
            cur.callproc("pkg_energy_analytics.get_district_kpi_report", [out_cursor])
            ref_cur = out_cursor.getvalue()
            cols = [d[0].lower() for d in ref_cur.description]
            district_df = pd.DataFrame(ref_cur.fetchall(), columns=cols)

        # 2. Read-only sessions & weather join
        cur = conn.cursor()
        cur.execute("""
            SELECT
                cs.session_id,
                EXTRACT(HOUR FROM cs.start_time) AS start_hour,
                cs.energy_kwh,
                cs.electricity_cost_rwf,
                cs.service_charge_rwf,
                cs.actual_payment_rwf,
                c.connector_type,
                c.power_rating_kw,
                s.station_name,
                w.temperature_c,
                w.humidity_pct,
                w.precipitation_mm
            FROM charging_sessions cs
            JOIN chargers c                  ON c.charger_id = cs.charger_id
            JOIN stations s                  ON s.station_id = c.station_id
            LEFT JOIN session_weather_logs w ON w.session_id = cs.session_id
            WHERE cs.session_status = 'COMPLETED'
        """)
        sess_cols = [d[0].lower() for d in cur.description]
        sessions_df = pd.DataFrame(cur.fetchall(), columns=sess_cols)

        # 3. Fault incidents summary
        cur.execute("""
            SELECT fault_category, resolution_status, COUNT(*) AS incident_count
            FROM fault_incidents
            GROUP BY fault_category, resolution_status
            ORDER BY incident_count DESC
        """)
        faults_df = pd.DataFrame(cur.fetchall(), columns=["fault_category", "resolution_status", "incident_count"])

        # 4. Recent PL/SQL Trigger Audit & Overload Alerts
        cur.execute("""
            SELECT *
            FROM audit_history
            ORDER BY audit_id DESC
            FETCH FIRST 10 ROWS ONLY
        """)
        audit_cols = [d[0].lower() for d in cur.description]
        audit_df = pd.DataFrame(cur.fetchall(), columns=audit_cols)

        cur.execute("""
            SELECT alert_id, station_id, alert_type, load_pct, alert_message, alert_status
            FROM energy_alerts
            ORDER BY alert_id DESC
            FETCH FIRST 10 ROWS ONLY
        """)
        alerts_df = pd.DataFrame(cur.fetchall(), columns=["alert_id", "station_id", "alert_type", "load_pct", "alert_message", "alert_status"])

    return district_df, sessions_df, faults_df, audit_df, alerts_df


@st.cache_resource
def fit_forecaster(sessions_df):
    hourly_station = sessions_df.groupby(
        ["station_name", "start_hour", "power_rating_kw"]
    ).agg(
        avg_temp=("temperature_c", "mean"),
        avg_humidity=("humidity_pct", "mean"),
        avg_precip=("precipitation_mm", "mean"),
        total_kwh=("energy_kwh", "sum"),
        sessions=("session_id", "count")
    ).reset_index()

    features = ["start_hour", "power_rating_kw", "avg_temp", "avg_humidity", "avg_precip", "sessions"]
    X = hourly_station[features].fillna(0)
    y = hourly_station["total_kwh"]
    model = RandomForestRegressor(n_estimators=150, random_state=42)
    model.fit(X, y)
    return model


def answer_readonly_question(question, district_df, sessions_df, faults_df, alerts_df):
    q = question.lower().strip()
    total_sessions = len(sessions_df)
    total_kwh = sessions_df["energy_kwh"].sum()
    total_rev = sessions_df["actual_payment_rwf"].sum()
    avg_kwh = sessions_df["energy_kwh"].mean()

    hourly = sessions_df.groupby("start_hour")["energy_kwh"].sum()
    peak_hour = int(hourly.idxmax())
    peak_kwh = hourly.max()

    if any(k in q for k in ["revenue", "money", "rwf", "income", "earn", "tariff"]):
        return (
            f"**Total Charging Revenue:** **{total_rev:,.2f} RWF** across **{total_sessions:,}** completed sessions "
            f"(average **{total_rev / max(total_sessions, 1):,.2f} RWF** per session). "
            f"All amounts were converted from CNY at `1 CNY = 190 RWF` inside `PKG_ETL_CLEANING`."
        )
    if any(k in q for k in ["peak", "hour", "time", "busy", "demand"]):
        return (
            f"**Peak Charging Demand:** Hour **{peak_hour:02d}:00** recorded the highest cumulative demand at "
            f"**{peak_kwh:,.2f} kWh**. Kigali's evening peak tariff multiplier (`18:00–21:59`) is enforced automatically "
            f"inside `PKG_STATION_OPERATIONS.COMPLETE_CHARGING_SESSION`."
        )
    if any(k in q for k in ["fault", "error", "broken", "incident", "maintenance"]):
        top_fault = faults_df.iloc[0] if not faults_df.empty else None
        total_faults = int(faults_df["incident_count"].sum()) if not faults_df.empty else 0
        detail = f"Top category: **{top_fault['fault_category']}** ({int(top_fault['incident_count']):,} incidents)." if top_fault is not None else ""
        return f"**Fault Incidents Summary:** **{total_faults:,}** fault incidents extracted during ETL. {detail}"
    if any(k in q for k in ["overload", "grid", "alert", "85%", "capacity"]):
        return (
            f"**Grid Load Protection:** `TRG_STATION_LOAD_GUARD` automatically blocks loads >100% of station max capacity "
            f"(`ORA-20010`) and logs an `OVERLOAD_WARNING` at **>=85%**. Currently **{len(alerts_df)}** grid alerts are recorded."
        )
    return (
        f"**System Snapshot:** **{total_sessions:,}** clean sessions delivered **{total_kwh:,.2f} kWh** "
        f"(avg **{avg_kwh:.2f} kWh/session**) generating **{total_rev:,.2f} RWF**. "
        f"Ask me about **revenue**, **peak hours**, **fault incidents**, or **grid overload alerts**."
    )


st.title("⚡ Rwanda Electric Vehicle Station & Energy Management System")
st.caption("INSY 8311 Database Development with PL/SQL | Student: Cynthia Uwase (29582) | Read-Only Analytics & AI Q&A")

district_df, sessions_df, faults_df, audit_df, alerts_df = load_readonly_data()

# Top KPI Cards
c1, c2, c3, c4 = st.columns(4)
c1.metric("Clean Sessions Loaded", f"{len(sessions_df):,}")
c2.metric("Total Energy Delivered", f"{sessions_df['energy_kwh'].sum():,.1f} kWh")
c3.metric("Total Revenue (RWF)", f"{sessions_df['actual_payment_rwf'].sum():,.0f} RWF")
c4.metric("Extracted Fault Incidents", f"{int(faults_df['incident_count'].sum()):,}")

st.divider()

tab1, tab2, tab3, tab4 = st.tabs([
    "📊 Energy & District Analytics",
    "🔮 Grid Demand Forecaster",
    "🤖 Read-Only AI Q&A Assistant",
    "🛡️ PL/SQL Audit & Overload Logs"
])

with tab1:
    col_a, col_b = st.columns(2)
    with col_a:
        st.subheader("Hourly Energy Demand (kWh)")
        hourly_chart = sessions_df.groupby("start_hour")["energy_kwh"].sum()
        st.bar_chart(hourly_chart)
    with col_b:
        st.subheader("Energy by Connector Type (kWh)")
        conn_chart = sessions_df.groupby("connector_type")["energy_kwh"].sum()
        st.bar_chart(conn_chart)

    st.subheader("PL/SQL Package Report: PKG_ENERGY_ANALYTICS.GET_DISTRICT_KPI_REPORT")
    st.dataframe(district_df, use_container_width=True)

with tab2:
    st.subheader("Station Hourly Load Predictor & 85% Overload Guard Simulator")
    model = fit_forecaster(sessions_df)

    s1, s2, s3 = st.columns(3)
    sim_hour = s1.slider("Hour of Day (0–23)", 0, 23, 19)
    sim_sessions = s2.slider("Concurrent Hourly Sessions", 1, 25, 10)
    sim_power = s3.selectbox("Charger Rating (kW)", [22.0, 50.0], index=1)

    w1, w2, w3 = st.columns(3)
    sim_temp = w1.number_input("Temperature (°C)", value=24.0)
    sim_hum = w2.number_input("Humidity (%)", value=65.0)
    sim_precip = w3.number_input("Precipitation (mm)", value=0.5)

    pred_kwh = model.predict(pd.DataFrame([{
        "start_hour": sim_hour,
        "power_rating_kw": sim_power,
        "avg_temp": sim_temp,
        "avg_humidity": sim_hum,
        "avg_precip": sim_precip,
        "sessions": sim_sessions
    }]))[0]

    load_pct = (pred_kwh / 300.0) * 100
    st.metric("Predicted Hourly Station Load", f"{pred_kwh:.2f} kWh", f"{load_pct:.1f}% of 300 kW Max Capacity")
    if load_pct >= 100:
        st.error("CRITICAL: Exceeds 100% Station Capacity — TRG_STATION_LOAD_GUARD would block new sessions (ORA-20010).")
    elif load_pct >= 85:
        st.warning("WARNING: Crosses 85% Grid Threshold — TRG_STATION_LOAD_GUARD triggers an OVERLOAD_WARNING alert.")
    else:
        st.success("SAFE: Operating below the 85% grid overload threshold.")

with tab3:
    st.subheader("Read-Only Natural Language Q&A (Grounded in Oracle Metrics)")
    user_q = st.text_input(
        "Ask a question about the Rwanda EV dataset:",
        placeholder="e.g., What is the total revenue in RWF and when is peak demand?"
    )
    if user_q:
        st.info(answer_readonly_question(user_q, district_df, sessions_df, faults_df, alerts_df))

with tab4:
    st.subheader("Fault Incidents Breakdown")
    st.dataframe(faults_df, use_container_width=True)
    st.subheader("Recent PL/SQL Trigger Audit History (AUDIT_HISTORY)")
    st.dataframe(audit_df, use_container_width=True)
    st.subheader("Grid Overload Alerts (ENERGY_ALERTS)")
    st.dataframe(alerts_df, use_container_width=True)
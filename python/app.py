import streamlit as st
import oracledb
import pandas as pd

st.set_page_config(page_title="Smart Transit Operations Center", layout="wide")

DB_USER = "smarttransit"
DB_PASSWORD = "Transit2026#"
DB_DSN = "localhost:1521/XEPDB1"

def get_conn():
    return oracledb.connect(user=DB_USER, password=DB_PASSWORD, dsn=DB_DSN)

st.title("Smart Transit: Bus Route Delay Tracking & Demand System")
st.caption("Connected live to Oracle Database 21c XE (SMARTTRANSIT Schema)")

conn = get_conn()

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
c2.metric("Network Mean Delay", f"{kpi_df['AVG_DELAY'][0]} mins")
c3.metric("Active Unresolved Alerts", f"{int(kpi_df['OPEN_ALERTS'][0]):,}")
c4.metric("Backup Buses Dispatched", f"{int(kpi_df['DISPATCHES'][0]):,}")

tab1, tab2, tab3 = st.tabs(["Route Performance & Alerts", "ML Delay & Demand Predictions", "Role-Based Officer Dispatch"])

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
        st.dataframe(routes_df, use_container_width=True)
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
    st.dataframe(pred_df, use_container_width=True)

with tab3:
    st.subheader("Live PL/SQL Role-Based Dispatch Action (PKG_SMART_TRANSIT.ASSIGN_BACKUP_BUS)")
    users_df = pd.read_sql("SELECT USER_ID, USERNAME, ROLE_NAME FROM SYSTEM_USERS ORDER BY USER_ID", conn)
    open_alerts = pd.read_sql("SELECT ALERT_ID, ALERT_MSG FROM DELAY_ALERTS WHERE IS_RESOLVED = 'N' FETCH FIRST 25 ROWS ONLY", conn)

    user_choice = st.selectbox("Select Active Operator Role:", users_df["USERNAME"] + " (" + users_df["ROLE_NAME"] + ")")
    selected_user_id = int(users_df.loc[(users_df["USERNAME"] + " (" + users_df["ROLE_NAME"] + ")") == user_choice, "USER_ID"].values[0])

    alert_choice = st.selectbox("Select Unresolved Alert:", open_alerts["ALERT_ID"].astype(str) + " - " + open_alerts["ALERT_MSG"])
    selected_alert_id = int(alert_choice.split(" - ")[0])

    backup_veh = st.text_input("Backup Bus Vehicle ID:", value="NYCT_512")
    notes = st.text_input("Dispatch Notes:", value="Dispatched via Streamlit Control Center")

    if st.button("Execute PL/SQL Backup Dispatch"):
        try:
            cur = conn.cursor()
            cur.callproc("PKG_SMART_TRANSIT.ASSIGN_BACKUP_BUS", [selected_alert_id, backup_veh, selected_user_id, notes])
            st.success(f"Success! Backup bus {backup_veh} dispatched for Alert #{selected_alert_id} and logged in AUDIT_HISTORY.")
        except Exception as e:
            st.error(f"Oracle PL/SQL Rule Enforced: {e}")

conn.close()
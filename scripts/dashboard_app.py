import os
import oracledb
import pandas as pd
import streamlit as st
from sklearn.ensemble import RandomForestRegressor

st.set_page_config(
    page_title="RwandaEV — Smart Charging & Energy Portal",
    page_icon="⚡",
    layout="wide"
)

DB_USER = os.getenv("ORACLE_USER", "lecturer")
DB_PASS = os.getenv("ORACLE_PASS", "auca2026")
DB_DSN  = os.getenv("ORACLE_DSN", "localhost:1521/XEPDB1")


def get_conn():
    return oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)


def load_dashboard_data():
    with get_conn() as conn:
        with conn.cursor() as cur:
            out_cursor = cur.var(oracledb.CURSOR)
            cur.callproc("pkg_energy_analytics.get_district_kpi_report", [out_cursor])
            ref_cur = out_cursor.getvalue()
            cols = [d[0].lower() for d in ref_cur.description]
            district_df = pd.DataFrame(ref_cur.fetchall(), columns=cols)

        cur = conn.cursor()
        cur.execute("""
            SELECT
                cs.session_id,
                EXTRACT(HOUR FROM cs.start_time) AS start_hour,
                cs.energy_kwh,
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

        cur.execute("""
            SELECT fault_category, resolution_status, COUNT(*) AS incident_count
            FROM fault_incidents
            GROUP BY fault_category, resolution_status
            ORDER BY incident_count DESC
        """)
        faults_df = pd.DataFrame(cur.fetchall(), columns=["fault_category", "resolution_status", "incident_count"])

        cur.execute("""
            SELECT *
            FROM audit_history
            ORDER BY audit_id DESC
            FETCH FIRST 12 ROWS ONLY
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


def answer_readonly_question(question, sessions_df, faults_df, alerts_df):
    q = question.lower().strip()
    total_sessions = len(sessions_df)
    total_kwh = sessions_df["energy_kwh"].sum()
    total_rev = sessions_df["actual_payment_rwf"].sum()
    hourly = sessions_df.groupby("start_hour")["energy_kwh"].sum()
    peak_hour = int(hourly.idxmax())

    if any(k in q for k in ["revenue", "money", "rwf", "income", "tariff"]):
        return f"**Total Revenue:** **{total_rev:,.2f} RWF** across **{total_sessions:,}** completed sessions (`1 CNY = 190 RWF` enforced in `PKG_ETL_CLEANING`)."
    if any(k in q for k in ["peak", "hour", "time", "demand"]):
        return f"**Peak Charging Hour:** **{peak_hour:02d}:00** ({hourly.max():,.1f} kWh). Kigali evening peak multiplier applies between **18:00 and 21:59**."
    if any(k in q for k in ["fault", "error", "incident"]):
        return f"**Fault Incidents:** **{int(faults_df['incident_count'].sum()):,}** incidents logged. Top category: **{faults_df.iloc[0]['fault_category']}**."
    if any(k in q for k in ["overload", "grid", "alert", "85%"]):
        return f"**Grid Guard:** `TRG_STATION_LOAD_GUARD` blocks >100% load (`ORA-20010`) and raises warnings at >=85%. **{len(alerts_df)}** alerts logged."
    return f"**System Summary:** **{total_sessions:,}** sessions delivered **{total_kwh:,.1f} kWh** generating **{total_rev:,.0f} RWF**."


# ============================================================================
# HEADER & LIVE METRICS
# ============================================================================
st.title("⚡ RwandaEV — Smart Charging & Energy Portal")
st.caption("INSY 8311 Database Development with PL/SQL | Cynthia Uwase (29582) | Oracle PL/SQL Engine + Web Portal")

district_df, sessions_df, faults_df, audit_df, alerts_df = load_dashboard_data()

c1, c2, c3, c4 = st.columns(4)
c1.metric("Completed Sessions", f"{len(sessions_df):,}")
c2.metric("Total Energy Delivered", f"{sessions_df['energy_kwh'].sum():,.1f} kWh")
c3.metric("Total Revenue (RWF)", f"{sessions_df['actual_payment_rwf'].sum():,.0f} RWF")
c4.metric("Fault Incidents Tracked", f"{int(faults_df['incident_count'].sum()):,}")

st.divider()

tab_portal, tab_analytics, tab_forecast, tab_ai, tab_audit = st.tabs([
    "🚗 EV Driver Portal & Station Finder",
    "📊 Energy & District Analytics",
    "🔮 Grid Demand Forecaster",
    "🤖 Read-Only AI Q&A",
    "🛡️ PL/SQL Triggers & Audit Logs"
])

# ============================================================================
# TAB 1: EV DRIVER WEBSITE PORTAL (ENTER DETAILS -> FIND STATION -> CHARGE)
# ============================================================================
with tab_portal:
    left_col, right_col = st.columns([1, 1.5])

    with left_col:
        st.subheader("1. Enter Driver & Vehicle Details")
        with st.form("driver_checkin_form"):
            full_name = st.text_input("Full Name", value="Jean Paul Habimana")
            email = st.text_input("Email Address", value="jeanpaul@rwandaev.rw")
            phone_rw = st.text_input("Rwanda Phone (+250)", value="+250788123456")
            district_choice = st.selectbox(
                "Your Current District",
                ["Nyarugenge", "Gasabo", "Kicukiro", "Musanze", "Rubavu"]
            )
            plate_no = st.text_input("EV License Plate", value="RAE 412B")
            veh_model = st.selectbox("Vehicle Model", ["BYD Atto 3", "Volkswagen ID.4", "Hyundai Kona Electric", "Ampersand E-Moto"])
            veh_type = "MOTO" if "Moto" in veh_model else "CAR"

            submitted = st.form_submit_button("🔍 Check In & Find Nearest Stations", use_container_width=True)

        if submitted:
            try:
                with get_conn() as conn:
                    with conn.cursor() as cur:
                        u_id = cur.var(int)
                        v_id = cur.var(int)
                        w_bal = cur.var(float)
                        cur.callproc("pkg_driver_portal.register_or_login_driver", [
                            full_name, email, phone_rw, plate_no, veh_model, veh_type,
                            u_id, v_id, w_bal
                        ])
                        st.session_state["driver"] = {
                            "user_id": u_id.getvalue(),
                            "vehicle_id": v_id.getvalue(),
                            "wallet_rwf": w_bal.getvalue(),
                            "name": full_name,
                            "district": district_choice,
                            "plate": plate_no,
                            "model": veh_model
                        }
                st.success(f"Welcome {full_name}! Wallet Balance: {st.session_state['driver']['wallet_rwf']:,.0f} RWF")
            except oracledb.DatabaseError as e:
                st.error(f"Oracle PL/SQL Error: {e}")

        if "driver" in st.session_state:
            drv = st.session_state["driver"]
            st.info(
                f"**Active Driver Profile**\n\n"
                f"- **Driver ID:** `{drv['user_id']}` | **Vehicle:** {drv['model']} (`{drv['plate']}`)\n"
                f"- **Location:** {drv['district']} | **Wallet Balance:** **{drv['wallet_rwf']:,.2f} RWF**"
            )

    with right_col:
        selected_district = st.session_state["driver"]["district"] if "driver" in st.session_state else "Nyarugenge"
        st.subheader(f"2. Nearest Charging Stations near {selected_district}")

        with get_conn() as conn:
            with conn.cursor() as cur:
                st_cur = cur.var(oracledb.CURSOR)
                cur.callproc("pkg_driver_portal.get_nearest_stations", [selected_district, st_cur])
                rc = st_cur.getvalue()
                st_cols = [d[0].lower() for d in rc.description]
                stations_df = pd.DataFrame(rc.fetchall(), columns=st_cols)

        st.dataframe(
            stations_df[["station_id", "station_name", "district_name", "estimated_distance", "available_chargers", "total_chargers", "load_pct"]],
            use_container_width=True,
            hide_index=True
        )

        st.subheader("3. Start or Complete Live Charging Session (Oracle PL/SQL)")
        if "driver" not in st.session_state:
            st.warning("👈 Enter your details on the left and click **Check In & Find Nearest Stations** to unlock live charging.")
        else:
            drv = st.session_state["driver"]
            chosen_station_id = st.selectbox(
                "Select Station",
                options=stations_df["station_id"].tolist(),
                format_func=lambda sid: f"Station #{sid} — {stations_df.loc[stations_df['station_id']==sid, 'station_name'].values[0]}"
            )

            # Fetch available chargers at chosen station
            with get_conn() as conn:
                cur = conn.cursor()
                cur.execute("""
                    SELECT charger_id, charger_code, connector_type, power_rating_kw, charger_status
                    FROM chargers
                    WHERE station_id = :sid
                    ORDER BY charger_id
                """, {"sid": int(chosen_station_id)})
                chg_df = pd.DataFrame(cur.fetchall(), columns=["charger_id", "charger_code", "connector_type", "power_rating_kw", "charger_status"])

            avail_chg = chg_df[chg_df["charger_status"] == "AVAILABLE"]
            if avail_chg.empty:
                st.error("No AVAILABLE chargers at this station right now. Select another station.")
            else:
                chosen_chg_id = st.selectbox(
                    "Select Available Charger",
                    options=avail_chg["charger_id"].tolist(),
                    format_func=lambda cid: (
                        f"{avail_chg.loc[avail_chg['charger_id']==cid, 'charger_code'].values[0]} "
                        f"({avail_chg.loc[avail_chg['charger_id']==cid, 'connector_type'].values[0]} — "
                        f"{avail_chg.loc[avail_chg['charger_id']==cid, 'power_rating_kw'].values[0]} kW)"
                    )
                )

                if "active_session_id" not in st.session_state:
                    if st.button("⚡ Start Charging Session Now", type="primary"):
                        try:
                            with get_conn() as conn:
                                with conn.cursor() as cur:
                                    sess_out = cur.var(int)
                                    cur.callproc("pkg_station_operations.start_charging_session", [
                                        int(drv["user_id"]), int(drv["vehicle_id"]), int(chosen_chg_id), sess_out
                                    ])
                                    st.session_state["active_session_id"] = sess_out.getvalue()
                            st.success(f"Session #{st.session_state['active_session_id']} started! Charger marked OCCUPIED via TRG_SESSION_LIFECYCLE.")
                            st.rerun()
                        except oracledb.DatabaseError as e:
                            st.error(f"Blocked by Oracle PL/SQL Rule: {e}")
                else:
                    active_sid = st.session_state["active_session_id"]
                    st.warning(f"🔌 **Charging in Progress — Session #{active_sid}**")
                    kwh_delivered = st.slider("Simulated Energy Delivered (kWh)", 2.0, 60.0, 15.5)
                    if st.button("✅ Stop Charging & Pay Bill (RWF)", type="primary"):
                        try:
                            with get_conn() as conn:
                                with conn.cursor() as cur:
                                    billed_out = cur.var(float)
                                    cur.callproc("pkg_station_operations.complete_charging_session", [
                                        int(active_sid), float(kwh_delivered), 1, 0, billed_out
                                    ])
                                    total_paid = billed_out.getvalue()
                                    cur.execute("SELECT wallet_balance_rwf FROM users WHERE user_id = :u", {"u": int(drv["user_id"])})
                                    st.session_state["driver"]["wallet_rwf"] = cur.fetchone()[0]
                            del st.session_state["active_session_id"]
                            st.success(f"Session #{active_sid} Completed! Total Paid: **{total_paid:,.2f} RWF**. Charger released to AVAILABLE.")
                            st.rerun()
                        except oracledb.DatabaseError as e:
                            st.error(f"Oracle PL/SQL Error: {e}")

# ============================================================================
# TAB 2: ANALYTICS
# ============================================================================
with tab_analytics:
    col_a, col_b = st.columns(2)
    with col_a:
        st.subheader("Hourly Energy Demand (kWh)")
        st.bar_chart(sessions_df.groupby("start_hour")["energy_kwh"].sum())
    with col_b:
        st.subheader("Energy by Connector Type (kWh)")
        st.bar_chart(sessions_df.groupby("connector_type")["energy_kwh"].sum())
    st.subheader("PL/SQL Report: PKG_ENERGY_ANALYTICS.GET_DISTRICT_KPI_REPORT")
    st.dataframe(district_df, use_container_width=True)

# ============================================================================
# TAB 3: DEMAND FORECASTER
# ============================================================================
with tab_forecast:
    st.subheader("Station Hourly Load Predictor & 85% Overload Guard Simulator")
    model = fit_forecaster(sessions_df)
    s1, s2, s3 = st.columns(3)
    sim_hour = s1.slider("Hour of Day (0–23)", 0, 23, 19)
    sim_sessions = s2.slider("Concurrent Hourly Sessions", 1, 25, 10)
    sim_power = s3.selectbox("Charger Rating (kW)", [22.0, 50.0], index=1)

    pred_kwh = model.predict(pd.DataFrame([{
        "start_hour": sim_hour,
        "power_rating_kw": sim_power,
        "avg_temp": 24.0,
        "avg_humidity": 65.0,
        "avg_precip": 0.5,
        "sessions": sim_sessions
    }]))[0]

    load_pct = (pred_kwh / 300.0) * 100
    st.metric("Predicted Hourly Station Load", f"{pred_kwh:.2f} kWh", f"{load_pct:.1f}% of 300 kW Max Capacity")
    if load_pct >= 85:
        st.warning("WARNING: Crosses 85% Grid Threshold — TRG_STATION_LOAD_GUARD triggers an OVERLOAD_WARNING alert.")
    else:
        st.success("SAFE: Operating below the 85% grid overload threshold.")

# ============================================================================
# TAB 4: READ-ONLY AI Q&A
# ============================================================================
with tab_ai:
    st.subheader("Read-Only Natural Language Q&A")
    user_q = st.text_input("Ask a question about revenue, peak hours, faults, or grid alerts:")
    if user_q:
        st.info(answer_readonly_question(user_q, sessions_df, faults_df, alerts_df))

# ============================================================================
# TAB 5: PL/SQL TRIGGERS & AUDIT LOGS
# ============================================================================
with tab_audit:
    st.subheader("Live PL/SQL Trigger Audit Trail (AUDIT_HISTORY)")
    st.dataframe(audit_df, use_container_width=True)
    st.subheader("Grid Overload Alerts (ENERGY_ALERTS)")
    st.dataframe(alerts_df, use_container_width=True)
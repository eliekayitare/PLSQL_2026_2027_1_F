import os
from datetime import datetime, timedelta
import oracledb
import pandas as pd
import streamlit as st
from sklearn.ensemble import RandomForestRegressor

st.set_page_config(
    page_title="RwandaEV — Smart Charging & Energy Platform",
    page_icon="⚡",
    layout="wide"
)

DB_USER = os.getenv("ORACLE_USER", "lecturer")
DB_PASS = os.getenv("ORACLE_PASS", "auca2026")
DB_DSN  = os.getenv("ORACLE_DSN", "localhost:1521/XEPDB1")


def get_conn():
    return oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)


def load_system_data():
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

        cur.execute("SELECT * FROM audit_history ORDER BY audit_id DESC FETCH FIRST 15 ROWS ONLY")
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
    features = ["start_hour", "power_rating_kw", "avg_temp", "avg_humidity", "avg_precip", "sessions"]
    if sessions_df is not None and not sessions_df.empty:
        hourly_station = sessions_df.groupby(
            ["station_name", "start_hour", "power_rating_kw"]
        ).agg(
            avg_temp=("temperature_c", "mean"),
            avg_humidity=("humidity_pct", "mean"),
            avg_precip=("precipitation_mm", "mean"),
            total_kwh=("energy_kwh", "sum"),
            sessions=("session_id", "count")
        ).reset_index()
    else:
        hourly_station = pd.DataFrame(columns=features + ["total_kwh"])

    if hourly_station.empty:
        hourly_station = pd.DataFrame([
            {"start_hour": 8,  "power_rating_kw": 22.0, "avg_temp": 22.0, "avg_humidity": 65.0, "avg_precip": 0.0, "sessions": 3, "total_kwh": 42.0},
            {"start_hour": 14, "power_rating_kw": 50.0, "avg_temp": 25.0, "avg_humidity": 55.0, "avg_precip": 0.0, "sessions": 5, "total_kwh": 115.0},
            {"start_hour": 19, "power_rating_kw": 50.0, "avg_temp": 20.0, "avg_humidity": 70.0, "avg_precip": 1.2, "sessions": 8, "total_kwh": 190.0},
        ])

    X = hourly_station[features].fillna(0)
    y = hourly_station["total_kwh"]
    model = RandomForestRegressor(n_estimators=150, random_state=42)
    model.fit(X, y)
    return model


def answer_readonly_question(question, sessions_df, faults_df, alerts_df):
    q = question.lower().strip()
    if sessions_df is None or sessions_df.empty:
        return "No completed charging sessions are currently committed in Oracle. Run your ETL load (and `COMMIT;`) or complete a live session in Tab 1 first."

    total_sessions = len(sessions_df)
    total_kwh = sessions_df["energy_kwh"].sum()
    total_rev = sessions_df["actual_payment_rwf"].sum()
    hourly = sessions_df.groupby("start_hour")["energy_kwh"].sum()
    peak_hour = int(hourly.idxmax()) if not hourly.empty else 18

    if any(k in q for k in ["revenue", "money", "rwf", "income", "tariff"]):
        return f"**Total Revenue:** **{total_rev:,.2f} RWF** across **{total_sessions:,}** completed sessions (`1 CNY = 190 RWF` enforced in `PKG_ETL_CLEANING`)."
    if any(k in q for k in ["peak", "hour", "time", "demand"]):
        return f"**Peak Charging Hour:** **{peak_hour:02d}:00** ({hourly.max():,.1f} kWh). Kigali evening peak surcharge (+20%) applies between **18:00 and 21:00**."
    if any(k in q for k in ["fault", "error", "incident"]):
        if faults_df is None or faults_df.empty:
            return "**Fault Incidents:** **0** open fault incidents currently logged in `FAULT_INCIDENTS`."
        return f"**Fault Incidents:** **{int(faults_df['incident_count'].sum()):,}** incidents logged. Top category: **{faults_df.iloc[0]['fault_category']}**."
    if any(k in q for k in ["overload", "grid", "alert", "85%"]):
        return f"**Grid Guard:** `TRG_STATION_LOAD_GUARD` blocks >100% load (`ORA-20010`) and raises warnings at ≥85%. **{len(alerts_df)}** alerts logged."
    return f"**System Summary:** **{total_sessions:,}** sessions delivered **{total_kwh:,.1f} kWh** generating **{total_rev:,.0f} RWF**."


# ============================================================================
# LOGIN GATE (USERNAME + ROLE + PASSWORD) & LOGOUT
# ============================================================================
ROLE_PASSWORDS = {
    "User / Rider": "rider2026",
    "Station Operator": "operator2026",
    "Admin": "admin2026",
}

st.title("⚡ RwandaEV — Smart Charging & Energy Management Platform")
st.caption("INSY 8311 Database Development with PL/SQL | Cynthia Uwase (29582) | Role-Based Web Portal & PL/SQL Rule Engine")

if "auth_user" not in st.session_state:
    _, login_col, _ = st.columns([1, 1.2, 1])
    with login_col:
        st.subheader("🔐 Portal Login")
        with st.form("portal_login_form"):
            username_input = st.text_input("Username", placeholder="Enter your username (e.g. Jean Paul)")
            selected_role = st.selectbox("Select Role", list(ROLE_PASSWORDS.keys()))
            entered_pass = st.text_input("Password", type="password", placeholder="Enter role password")
            submitted = st.form_submit_button("Log In", type="primary", use_container_width=True)

        if submitted:
            if not username_input.strip():
                st.error("Please enter your username.")
            elif entered_pass == ROLE_PASSWORDS[selected_role]:
                st.session_state["auth_user"] = {
                    "username": username_input.strip(),
                    "role": selected_role,
                }
                if "rider" not in st.session_state:
                    try:
                        with get_conn() as conn:
                            with conn.cursor() as cur:
                                u_id = cur.var(int)
                                v_id = cur.var(int)
                                w_bal = cur.var(float)
                                acc_st = cur.var(str)
                                cur.callproc("pkg_rwandaev_portal.register_or_login_driver", [
                                    "Jean Paul Habimana", "jeanpaul@rwandaev.rw", "+250788123456",
                                    "RAE 412B", "BYD Atto 3", "CAR",
                                    u_id, v_id, w_bal, acc_st
                                ])
                            conn.commit()
                            st.session_state["rider"] = {
                                "user_id": u_id.getvalue(),
                                "vehicle_id": v_id.getvalue(),
                                "wallet_rwf": w_bal.getvalue(),
                                "status": acc_st.getvalue(),
                                "name": username_input.strip(),
                                "district": "Nyarugenge",
                                "plate": "RAE 412B"
                            }
                    except Exception:
                        pass
                st.rerun()
            else:
                st.error("Invalid password for the selected role.")

        with st.expander("Role Passwords"):
            st.markdown(
                "- **User / Rider:** `rider2026`\n"
                "- **Station Operator:** `operator2026`\n"
                "- **Admin:** `admin2026`"
            )
    st.stop()

# ============================================================================
# HEADER & LIVE SYSTEM METRICS
# ============================================================================
auth_user = st.session_state["auth_user"]
auth_role = auth_user["role"]

bar_left, bar_right = st.columns([4, 1])
bar_left.success(f"Logged in as **{auth_user['username']}** (`{auth_role}`)")
if bar_right.button("🚪 Log Out", use_container_width=True):
    for key in ["auth_user", "rider", "active_booking_id"]:
        st.session_state.pop(key, None)
    st.rerun()

district_df, sessions_df, faults_df, audit_df, alerts_df = load_system_data()

if sessions_df.empty:
    st.warning("⚠️ `CHARGING_SESSIONS` currently has 0 committed `COMPLETED` rows in Oracle. Run your ETL script in SQL Developer and execute `COMMIT;` so historical metrics populate.")

m1, m2, m3, m4 = st.columns(4)
m1.metric("Completed Sessions", f"{len(sessions_df):,}")
m2.metric("Total Energy Delivered", f"{sessions_df['energy_kwh'].sum() if not sessions_df.empty else 0.0:,.1f} kWh")
m3.metric("Total Revenue (RWF)", f"{sessions_df['actual_payment_rwf'].sum() if not sessions_df.empty else 0.0:,.0f} RWF")
m4.metric("Maintenance / Fault Logs", f"{int(faults_df['incident_count'].sum()) if not faults_df.empty else 0:,}")

st.divider()

if auth_role == "User / Rider":
    tab_rider, tab_analytics = st.tabs([
        "🚗 1. Rider / Driver Portal",
        "📊 4. District Revenue & AI Q&A"
    ])
    tab_operator = tab_admin = tab_forecast = None
elif auth_role == "Station Operator":
    tab_operator, tab_analytics, tab_forecast = st.tabs([
        "🔧 2. Station Operator Console",
        "📊 4. District Revenue & AI Q&A",
        "🛡️ 5. System Logs & Overload Guard"
    ])
    tab_rider = tab_admin = None
else:
    tab_rider, tab_operator, tab_admin, tab_analytics, tab_forecast = st.tabs([
        "🚗 1. Rider / Driver Portal",
        "🔧 2. Station Operator Console",
        "👑 3. Admin Governance & Tariffs",
        "📊 4. District Revenue & AI Q&A",
        "🛡️ 5. System Logs & Overload Guard"
    ])

# ============================================================================
# TAB 1: ROLE 1 — RIDER / DRIVER PORTAL (RULES 1, 2, 3, 4, 5, 6)
# ============================================================================
if tab_rider is not None:
    with tab_rider:
        c_left, c_right = st.columns([1, 1.5])

        with c_left:
            st.subheader("Rider Registration & Wallet")
            with st.form("rider_form"):
                r_name = st.text_input("Full Name", value=auth_user["username"])
                r_email = st.text_input("Email Address", value="jeanpaul@rwandaev.rw")
                r_phone = st.text_input("Phone (+250)", value="+250788123456")
                r_district = st.selectbox(
                    "Current District",
                    [
                        "Nyarugenge", "Gasabo", "Kicukiro",
                        "Musanze", "Rubavu", "Huye",
                        "Muhanga", "Rwamagana", "Kayonza", "Rusizi"
                    ]
                )
                r_plate = st.text_input("EV Plate Number", value="RAE 412B")
                r_model = st.selectbox("EV Model", ["BYD Atto 3", "Volkswagen ID.4", "Ampersand E-Moto"])
                r_type = "MOTO" if "Moto" in r_model else "CAR"
                btn_login = st.form_submit_button("🔍 Register / Check In & Find Stations", use_container_width=True)

            if btn_login:
                try:
                    with get_conn() as conn:
                        with conn.cursor() as cur:
                            u_id = cur.var(int)
                            v_id = cur.var(int)
                            w_bal = cur.var(float)
                            acc_st = cur.var(str)
                            cur.callproc("pkg_rwandaev_portal.register_or_login_driver", [
                                r_name, r_email, r_phone, r_plate, r_model, r_type,
                                u_id, v_id, w_bal, acc_st
                            ])
                        conn.commit()
                        st.session_state["rider"] = {
                            "user_id": u_id.getvalue(),
                            "vehicle_id": v_id.getvalue(),
                            "wallet_rwf": w_bal.getvalue(),
                            "status": acc_st.getvalue(),
                            "name": r_name,
                            "district": r_district,
                            "plate": r_plate
                        }
                    st.success(f"Checked in: {r_name} (Status: {st.session_state['rider']['status']})")
                except oracledb.DatabaseError as e:
                    st.error(f"Oracle PL/SQL Error: {e}")

            if "rider" in st.session_state:
                rd = st.session_state["rider"]
                st.info(
                    f"**Rider ID:** `{rd['user_id']}` | **Account:** `{rd['status']}`\n\n"
                    f"**Wallet Balance:** **{rd['wallet_rwf']:,.2f} RWF** *(Rule 1 requires ≥ 1,000 RWF)*"
                )

                if st.button("🧪 Simulate Low Wallet (< 1,000 RWF) to Test Rule 1"):
                    with get_conn() as conn:
                        cur = conn.cursor()
                        cur.execute("UPDATE users SET wallet_balance_rwf = 500 WHERE user_id = :u", {"u": int(rd["user_id"])})
                        conn.commit()
                    st.session_state["rider"]["wallet_rwf"] = 500.0
                    st.rerun()

        with c_right:
            sel_dist = st.session_state["rider"]["district"] if "rider" in st.session_state else "Nyarugenge"
            st.subheader(f"Nearest Charging Stations ({sel_dist})")

            with get_conn() as conn:
                with conn.cursor() as cur:
                    st_cur = cur.var(oracledb.CURSOR)
                    cur.callproc("pkg_rwandaev_portal.get_nearest_stations", [sel_dist, st_cur])
                    rc = st_cur.getvalue()
                    stations_df = pd.DataFrame(rc.fetchall(), columns=[d[0].lower() for d in rc.description])

            if stations_df.empty:
                st.warning("No charging stations found in Oracle. Run `sql/07_expand_rwanda_network.sql` and `COMMIT;`.")
            else:
                st.dataframe(
                    stations_df[["station_id", "station_name", "district_name", "station_status", "estimated_distance", "available_docks", "total_docks", "load_pct"]],
                    use_container_width=True,
                    hide_index=True
                )

                st.subheader("Book Slot, Cancel (Rule 5), or Charge with Peak Surcharge (Rule 6)")
                if "rider" not in st.session_state:
                    st.warning("👈 Register or check in on the left to book a charging slot.")
                else:
                    rd = st.session_state["rider"]

                    with get_conn() as conn:
                        with conn.cursor() as cur:
                            h_cur = cur.var(oracledb.CURSOR)
                            cur.callproc("pkg_rwandaev_portal.get_driver_history", [int(rd["user_id"]), h_cur])
                            h_rc = h_cur.getvalue()
                            hist_df = pd.DataFrame(h_rc.fetchall(), columns=[d[0].lower() for d in h_rc.description])

                    if "active_booking_id" not in st.session_state and not hist_df.empty:
                        in_prog = hist_df[hist_df["session_status"] == "IN_PROGRESS"]
                        if not in_prog.empty:
                            st.session_state["active_booking_id"] = int(in_prog.iloc[0]["session_id"])

                    chosen_sid = st.selectbox(
                        "Choose Station",
                        options=stations_df["station_id"].tolist(),
                        format_func=lambda s: f"Station #{s} — {stations_df.loc[stations_df['station_id']==s, 'station_name'].values[0]}"
                    )

                    with get_conn() as conn:
                        cur = conn.cursor()
                        cur.execute("""
                            SELECT charger_id, charger_code, connector_type, power_rating_kw, charger_status
                            FROM chargers WHERE station_id = :s ORDER BY charger_id
                        """, {"s": int(chosen_sid)})
                        docks_df = pd.DataFrame(cur.fetchall(), columns=["charger_id", "charger_code", "connector_type", "power_rating_kw", "charger_status"])

                    if not docks_df.empty:
                        chosen_cid = st.selectbox(
                            "Choose Charging Dock",
                            options=docks_df["charger_id"].tolist(),
                            format_func=lambda c: (
                                f"{docks_df.loc[docks_df['charger_id']==c, 'charger_code'].values[0]} "
                                f"[{docks_df.loc[docks_df['charger_id']==c, 'charger_status'].values[0]}] — "
                                f"{docks_df.loc[docks_df['charger_id']==c, 'power_rating_kw'].values[0]} kW"
                            )
                        )

                        b_col1, b_col2 = st.columns(2)
                        slot_offset_mins = b_col1.number_input("Slot Start Offset (mins from now)", min_value=0, max_value=240, value=0)
                        duration_mins = b_col2.selectbox("Slot Duration (mins)", [30, 60, 90], index=1)

                        if st.button("📅 Book & Start Charging Slot (Enforces Rules 1–4)", type="primary"):
                            try:
                                slot_start = datetime.now() + timedelta(minutes=int(slot_offset_mins))
                                with get_conn() as conn:
                                    with conn.cursor() as cur:
                                        s_out = cur.var(int)
                                        cur.callproc("pkg_rwandaev_portal.book_charging_slot", [
                                            int(rd["user_id"]), int(rd["vehicle_id"]), int(chosen_cid),
                                            slot_start, int(duration_mins), s_out
                                        ])
                                    conn.commit()
                                    st.session_state["active_booking_id"] = s_out.getvalue()
                                st.success(f"Booking / Session #{st.session_state['active_booking_id']} confirmed!")
                                st.rerun()
                            except oracledb.DatabaseError as e:
                                st.error(f"Blocked by Oracle PL/SQL Business Rule:\n{e}")

                        if "active_booking_id" in st.session_state:
                            bid = st.session_state["active_booking_id"]
                            st.warning(f"🔌 **Active Booking / Session #{bid}**")

                            act1, act2 = st.columns(2)
                            with act1:
                                kwh_val = st.slider("Energy Dispensed (kWh)", 2.0, 50.0, 12.0)
                                peak_flag = st.checkbox("Apply Peak Hours (6:00 PM – 9:00 PM, +20% Rule 6)", value=True)
                                if st.button("✅ Complete Session & Pay"):
                                    try:
                                        with get_conn() as conn:
                                            with conn.cursor() as cur:
                                                billed = cur.var(float)
                                                cur.callproc("pkg_rwandaev_portal.complete_session_with_peak_rule", [
                                                    int(bid), float(kwh_val), 1 if peak_flag else 0, billed
                                                ])
                                                cur.execute("SELECT wallet_balance_rwf FROM users WHERE user_id = :u", {"u": int(rd["user_id"])})
                                                st.session_state["rider"]["wallet_rwf"] = cur.fetchone()[0]
                                            conn.commit()
                                        del st.session_state["active_booking_id"]
                                        st.success(f"Paid **{billed.getvalue():,.2f} RWF** (with {'+20% Peak Surcharge' if peak_flag else 'Standard Rate'}).")
                                        st.rerun()
                                    except oracledb.DatabaseError as e:
                                        st.error(f"Oracle Error: {e}")

                            with act2:
                                mins_late = st.number_input("Minutes Past Start Time (Rule 5: >15m = Penalty)", min_value=0, max_value=120, value=20)
                                if st.button("❌ Cancel Booking (Test Rule 5)"):
                                    try:
                                        with get_conn() as conn:
                                            with conn.cursor() as cur:
                                                pen = cur.var(float)
                                                cur.callproc("pkg_rwandaev_portal.cancel_booking", [int(bid), int(mins_late), pen])
                                                cur.execute("SELECT wallet_balance_rwf FROM users WHERE user_id = :u", {"u": int(rd["user_id"])})
                                                st.session_state["rider"]["wallet_rwf"] = cur.fetchone()[0]
                                            conn.commit()
                                        del st.session_state["active_booking_id"]
                                        st.warning(f"Booking cancelled. Automatic penalty charged: **{pen.getvalue():,.0f} RWF**.")
                                        st.rerun()
                                    except oracledb.DatabaseError as e:
                                        st.error(f"Oracle Error: {e}")
                    else:
                        st.warning(f"No charging docks configured for Station #{chosen_sid}. Run the CHARGERS insert script in Oracle.")

                    st.subheader("Your Charging & Booking History")
                    st.dataframe(hist_df, use_container_width=True, hide_index=True)

# ============================================================================
# TAB 2: ROLE 2 — STATION OPERATOR CONSOLE
# ============================================================================
if tab_operator is not None:
    with tab_operator:
        st.subheader("Station Operator — Dock Management, Power Draw & Maintenance Logs")
        op1, op2 = st.columns(2)

        with get_conn() as conn:
            cur = conn.cursor()
            cur.execute("SELECT station_id, station_name, station_status, current_load_kw, max_capacity_kw FROM stations ORDER BY station_id")
            op_stations = pd.DataFrame(cur.fetchall(), columns=["station_id", "station_name", "station_status", "current_load_kw", "max_capacity_kw"])
            cur.execute("SELECT charger_id, station_id, charger_code, connector_type, power_rating_kw, charger_status FROM chargers ORDER BY charger_id")
            op_docks = pd.DataFrame(cur.fetchall(), columns=["charger_id", "station_id", "charger_code", "connector_type", "power_rating_kw", "charger_status"])

        with op1:
            st.markdown("**1. Monitor Power Draw & Update Station Status**")
            st.dataframe(op_stations, use_container_width=True, hide_index=True)
            if not op_stations.empty:
                target_sid = st.selectbox("Select Station ID", op_stations["station_id"].tolist())
                new_st_status = st.selectbox("Set Station Status", ["ONLINE", "MAINTENANCE"])
                if st.button("Update Station Status"):
                    with get_conn() as conn:
                        with conn.cursor() as cur:
                            cur.callproc("pkg_rwandaev_portal.update_station_status", [1, int(target_sid), new_st_status])
                        conn.commit()
                    st.success(f"Station #{target_sid} set to {new_st_status} and logged in AUDIT_HISTORY.")
                    st.rerun()

        with op2:
            st.markdown("**2. Manage Physical Docks & Log Maintenance Events**")
            st.dataframe(op_docks.head(12), use_container_width=True, hide_index=True)
            if not op_docks.empty:
                target_cid = st.selectbox("Select Charger Dock ID", op_docks["charger_id"].tolist())
                new_dk_status = st.selectbox("Set Dock Status", ["AVAILABLE", "OCCUPIED", "MAINTENANCE", "FAULTY"])
                if st.button("Update Dock Status"):
                    with get_conn() as conn:
                        with conn.cursor() as cur:
                            cur.callproc("pkg_rwandaev_portal.update_dock_status", [1, int(target_cid), new_dk_status])
                        conn.commit()
                    st.success(f"Dock #{target_cid} updated to {new_dk_status}.")
                    st.rerun()

                maint_cat = st.selectbox("Maintenance Category", ["CONNECTOR_WEAR", "GRID_SURGE", "FIRMWARE_UPDATE"])
                maint_desc = st.text_input("Maintenance Note", value="Scheduled thermal sensor inspection")
                if st.button("🛠️ Log Maintenance Event"):
                    with get_conn() as conn:
                        with conn.cursor() as cur:
                            cur.callproc("pkg_rwandaev_portal.log_maintenance_event", [1, int(target_cid), maint_cat, maint_desc])
                        conn.commit()
                    st.warning(f"Maintenance event logged for Dock #{target_cid}; dock placed in FAULTY status.")
                    st.rerun()

# ============================================================================
# TAB 3: ROLE 3 — ADMIN GOVERNANCE & TARIFFS
# ============================================================================
if tab_admin is not None:
    with tab_admin:
        st.subheader("Admin — User Account Governance, Peak Tariffs & Revenue Oversight")
        ad1, ad2 = st.columns(2)

        with get_conn() as conn:
            cur = conn.cursor()
            cur.execute("SELECT user_id, full_name, email, wallet_balance_rwf, account_status FROM users ORDER BY user_id DESC FETCH FIRST 15 ROWS ONLY")
            users_df = pd.DataFrame(cur.fetchall(), columns=["user_id", "full_name", "email", "wallet_balance_rwf", "account_status"])
            cur.execute("SELECT tariff_id, plan_name, base_rate_rwf_kwh, peak_multiplier, is_active FROM tariff_plans ORDER BY tariff_id")
            tariffs_df = pd.DataFrame(cur.fetchall(), columns=["tariff_id", "plan_name", "base_rate_rwf_kwh", "peak_multiplier", "is_active"])

        with ad1:
            st.markdown("**1. Manage User Accounts (Enforces Business Rule 2)**")
            st.dataframe(users_df, use_container_width=True, hide_index=True)
            if not users_df.empty:
                t_uid = st.selectbox("Select User ID", users_df["user_id"].tolist())
                t_ustatus = st.selectbox("Account Status", ["ACTIVE", "SUSPENDED", "INACTIVE"])
                if st.button("Apply Account Status"):
                    with get_conn() as conn:
                        with conn.cursor() as cur:
                            cur.callproc("pkg_rwandaev_portal.update_user_account_status", [1, int(t_uid), t_ustatus])
                        conn.commit()
                    st.success(f"User #{t_uid} set to {t_ustatus}.")
                    st.rerun()

        with ad2:
            st.markdown("**2. Adjust Pricing Tiers & Peak Multipliers (Fires TRG_AUDIT_TARIFF_CHANGES)**")
            st.dataframe(tariffs_df, use_container_width=True, hide_index=True)
            if not tariffs_df.empty:
                t_tid = st.selectbox("Select Tariff ID", tariffs_df["tariff_id"].tolist())
                new_rate = st.number_input("Base Rate (RWF/kWh)", min_value=50.0, max_value=1000.0, value=250.0)
                new_mult = st.number_input("Peak Multiplier (Default 1.20 = +20%)", min_value=1.0, max_value=2.5, value=1.20)
                if st.button("Update Pricing Tier"):
                    with get_conn() as conn:
                        with conn.cursor() as cur:
                            cur.callproc("pkg_rwandaev_portal.adjust_tariff_tier", [1, int(t_tid), float(new_rate), float(new_mult)])
                        conn.commit()
                    st.success("Tariff updated! Audited automatically by TRG_AUDIT_TARIFF_CHANGES.")
                    st.rerun()

        st.subheader("District Revenue & KPI Report (PKG_ENERGY_ANALYTICS)")
        st.dataframe(district_df, use_container_width=True, hide_index=True)

# ============================================================================
# TAB 4: DISTRICT REVENUE & AI Q&A
# ============================================================================
if tab_analytics is not None:
    with tab_analytics:
        col_a, col_b = st.columns(2)
        with col_a:
            st.subheader("Hourly Energy Demand (kWh)")
            if not sessions_df.empty:
                st.bar_chart(sessions_df.groupby("start_hour")["energy_kwh"].sum())
            else:
                st.info("No completed session data available yet.")
        with col_b:
            st.subheader("Energy by Connector Type (kWh)")
            if not sessions_df.empty:
                st.bar_chart(sessions_df.groupby("connector_type")["energy_kwh"].sum())
            else:
                st.info("No connector energy data available yet.")

        st.subheader("Station Demand Forecaster (Rule 4 Capacity Simulator)")
        model = fit_forecaster(sessions_df)
        f1, f2, f3 = st.columns(3)
        sim_hr = f1.slider("Hour (0–23)", 0, 23, 19)
        sim_sess = f2.slider("Concurrent Sessions", 1, 25, 8)
        sim_kw = f3.selectbox("Dock Power (kW)", [22.0, 50.0], index=1)
        pred = model.predict(pd.DataFrame([{
            "start_hour": sim_hr, "power_rating_kw": sim_kw,
            "avg_temp": 24.0, "avg_humidity": 65.0, "avg_precip": 0.5, "sessions": sim_sess
        }]))[0]
        pct = (pred / 300.0) * 100
        st.metric("Forecasted Hourly Load", f"{pred:.2f} kWh", f"{pct:.1f}% of 300 kW Transformer Limit")

        st.divider()
        st.subheader("🤖 Read-Only Natural Language AI Q&A")
        user_q = st.text_input("Ask a question about revenue, peak hours, faults, or grid overload alerts:")
        if user_q:
            st.info(answer_readonly_question(user_q, sessions_df, faults_df, alerts_df))

# ============================================================================
# TAB 5: SYSTEM AUDIT LOGS & OVERLOAD GUARD
# ============================================================================
if tab_forecast is not None:
    with tab_forecast:
        st.subheader("System Audit Trail (AUDIT_HISTORY)")
        st.dataframe(audit_df, use_container_width=True, hide_index=True)
        st.subheader("Grid Overload Alerts (ENERGY_ALERTS)")
        st.dataframe(alerts_df, use_container_width=True, hide_index=True)
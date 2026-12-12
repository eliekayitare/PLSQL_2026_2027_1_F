import os
import re
import oracledb
import pandas as pd
import streamlit as st

st.set_page_config(
    page_title="FitClub Kigali — PL/SQL Booking & Analytics System",
    page_icon="🏋️",
    layout="wide"
)

def get_connection(user: str, password: str, dsn: str):
    return oracledb.connect(user=user, password=password, dsn=dsn)

def format_ora_error(err: Exception) -> str:
    msg = str(err)
    match = re.search(r"(ORA-20\d{3}:[^\n]+)", msg)
    if match:
        return match.group(1).strip()
    return msg

# Sidebar: Oracle 21c XE Connection & User Role Switcher
st.sidebar.title("🏋️ FitClub Kigali")
st.sidebar.caption("INSY 8311 Final Project — Option A Web Interface")

with st.sidebar.expander("Oracle 21c XE Connection", expanded=True):
    db_user = st.text_input("DB Schema User", value=os.getenv("ORACLE_USER", "FITCLUB_29591"))
    db_pass = st.text_input("DB Password", value=os.getenv("ORACLE_PASS", "narada@123"), type="password")
    db_dsn = st.text_input("DSN (host:port/service)", value=os.getenv("ORACLE_DSN", "localhost:1521/XEPDB1"))

try:
    conn = get_connection(db_user, db_pass, db_dsn)
    st.sidebar.success("Connected to Oracle 21c XE")
except Exception as e:
    st.error(f"Database connection failed: {e}")
    st.info("Verify your Oracle 21c XE listener is running and check your DSN (e.g., localhost:1521/XEPDB1 or localhost:1521/XE) and password.")
    st.stop()

users_df = pd.read_sql(
    """
    SELECT su.user_id, su.username, su.full_name, su.role_name, su.is_active,
           m.member_id, m.credit_balance, m.reliability_score
    FROM system_users su
    LEFT JOIN members m ON su.user_id = m.user_id
    ORDER BY su.user_id
    """,
    conn
)

user_labels = [
    f"ID {row.USER_ID} | {row.USERNAME} ({row.ROLE_NAME} - {'ACTIVE' if row.IS_ACTIVE == 'Y' else 'INACTIVE'})"
    for row in users_df.itertuples()
]
selected_label = st.sidebar.selectbox("Acting System User (PL/SQL Role Gate)", user_labels)
current_user = users_df.iloc[user_labels.index(selected_label)]

st.sidebar.markdown("---")
st.sidebar.write(f"**User:** {current_user['FULL_NAME']}")
st.sidebar.write(f"**Role:** `{current_user['ROLE_NAME']}` | **Active:** `{current_user['IS_ACTIVE']}`")
if pd.notna(current_user["MEMBER_ID"]):
    st.sidebar.write(
        f"**Member ID:** `{int(current_user['MEMBER_ID'])}` | "
        f"**Credits:** `{int(current_user['CREDIT_BALANCE'])}` | "
        f"**Reliability:** `{int(current_user['RELIABILITY_SCORE'])}%`"
    )

st.title("FitClub Kigali — Class Booking, Attendance & AI Analytics")
st.caption("All business rules, role checks, triggers, and audit logs execute strictly inside Oracle PL/SQL.")

tab_book, tab_trainer, tab_analytics, tab_ai = st.tabs([
    "1. Book a Class (Member)",
    "2. Mark Attendance (Trainer)",
    "3. Live Analytics & Audit Log",
    "4. Grounded AI Q&A & Risk Predictor"
])

# TAB 1: Member Class Booking -> Calls pkg_gym_operations.book_class
with tab_book:
    st.subheader("Book a Fitness Class (`pkg_gym_operations.book_class`)")
    schedules_df = pd.read_sql(
        """
        SELECT cs.schedule_id, cb.branch_name, ct.category_name, ct.credit_cost,
               cs.day_of_week, cs.time_slot, cs.booked_count, cs.max_capacity
        FROM class_schedules cs
        JOIN club_branches cb ON cs.branch_id = cb.branch_id
        JOIN class_types ct ON cs.class_type_id = ct.class_type_id
        ORDER BY cs.schedule_id
        """,
        conn
    )
    st.dataframe(schedules_df, use_container_width=True, height=240)

    col1, col2, col3 = st.columns(3)
    with col1:
        default_mem = int(current_user["MEMBER_ID"]) if pd.notna(current_user["MEMBER_ID"]) else 2
        member_id_input = st.number_input("Target Member ID", min_value=1, value=default_mem, step=1)
    with col2:
        schedule_id_input = st.selectbox("Schedule ID", schedules_df["SCHEDULE_ID"].tolist(), index=2)
    with col3:
        days_before_input = st.number_input("Days Before Class", min_value=0, max_value=30, value=2, step=1)

    if st.button("Submit Booking via PL/SQL", type="primary"):
        try:
            cur = conn.cursor()
            cur.callproc("DBMS_OUTPUT.ENABLE")
            cur.callproc(
                "pkg_gym_operations.book_class",
                [int(current_user["USER_ID"]), int(member_id_input), int(schedule_id_input), int(days_before_input)]
            )
            conn.commit()
            line_var = cur.var(str)
            status_var = cur.var(int)
            cur.callproc("DBMS_OUTPUT.GET_LINE", [line_var, status_var])
            st.success(line_var.getvalue() or "Booking confirmed via PL/SQL!")
        except oracledb.DatabaseError as db_err:
            conn.rollback()
            st.error(f"PL/SQL Rule Blocked Action → {format_ora_error(db_err)}")

# TAB 2: Trainer Attendance -> Calls pkg_gym_operations.mark_attendance
with tab_trainer:
    st.subheader("Record Class Attendance (`pkg_gym_operations.mark_attendance`)")
    recent_bookings_df = pd.read_sql(
        """
        SELECT bkg.booking_id, bkg.member_id, su.username, cb.branch_name,
               ct.category_name, bkg.booking_status, bkg.attended_flag
        FROM class_bookings bkg
        JOIN members m ON bkg.member_id = m.member_id
        JOIN system_users su ON m.user_id = su.user_id
        JOIN class_schedules cs ON bkg.schedule_id = cs.schedule_id
        JOIN club_branches cb ON cs.branch_id = cb.branch_id
        JOIN class_types ct ON cs.class_type_id = ct.class_type_id
        ORDER BY bkg.booking_id DESC
        FETCH FIRST 15 ROWS ONLY
        """,
        conn
    )
    st.dataframe(recent_bookings_df, use_container_width=True, height=250)

    c1, c2 = st.columns(2)
    with c1:
        booking_id_input = st.number_input(
            "Booking ID",
            min_value=1,
            value=int(recent_bookings_df.iloc[0]["BOOKING_ID"]),
            step=1
        )
    with c2:
        attended_choice = st.radio(
            "Attendance Status",
            options=[1, 0],
            format_func=lambda x: "1 — ATTENDED" if x == 1 else "0 — LATE_NO_SHOW"
        )

    if st.button("Record Attendance via PL/SQL", type="primary"):
        try:
            cur = conn.cursor()
            cur.callproc("DBMS_OUTPUT.ENABLE")
            cur.callproc(
                "pkg_gym_operations.mark_attendance",
                [int(current_user["USER_ID"]), int(booking_id_input), int(attended_choice)]
            )
            conn.commit()
            line_var = cur.var(str)
            status_var = cur.var(int)
            cur.callproc("DBMS_OUTPUT.GET_LINE", [line_var, status_var])
            st.success(line_var.getvalue() or "Attendance updated via PL/SQL!")
        except oracledb.DatabaseError as db_err:
            conn.rollback()
            st.error(f"PL/SQL Security/Rule Blocked Action → {format_ora_error(db_err)}")

# TAB 3: Analytical Views & Trigger Audit Trail
with tab_analytics:
    st.subheader("Executive Branch Brief (`VW_AI_DAILY_EXECUTIVE_BRIEF`)")
    exec_df = pd.read_sql("SELECT * FROM vw_ai_daily_executive_brief", conn)
    st.dataframe(exec_df, use_container_width=True)

    col_left, col_right = st.columns(2)
    with col_left:
        st.subheader("Branch & Category Performance")
        perf_df = pd.read_sql("SELECT * FROM vw_branch_class_performance", conn)
        st.bar_chart(perf_df.pivot(index="BRANCH_NAME", columns="CATEGORY_NAME", values="TOTAL_BOOKINGS"))
    with col_right:
        st.subheader("Member Retention Segments")
        seg_df = pd.read_sql(
            "SELECT retention_segment, COUNT(*) AS member_count FROM vw_member_retention_segments GROUP BY retention_segment",
            conn
        )
        st.bar_chart(seg_df.set_index("RETENTION_SEGMENT"))

    st.subheader("Live Trigger Audit Trail (`BOOKING_AUDIT_LOG`)")
    audit_df = pd.read_sql(
        "SELECT * FROM booking_audit_log ORDER BY audit_id DESC FETCH FIRST 10 ROWS ONLY",
        conn
    )
    st.dataframe(audit_df, use_container_width=True)

# TAB 4: Predictive Risk & Grounded Read-Only AI Q&A
with tab_ai:
    st.subheader("Predictive No-Show Risk (`pkg_gym_analytics.predict_no_show_risk`)")
    p1, p2, p3 = st.columns(3)
    with p1:
        pred_mem = st.number_input("Member ID for Forecast", min_value=1, value=2, step=1)
    with p2:
        pred_sched = st.number_input("Schedule ID for Forecast", min_value=1, value=3, step=1)
    with p3:
        pred_days = st.number_input("Lead Time (Days Before)", min_value=0, max_value=30, value=10, step=1)

    if st.button("Run PL/SQL No-Show Prediction"):
        cur = conn.cursor()
        risk_result = cur.callfunc(
            "pkg_gym_analytics.predict_no_show_risk",
            str,
            [int(pred_mem), int(pred_sched), int(pred_days)]
        )
        st.info(f"**Predicted Risk:** {risk_result}")

    st.markdown("---")
    st.subheader("Ask Your System (`pkg_gym_analytics.ask_system_question` — Read-Only Views)")
    sample_q = st.selectbox(
        "Choose a sample question or type your own below:",
        [
            "Which branch and class category has the highest attendance and bookings?",
            "How many members are AT_RISK or CHAMPION in retention segments?",
            "What are the home addresses and medical blood types of our members?"
        ]
    )
    custom_q = st.text_input("Question:", value=sample_q)

    if st.button("Ask System"):
        cur = conn.cursor()
        cur.callproc("DBMS_OUTPUT.ENABLE")
        cur.callproc("pkg_gym_analytics.ask_system_question", [custom_q])
        lines = []
        while True:
            line_var = cur.var(str)
            status_var = cur.var(int)
            cur.callproc("DBMS_OUTPUT.GET_LINE", [line_var, status_var])
            if status_var.getvalue() != 0:
                break
            lines.append(line_var.getvalue())
        st.code("\n".join(lines), language="text")

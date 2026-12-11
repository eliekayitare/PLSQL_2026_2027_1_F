"""Website for the Student Dropout Early Warning System (Streamlit).

The website only shows data and calls PL/SQL packages. Every rule (roles, score checks,
risk, forecast) lives in the database, so SQL Developer and the website behave the same.
Run from this folder:  streamlit run streamlit_app.py
"""
import re

import altair as alt
import oracledb
import pandas as pd
import streamlit as st

import ai_engine
import charts
import db

st.set_page_config(page_title="Dropout Early Warning", layout="wide")


# ---------- session helpers ----------

def conn():
    """One database connection per browser session (kept between clicks)."""
    if "conn" not in st.session_state:
        st.session_state.conn = db.get_conn()
    return st.session_state.conn


def user():
    return st.session_state.user


def q(name, *args):
    """Call a report function of the logged-in user and return a table."""
    return db.query(conn(), name, user(), *args)


def act(name, *args):
    """Call a PL/SQL procedure as the logged-in user (commit on success, rollback on error)."""
    db.call_proc(conn(), name, user(), *args)


def present_day():
    """The present day that risk and forecast are computed for (a setting in the database)."""
    s = q("pkg_admin.fn_settings")
    return int(s.loc[s["setting_name"] == "as_of_day", "setting_value"].iloc[0])


def pick_presentation(key):
    """Drop-down of presentations; returns (course_pres_id, label)."""
    df = q("pkg_reports.fn_presentation_summary")
    labels = {int(r.course_pres_id): f"{r.course_code} {r.presentation_code}" for r in df.itertuples()}
    cp = st.selectbox("Presentation", list(labels), format_func=labels.get, key=key)
    return cp, labels[cp]


def my_student_id():
    """The student id linked to the logged-in student account (None if not linked)."""
    return db.call_func(conn(), "pkg_security.fn_student_id", int, user())


# ---------- login ----------

def login_page():
    st.title("Student Dropout Early Warning System")
    with st.form("login"):
        username = st.text_input("Username")
        password = st.text_input("Password", type="password")
        submitted = st.form_submit_button("Log in")
    if submitted:
        try:
            role = db.call_func(conn(), "pkg_security.fn_login", str, username, password)
        except db.PlsqlError as err:
            st.error(str(err))
            return
        st.session_state.user = username
        st.session_state.role = role
        st.rerun()


# ---------- pages for admin and teacher ----------

def bar_panel(df, value, color, fmt):
    """Horizontal bars, one per presentation, longest first, with the value at the end of each bar."""
    base = alt.Chart(df).encode(
        y=alt.Y("label:N", sort="-x", title=None),
        x=alt.X(f"{value}:Q", title=None, axis=alt.Axis(grid=False)),
        tooltip=["label", alt.Tooltip(f"{value}:Q", format=fmt)],
    )
    bars = base.mark_bar(color=color, cornerRadiusEnd=4, size=12)
    labels = base.mark_text(align="left", baseline="middle", dx=4).encode(
        text=alt.Text(f"{value}:Q", format=fmt))
    st.altair_chart((bars + labels).properties(height=alt.Step(20)))


def page_summary():
    st.subheader("Dashboard")
    st.caption(f"Risk and forecast are computed as of day {present_day()} of each presentation.")
    df = q("pkg_reports.fn_presentation_summary")
    for col in ["enrolled", "withdrawn_pct", "pass_pct", "high_risk_students"]:
        df[col] = pd.to_numeric(df[col])
    df["label"] = df["course_code"] + " " + df["presentation_code"]

    # headline numbers (rates are weighted by the number of enrolled students)
    total = int(df["enrolled"].sum())
    withdrawn = (df["withdrawn_pct"] * df["enrolled"]).sum() / total
    passed = (df["pass_pct"] * df["enrolled"]).sum() / total
    k1, k2, k3, k4 = st.columns(4)
    k1.metric("Enrollments", f"{total:,}")
    k2.metric("Withdrawal rate", f"{withdrawn:.1f}%")
    k3.metric("Pass rate", f"{passed:.1f}%")
    k4.metric("HIGH-risk students", f"{int(df['high_risk_students'].sum()):,}")

    left, right = st.columns(2)
    with left:
        st.markdown("**Withdrawal rate by presentation (%)**")
        bar_panel(df, "withdrawn_pct", "#2f6f9f", ".1f")
    with right:
        st.markdown("**HIGH-risk students by presentation**")
        bar_panel(df, "high_risk_students", "#c2410c", ",.0f")

    st.markdown("**All presentations**")
    st.dataframe(
        df[["label", "length_days", "enrolled", "withdrawn_pct", "pass_pct", "high_risk_students"]],
        hide_index=True,
        column_config={
            "label": "Presentation",
            "length_days": "Days",
            "enrolled": st.column_config.NumberColumn("Enrolled"),
            "withdrawn_pct": st.column_config.ProgressColumn("Withdrawn", min_value=0, max_value=100, format="%.1f%%"),
            "pass_pct": st.column_config.ProgressColumn("Pass", min_value=0, max_value=100, format="%.1f%%"),
            "high_risk_students": st.column_config.NumberColumn("HIGH risk"),
        },
    )


def page_at_risk():
    st.subheader("At-risk students")
    cp, label = pick_presentation("risk_pres")
    left, right = st.columns(2)
    level = left.selectbox("Risk level", ["HIGH", "MEDIUM", "LOW", "All"])
    limit = right.number_input("Rows", min_value=5, max_value=500, value=50, step=5)
    df = q("pkg_reports.fn_at_risk", int(cp), None if level == "All" else level, int(limit))
    st.write(f"{label}: {len(df)} students shown")
    st.dataframe(df, hide_index=True)


def page_charts():
    st.subheader("Charts")
    name = st.selectbox("Chart", list(charts.CHARTS), format_func=lambda n: charts.CHARTS[n][0])
    fig, data = charts.chart(conn(), user(), name)
    st.pyplot(fig)
    st.dataframe(data, hide_index=True)


def page_forecast():
    st.subheader("Withdrawal forecast")
    st.caption(f"Present day: day {present_day()}. Two methods are tested on past weeks (backtest); "
               "the one with the lower error drives the warning.")
    if st.button("Rebuild forecast"):
        act("pkg_forecast.pr_build_forecast")
        st.success("Forecast rebuilt")
    cp, label = pick_presentation("fc_pres")
    reveal = st.checkbox("Show what really happened after the present day")
    try:
        mae = q("pkg_forecast.fn_mae")
    except db.PlsqlError as err:     # the forecast has not been built yet
        st.info(str(err))
        return
    st.markdown("**Backtest**: mean absolute error of each method (lower is better; used = drives the warning)")
    st.dataframe(mae, hide_index=True)

    series = q("pkg_forecast.fn_series", int(cp))
    st.pyplot(charts.forecast_chart(series, f"Weekly withdrawals, {label}", reveal))

    warn = q("pkg_forecast.fn_warning", int(cp)).iloc[0]
    st.write(f"Last 4 weeks: {warn['last4_actual']} withdrawals. Next 4 weeks forecast ({warn['method']}): "
             f"{warn['next4_forecast']} ({warn['change_pct']}%).")
    if warn["warning"] == "Y":
        st.error(f"{warn['message']} ({int(warn['high_risk_active'])} HIGH-risk students in this presentation)")
        st.dataframe(q("pkg_reports.fn_at_risk", int(cp), "HIGH", 20), hide_index=True)
    else:
        st.success(warn["message"])


def page_alerts():
    st.subheader("Alerts: students who reached HIGH risk")
    df = q("pkg_reports.fn_alerts")
    st.dataframe(df, hide_index=True)
    if not df.empty:
        alert_id = st.selectbox("Mark as read", df["alert_id"].tolist())
        if st.button("Mark as read"):
            act("pkg_reports.pr_mark_alert_read", int(alert_id))
            st.rerun()


RISK_COLOR = {"HIGH": "red", "MEDIUM": "orange", "LOW": "green"}
RISK_ORDER = {"LOW": 1, "MEDIUM": 2, "HIGH": 3}


def enrollment_status(reg, unreg, today):
    """Where this enrolment stands at the present day: withdrawn before it, not started, or active."""
    if pd.notna(unreg) and unreg <= today:
        return f"Past: withdrew on day {int(unreg)}"
    if pd.notna(reg) and reg > today:
        return f"Starts after day {today}"
    return f"Current: active at day {today}"


def page_student_lookup():
    st.subheader("Student lookup")
    with st.form("lookup"):
        student_id = st.number_input("Student id", min_value=1, step=1)
        go = st.form_submit_button("Show profile")
    if not go:
        return
    sid = int(student_id)
    profile = q("pkg_admin.fn_student_profile", sid)
    if profile.empty:
        st.warning(f"No student with id {sid}")
        return
    p = profile.iloc[0]
    risk = q("pkg_reports.fn_student_risk", sid)
    scores = q("pkg_reports.fn_student_scores", sid)
    for col in ["risk_points", "avg_score", "late_count", "missed_count", "num_prev_attempts"]:
        risk[col] = pd.to_numeric(risk[col])
    scores["score"] = pd.to_numeric(scores["score"])
    # every enrolment (current and past) with its risk, if the student was active at the present day
    enrol = q("pkg_admin.fn_student_enrollments", sid)
    for col in ["reg_day", "unreg_day"]:
        enrol[col] = pd.to_numeric(enrol[col])
    enrol = enrol.merge(risk, on=["course_code", "presentation_code"], how="left")
    today = present_day()

    # header: name and basic facts
    st.header(p["full_name"])
    facts = [f"Student #{sid}", p["gender"], p["region"], p["highest_education"]]
    st.caption(" · ".join(str(x) for x in facts if x))

    # headline numbers across all presentations
    graded = scores[scores["is_banked"] == 0]
    levels = [lv for lv in enrol["risk_level"] if isinstance(lv, str)]
    k1, k2, k3, k4 = st.columns(4)
    k1.metric("Presentations", len(enrol))
    k2.metric("Average score", "none" if graded.empty else f"{graded['score'].mean():.1f}")
    k3.metric("Late submissions", int((scores["late"] == "Y").sum()))
    k4.metric("Highest risk", max(levels, key=RISK_ORDER.get) if levels else "none")

    # one card per presentation: status, risk, why, and the scores
    for r in enrol.itertuples():
        with st.container(border=True):
            title = f"### {r.course_code} {r.presentation_code}"
            if isinstance(r.risk_level, str):
                st.markdown(f"{title}  :{RISK_COLOR[r.risk_level]}[**{r.risk_level} RISK**]")
                c = st.columns(5)
                c[0].metric("Risk points", f"{int(r.risk_points)} / 7")
                c[1].metric("Average score", "none" if pd.isna(r.avg_score) else f"{r.avg_score:.1f}")
                c[2].metric("Late", int(r.late_count))
                c[3].metric("Missed", int(r.missed_count))
                c[4].metric("Previous attempts", int(r.num_prev_attempts))
                st.write(f"**Why:** {r.reasons}")
            else:
                st.markdown(title)
                st.caption("Not active at the present day, so there is no risk flag.")
            st.caption(f"{enrollment_status(r.reg_day, r.unreg_day, today)} · Final result: {r.final_result}"
                       f" · {r.studied_credits} credits")
            mine = scores[(scores["course_code"] == r.course_code) & (scores["presentation_code"] == r.presentation_code)]
            if not mine.empty:
                st.dataframe(
                    mine[["assessment_type", "due_day", "submitted_day", "score", "late", "is_banked"]],
                    hide_index=True,
                    column_config={
                        "assessment_type": "Assessment", "due_day": "Due day", "submitted_day": "Submitted day",
                        "score": st.column_config.ProgressColumn("Score", min_value=0, max_value=100, format="%.0f"),
                        "late": "Late", "is_banked": "Banked",
                    },
                )


def page_scores():
    st.subheader("Scores")
    cp, label = pick_presentation("score_pres")
    assessments = q("pkg_admin.fn_assessments", int(cp))
    st.dataframe(assessments, hide_index=True)
    ids = assessments["assessment_id"].tolist()
    assessment_id = st.selectbox("Assessment", ids)
    student_id = st.number_input("Student id", min_value=1, step=1)
    add_tab, change_tab, delete_tab = st.tabs(["Add", "Change", "Delete (admin)"])

    with add_tab:
        day = st.number_input("Submitted on day", value=0, step=1, key="add_day")
        score = st.number_input("Score", value=0.0, step=1.0, key="add_score")
        banked = st.checkbox("Banked from an earlier attempt")
        if st.button("Add score"):
            act("pkg_scores.pr_add_score", int(assessment_id), int(student_id), int(day), float(score), int(banked))
            st.success("Score added")

    with change_tab:
        new_score = st.number_input("New score", value=0.0, step=1.0, key="chg_score")
        if st.button("Change score"):
            act("pkg_scores.pr_update_score", int(assessment_id), int(student_id), float(new_score), None)
            st.success("Score changed")

    with delete_tab:
        if st.button("Delete score"):
            act("pkg_scores.pr_delete_score", int(assessment_id), int(student_id))
            st.success("Score deleted")


# ---------- pages for admin only ----------

def page_users():
    st.subheader("Users")
    st.dataframe(q("pkg_admin.fn_users"), hide_index=True)
    st.markdown("**Create an account**")
    with st.form("new_user"):
        username = st.text_input("Username")
        password = st.text_input("Password", type="password")
        role = st.selectbox("Role", ["ADMIN", "TEACHER", "STUDENT"])
        student_id = st.number_input("Student id (students only, 0 = none)", min_value=0, step=1)
        create = st.form_submit_button("Create")
    if create:
        act("pkg_security.pr_create_user", username, password, role, int(student_id) or None)
        st.success("Account created")
        st.rerun()
    st.markdown("**Activate or deactivate an account**")
    target = st.text_input("Username to change")
    left, right = st.columns(2)
    if left.button("Activate"):
        act("pkg_security.pr_set_active", target, 1)
        st.success("Account activated")
    if right.button("Deactivate"):
        act("pkg_security.pr_set_active", target, 0)
        st.success("Account deactivated")


def page_load_report():
    st.subheader("Data load report")
    st.dataframe(q("pkg_reports.fn_load_report"), hide_index=True)
    st.markdown("**Rejected rows by reason**")
    st.dataframe(q("pkg_reports.fn_rejected_summary"), hide_index=True)


def page_audit():
    st.subheader("History (audit log)")
    action = st.selectbox("Action", ["All", "INSERT", "UPDATE", "DELETE", "LOAD", "FLAG", "DENIED",
                                     "USER_CHANGE", "AI_QUERY"])
    st.dataframe(q("pkg_reports.fn_audit", None if action == "All" else action, 200), hide_index=True)


def page_settings():
    st.subheader("Settings and present day")
    st.dataframe(q("pkg_admin.fn_settings"), hide_index=True)
    st.markdown("**Move the present day** (recomputes every risk flag and the forecast)")
    st.caption("OULAD is historical, so the demo moves the day. A live system keeps it at today.")
    day = st.slider("Present day", min_value=56, max_value=200, value=present_day())
    if st.button("Apply"):
        with st.spinner("Recomputing risk and forecast..."):
            act("pkg_admin.pr_set_present_day", int(day))
        st.success(f"Present day is now {day}")
        st.rerun()


# ---------- pages for students ----------

def page_my_scores():
    st.subheader("My scores")
    sid = my_student_id()
    if sid is None:
        st.info("This account is not linked to a student.")
        return
    st.dataframe(q("pkg_reports.fn_student_scores", sid), hide_index=True)


def page_my_risk():
    st.subheader("My risk and why")
    sid = my_student_id()
    if sid is None:
        st.info("This account is not linked to a student.")
        return
    st.dataframe(q("pkg_reports.fn_student_risk", sid), hide_index=True)


def page_my_presentations():
    st.subheader("My presentations compared with everyone")
    st.dataframe(q("pkg_reports.fn_my_presentations"), hide_index=True)


# ---------- Ask the system (all roles) ----------

def plain_text(text):
    """Show text exactly as written: Streamlit reads _ * $ and ` as markdown, which turns
    names like course_count into italic text with missing characters and spaces."""
    return re.sub(r"([_*$`#~\\])", r"\\\1", text or "")


def show_details(msg):
    """Under an answer: the query that produced it and the rows it got (so the answer can be checked)."""
    with st.expander("How it answered"):
        st.code(msg["sql"] or "no query was run", language="sql")
        if msg["rows"] is not None and not msg["rows"].empty:
            st.dataframe(msg["rows"].head(50), hide_index=True)


def page_ask():
    st.subheader("Ask the system")
    st.caption("The AI reads only the views made for it, never changes data and answers only from the rows it gets. "
               "Each question is answered on its own: it does not remember the earlier ones.")
    if "chat" not in st.session_state:
        st.session_state.chat = []     # list of {"role", "text", "sql", "rows"}
    if st.session_state.chat and st.button("Clear chat"):
        st.session_state.chat = []
        st.rerun()

    if not st.session_state.chat:
        if st.session_state.role == "STUDENT":
            st.info("Try: *What is my average score?*  ·  *How do I compare with my presentation?*")
        else:
            st.info("Try: *Which 5 presentations have the highest withdrawal rate?*  ·  "
                    "*How many students are at HIGH risk in each course?*")

    for msg in st.session_state.chat:
        with st.chat_message(msg["role"]):
            st.markdown(plain_text(msg["text"]))
            if msg["role"] == "assistant":
                show_details(msg)

    question = st.chat_input("Ask a question about the data")
    if not question or not question.strip():
        return
    st.session_state.chat.append({"role": "user", "text": question, "sql": None, "rows": None})
    with st.chat_message("user"):
        st.markdown(plain_text(question))
    with st.chat_message("assistant"):
        with st.spinner("Thinking..."):
            try:
                result = ai_engine.ask_as(conn(), user(), question)
                reply = {"role": "assistant", "text": result["answer"], "sql": result["sql"], "rows": result["rows"]}
            except (db.PlsqlError, RuntimeError) as err:     # access error, or no AI provider answered
                reply = {"role": "assistant", "text": f"Sorry, I could not answer: {err}", "sql": None, "rows": None}
        st.markdown(plain_text(reply["text"]))
        show_details(reply)
    st.session_state.chat.append(reply)


# ---------- menus per role ----------

PAGES = {
    "Dashboard": page_summary, "At-risk students": page_at_risk, "Charts": page_charts,
    "Forecast": page_forecast, "Alerts": page_alerts, "Student lookup": page_student_lookup,
    "Scores": page_scores, "Ask the system": page_ask, "Users": page_users,
    "Load report": page_load_report, "History": page_audit, "Settings": page_settings,
    "My scores": page_my_scores, "My risk": page_my_risk, "My presentations": page_my_presentations,
}
STAFF = ["Dashboard", "At-risk students", "Charts", "Forecast", "Alerts", "Student lookup", "Scores", "Ask the system"]
MENUS = {
    "TEACHER": STAFF,
    "ADMIN": STAFF + ["Users", "Load report", "History", "Settings"],
    "STUDENT": ["My scores", "My risk", "My presentations", "Ask the system"],
}


def main():
    if "user" not in st.session_state:
        login_page()
        return
    st.sidebar.write(f"Logged in as **{user()}** ({st.session_state.role})")
    if st.sidebar.button("Log out"):
        conn().close()
        st.session_state.clear()
        st.rerun()
    choice = st.sidebar.radio("Menu", MENUS[st.session_state.role])
    try:
        PAGES[choice]()
    except db.PlsqlError as err:             # a rule or access error raised by PL/SQL
        st.error(str(err))
    except oracledb.DatabaseError as err:    # anything else from the database
        st.error(f"Database error: {err}")


main()

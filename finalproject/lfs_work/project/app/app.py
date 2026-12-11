"""Rwanda Youth Employment & Labour Market Insights - website.

    streamlit run app/app.py

The website connects as LFS_APP, which can only EXECUTE the PL/SQL packages.
Every page calls a package; the package checks the user's permission first
(sec_pkg.authorize), so the website cannot do anything the database does not allow.
"""
import os, re, sys
from pathlib import Path
import oracledb
import pandas as pd
import streamlit as st

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "ai"))
import ask   # Step 8: questions in plain words (read-only account LFS_AI)

DSN     = os.getenv("LFS_DSN", "localhost:1521/XEPDB1")
APP_PWD = os.getenv("LFS_APP_PASSWORD", "App#2026")
PKG     = "lfs_owner."
st.set_page_config(page_title="Rwanda Youth Employment", page_icon="📊", layout="wide")

# ------------------------------------------------------------------ database
@st.cache_resource
def pool():
    # ping_interval: a connection idle for 30 s is checked before use, so the site survives sleep / Oracle restarts
    return oracledb.create_pool(user="lfs_app", password=APP_PWD, dsn=DSN, min=1, max=4, ping_interval=30)

def call(name, *args, returns=None):
    """Call a package function (returns=cursor/number) or procedure (returns=None)."""
    with pool().acquire() as conn, conn.cursor() as cur:
        if returns == "cursor":
            ref = cur.callfunc(PKG + name, oracledb.DB_TYPE_CURSOR, list(args))
            return pd.DataFrame(ref.fetchall(), columns=[d[0].lower() for d in ref.description])
        if returns == "number":
            return cur.callfunc(PKG + name, oracledb.DB_TYPE_NUMBER, list(args))
        if returns == "text":
            return cur.callfunc(PKG + name, oracledb.DB_TYPE_VARCHAR, list(args))
        cur.callproc(PKG + name, list(args))

def safe(name, *args, returns=None):
    """Like call(), but shows the database's message instead of crashing.
    Returns the result (True for a procedure) or None when the database refused."""
    try:
        result = call(name, *args, returns=returns)
        return True if result is None else result
    except oracledb.DatabaseError as e:
        msg = str(e).split("\n")[0]
        st.error(re.sub(r"^ORA-\d+: ", "", msg))   # e.g. "Role OFFICER is not allowed to do DATA_LOAD."
        return None

@st.cache_data(ttl=600, show_spinner="Reading from Oracle (first time only)...")
def view(name, _user):
    """An answer view, through analysis_pkg (checks INDICATOR_VIEW, only whitelisted views).
    Calculated once and shared by every user for 10 minutes (the leading _ keeps the user out of
    the cache key); changed() clears it as soon as a rule or the data changes. The pages that use it
    are shown only to roles that have INDICATOR_VIEW."""
    return call("analysis_pkg.get_view", _user, name, returns="cursor")

def changed():
    """After any change: forget cached views so every page shows the new numbers."""
    st.cache_data.clear()

def done(message):
    """Show a success message after the page reloads with the new data."""
    st.session_state.flash = message
    st.rerun()

# ------------------------------------------------------------------ login
S = st.session_state

def try_login():
    """Runs when Log in is clicked OR Enter is pressed in the password box."""
    u, p = S.get("login_user", "").strip().lower(), S.get("login_pwd", "")
    if not u or not p or S.get("last_try") == (u, p):   # nothing new to check: don't count it twice
        return
    S.last_try = (u, p)
    try:                                   # all or nothing: both calls must work before the user is logged in
        role = call("sec_pkg.login", u, p, returns="text")
        actions = set(call("web_pkg.my_actions", u, returns="cursor").action_code)
    except oracledb.DatabaseError as e:
        msg = str(e).split("\n")[0]
        S.login_error = (re.sub(r"^ORA-\d+: ", "", msg) if re.match(r"ORA-20\d\d\d", msg)
                         else "The database is not reachable right now. Check that Oracle is running, then try again.")
        S.pop("last_try", None)            # a connection problem is not a wrong password: allow the same try again
        return
    S.user, S.role, S.actions = u, role, actions
    for k in ("last_try", "login_pwd", "login_error"):
        S.pop(k, None)

if "user" in S and "actions" not in S:     # a half-finished login (e.g. connection lost): start again cleanly
    S.clear()
if "user" not in S:
    st.title("Rwanda Youth Employment & Labour Market Insights")
    st.caption("INSY 8311 final project - Rwigamba Irakoze Corban (20251SEN254)")
    st.text_input("Username", key="login_user")
    st.text_input("Password", type="password", key="login_pwd", on_change=try_login)
    st.button("Log in", on_click=try_login, type="primary")
    if "login_error" in S:
        st.error(S.pop("login_error"))
    st.info("Demo accounts: admin / Admin@123 - analyst1 / Analyst@123 - officer1 / Officer@123. "
            "5 wrong passwords lock the account (trigger).")
    st.stop()

can = lambda action: action in S.actions
U = S.user

# ------------------------------------------------------------------ menu (built from the role's permissions)
PAGES = {
    "Dashboard":       can("INDICATOR_VIEW"),
    "Forecast":        can("FORECAST_VIEW"),
    "Ask the system":  can("AI_ASK"),
    "Reports":         can("REPORT_VIEW_APPROVED") or can("REPORT_VIEW_ALL"),
    "Alerts":          can("ALERT_VIEW"),
    "Data loading":    can("LOAD_REPORT_VIEW"),
    "Business rules":  can("PARAM_UPDATE"),
    "Users":           can("USER_MANAGE"),
    "History":         can("AUDIT_VIEW"),
}
with st.sidebar:
    st.markdown(f"**{U}** ({S.role})")
    page = st.radio("Pages", [p for p, ok in PAGES.items() if ok])
    if st.button("Log out"):
        S.clear(); changed(); st.rerun()
    st.caption("Pages you do not see are not allowed for your role.")

st.title(page)
if "flash" in S:
    st.success(S.pop("flash"))

# ------------------------------------------------------------------ pages
if page == "Dashboard":
    trend = view("V_Q1_TREND", U)
    if trend.empty:
        st.info("No survey data has been loaded yet. The admin loads it on the Data loading page.")
        st.stop()
    trend = trend.sort_values("survey_year")
    years = [int(y) for y in trend.survey_year]
    year = st.select_slider("Year", options=years, value=years[-1]) if len(years) > 1 else years[0]
    row = trend[trend.survey_year == year].iloc[0]
    c = st.columns(4)
    c[0].metric("Youth (16-30) unemployment", f"{row.youth_rate:.1f}%")
    c[1].metric("All ages 16+", f"{row.unemployment_rate:.1f}%")
    c[2].metric("Adults 31+", f"{row.adult_rate:.1f}%")
    c[3].metric("Youth participation", f"{row.youth_participation:.1f}%")

    st.subheader("Q1 - Youth unemployment over time")
    q1 = trend.set_index(trend.survey_year.astype(str))[["youth_rate", "unemployment_rate", "adult_rate"]]
    st.line_chart(q1.rename(columns={"youth_rate": "Youth 16-30", "unemployment_rate": "All 16+",
                                     "adult_rate": "Adults 31+"}),
                  y_label="Unemployment rate (%)")

    left, right = st.columns(2)
    with left:
        st.subheader("Q2 - Women vs men")
        sex = view("V_Q2_BY_SEX", U).pivot(index="survey_year", columns="sex", values="youth_rate")
        st.line_chart(sex.set_axis(sex.index.astype(str)), y_label="Youth unemployment (%)")
    with right:
        st.subheader(f"Q2 - Urban vs rural, {year}")
        area = view("V_Q2_BY_AREA", U)
        area = area[(area.survey_year == year) & area.area.notna()]
        if area.empty:
            st.info("Urban / rural was not recorded in this survey year.")
        else:
            st.bar_chart(area.set_index("area")["youth_rate"], y_label="Youth unemployment (%)")

    left, right = st.columns(2)
    with left:
        st.subheader(f"Q2 - Top 10 districts, {year}")
        dist = view("V_Q2_BY_DISTRICT", U).query("survey_year == @year").nlargest(10, "youth_rate")
        st.bar_chart(dist.set_index("district_name")["youth_rate"], horizontal=True, x_label="Youth unemployment (%)")
    with right:
        st.subheader(f"Q3 - By education, {year}")
        edu = view("V_Q3_BY_EDUCATION", U).query("survey_year == @year").sort_values("edu_level_id")
        st.bar_chart(edu.set_index("education")["youth_rate"], y_label="Youth unemployment (%)")

    st.subheader(f"Q4 - Groups of young people with the highest unemployment, {year}")
    grp = view("V_Q4_HIGH_RISK_GROUPS", U).query("survey_year == @year").sort_values("rank_in_year").head(10)
    st.dataframe(grp[["rank_in_year", "sex", "area", "education", "youth_rate", "sample_size"]], hide_index=True)

    st.subheader("Q5 - Evidence for job-creating investment by sector")
    ev = view("V_Q5_SECTOR_EVIDENCE", U).dropna(subset=["evidence_score"])
    st.dataframe(ev.sort_values(["evidence_score", "growth_pct"], ascending=False)
                 [["sector_name", "jobs", "growth_pct", "youth_share", "median_income", "evidence_score", "evidence"]],
                 hide_index=True)

elif page == "Forecast":
    if can("FORECAST_RUN") and st.button("Run the forecast again"):
        with st.spinner("Backtesting both methods and forecasting..."):
            if safe("forecast_pkg.run_forecast", U):
                changed(); st.success("Forecast stored (an alert is raised if a forecast is above the limit).")
    fc = safe("forecast_pkg.get_forecasts", U, returns="cursor")
    if fc is not None and not fc.empty:
        chosen = fc[fc.is_selected == "Y"]
        nat = chosen[chosen.group_value == "ALL"].sort_values("target_year")
        st.markdown(f"**Better method: {nat.method.iloc[0]}** (backtest error +/- {nat.backtest_mae.iloc[0]:.1f} points). "
                    f"Youth unemployment forecast: **{nat.predicted_value.iloc[0]:.1f}%** in {nat.target_year.iloc[0]} "
                    f"going to **{nat.predicted_value.iloc[-1]:.1f}%** in {nat.target_year.iloc[-1]}.")
        fc_chart = chosen.pivot(index="target_year", columns="group_value", values="predicted_value")
        st.line_chart(fc_chart.set_axis(fc_chart.index.astype(str)).rename(columns={"ALL": "All youth"}),
                      y_label="Forecast youth unemployment (%)")
        st.subheader("Backtest: predict 2023-2025 from 2017-2022 (smaller error wins)")
        bt = fc.drop_duplicates(["group_value", "method"]).pivot(index="group_value", columns="method", values="backtest_mae")
        st.dataframe(bt)
        st.caption("2026-2028 are covered by the backtest; 2029-2030 show the direction only. "
                   "The forecast continues the past trend and cannot see new shocks.")
    elif fc is not None:
        st.info("No forecast yet. Load the survey data first (at least 5 years), then an analyst "
                "clicks \"Run the forecast again\".")

elif page == "Ask the system":
    st.caption("Connected as LFS_AI: SELECT on the answer views only, so the AI can read but never change data.")
    q = st.text_input("Ask a question in plain words",
                      placeholder="Which district had the highest youth unemployment in 2025?")
    if q and safe("sec_pkg.authorize", U, "AI_ASK"):
        with st.spinner("Thinking..."):
            try:
                r = ask.ask(q)
            except Exception as e:            # never show a crash to the user
                r = {"answer": f"Sorry, the question could not be answered ({type(e).__name__}).",
                     "understood_by": "-", "intent": "error", "source": None}
        (st.success if r.get("source") else st.warning)(r["answer"])
        st.caption(f"Understood by {r['understood_by']} as '{r['intent']}'. "
                   "Every number comes from Oracle through a read-only account.")

elif page == "Reports":
    reports = safe("report_pkg.list_reports", U, returns="cursor")
    if reports is not None:
        if reports.empty:
            st.info("No reports yet.")
        icon = {"DRAFT": "📝", "SUBMITTED": "⏳", "APPROVED": "✅", "REJECTED": "❌"}
        for r in reports.itertuples():                 # one readable card per report
            with st.container(border=True):
                st.markdown(f"#### {icon.get(r.status, '')} {r.title}")
                st.caption(f"Report {r.report_id} · {r.status} · by {r.author} · {str(r.created_at)[:16]}")
                st.write(r.summary or "")
    if can("REPORT_CREATE"):
        with st.expander("Write a new report"):
            with st.form("new_report", clear_on_submit=True):
                title = st.text_input("Title")
                qno = st.selectbox("Question", [1, 2, 3, 4, 5])
                year = st.selectbox("Survey year", list(range(2025, 2016, -1)))
                summary = st.text_area("Summary")
                if st.form_submit_button("Save as draft"):
                    rid = safe("report_pkg.create_report", U, title, summary, qno, year, returns="number")
                    if rid: done(f"Report {int(rid)} saved as DRAFT.")
        drafts = reports[(reports.status == "DRAFT") & (reports.author == U)] if reports is not None else []
        if len(drafts):
            rid = st.selectbox("Submit one of my drafts for review", drafts.report_id)
            if st.button("Submit") and safe("report_pkg.submit_report", U, int(rid)):
                done(f"Report {int(rid)} submitted for review.")
    if can("REPORT_REVIEW") and reports is not None:
        waiting = reports[reports.status == "SUBMITTED"]
        if len(waiting):
            st.subheader("Review")
            rid = st.selectbox("Submitted report", waiting.report_id)
            decision = st.radio("Decision", ["APPROVED", "REJECTED"], horizontal=True)
            comment = st.text_input("Comment")
            if st.button("Save decision") and safe("report_pkg.review_report", U, int(rid), decision, comment):
                done(f"Report {int(rid)} {decision.lower()}.")

elif page == "Alerts":
    alerts = safe("alert_pkg.list_alerts", U, returns="cursor")
    if alerts is not None:
        st.dataframe(alerts, hide_index=True)
        open_ids = alerts[alerts.status == "OPEN"].alert_id
        if can("ALERT_ACK") and len(open_ids):
            aid = st.selectbox("Acknowledge alert", open_ids)
            if st.button("Acknowledge") and safe("alert_pkg.acknowledge", U, int(aid)):
                done(f"Alert {int(aid)} acknowledged.")

elif page == "Data loading":
    if can("DATA_LOAD"):
        st.subheader("Load the survey data")
        st.caption("Each year: the NISR CSV file -> staging (original text) -> 15 checks -> clean rows; "
                   "bad rows are kept with their reason.")
        if st.button("Load all survey years 2017-2025 (about 10 minutes)", type="primary"):
            bar, results = st.progress(0.0, text="Starting..."), []
            all_years = list(range(2017, 2026))
            for i, y in enumerate(all_years):
                bar.progress(i / len(all_years), text=f"Loading and cleaning {y} ({i + 1} of {len(all_years)})...")
                b = safe("admin_pkg.load_year", U, y, returns="number")
                results.append(f"{y} (batch {int(b)})" if b else f"{y} (failed)")
            bar.progress(1.0, text="Done")
            changed(); done("Loaded: " + ", ".join(results) + ". Next: analyst1 runs the forecast.")
        st.divider()
    st.subheader("Load report: every staged row is loaded, rejected or excluded")
    st.dataframe(view("V_LOAD_REPORT", U), hide_index=True)
    st.subheader("Why rows were rejected")
    st.dataframe(view("V_REJECT_SUMMARY", U), hide_index=True)
    if can("DATA_LOAD"):
        year = st.selectbox("Survey year", list(range(2025, 2016, -1)))
        st.markdown("**Original data before cleaning** (as text, exactly as in the file)")
        raw = safe("web_pkg.raw_sample", U, year, 15, returns="cursor")
        if raw is not None:
            st.dataframe(raw, hide_index=True)
        if st.button(f"Load and clean {year} now"):
            with st.spinner(f"Reading the {year} file, cleaning and loading (about 1 minute)..."):
                batch = safe("admin_pkg.load_year", U, year, returns="number")
            if batch:
                changed(); done(f"Batch {int(batch)} finished: see the load report below.")

elif page == "Business rules":
    params = safe("web_pkg.list_parameters", U, returns="cursor")
    if params is not None:
        st.dataframe(params, hide_index=True)
        code = st.selectbox("Rule to change", params.param_code)
        p = params[params.param_code == code].iloc[0]
        value = st.number_input(f"New value ({p.description})", value=float(p.num_value))
        if st.button("Change the rule now"):
            n = safe("admin_pkg.set_parameter", U, code, value, returns="number")
            if n is not None:
                changed()
                st.success(f"{code}: {p.num_value:g} -> {value:g}. {int(n):,} respondents recalculated.")
                if can("INDICATOR_VIEW"):
                    t = view("V_Q1_TREND", U).iloc[-1]
                    st.info(f"Youth unemployment {int(t.survey_year)} is now {t.youth_rate:.2f}% "
                            "(re-run the forecast so the predictions use the new rule).")

elif page == "Users":
    users = safe("web_pkg.list_users", U, returns="cursor")
    if users is not None:
        st.dataframe(users, hide_index=True)
        left, right = st.columns(2)
        with left, st.form("new_user", clear_on_submit=True):
            st.markdown("**New user**")
            vals = [st.text_input(x) for x in ("Username", "Full name", "Email")]
            pwd = st.text_input("Password", type="password")
            role = st.selectbox("Role", ["ANALYST", "OFFICER", "ADMIN"])
            if st.form_submit_button("Create") and safe("admin_pkg.create_user", U, *vals, pwd, role,
                                                         returns="number"):
                done("User created.")
        with right:
            st.markdown("**Activate / deactivate**")
            who = st.selectbox("User", users.username)
            active = st.radio("Status", ["Y", "N"], horizontal=True, format_func={"Y": "active", "N": "inactive"}.get)
            if st.button("Save status") and safe("admin_pkg.set_user_active", U, who, active):
                done(f"{who} is now {'active' if active == 'Y' else 'inactive'}.")

elif page == "History":
    audit = safe("web_pkg.list_audit", U, 300, returns="cursor")
    if audit is not None:
        events = st.multiselect("Event types", sorted(audit.event_type.unique()))
        st.dataframe(audit[audit.event_type.isin(events)] if events else audit, hide_index=True)
"""Cancer Burden and Health Spending Monitor for Africa - website.

Run from the project folder:
    streamlit run app/streamlit_app.py

Every button and every chart calls a PL/SQL package. The website holds no
business rules: who may see or do what is decided in PL/SQL, and when
PL/SQL refuses, its error message is shown in red.
"""
import sys
from pathlib import Path

import pandas as pd
import plotly.express as px
import plotly.graph_objects as go
import streamlit as st

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ai_assistant                                   # noqa: E402
from config import load_settings                      # noqa: E402
from db import OracleError, call_function, call_procedure, connect, report  # noqa: E402

st.set_page_config(page_title="Cancer Burden Monitor - Africa", layout="wide")

CANCERS = {"BREAST": "Breast cancer", "CERVIX": "Cervical cancer"}


# ======================================================================
# Connection and login
# ======================================================================
@st.cache_resource
def get_settings():
    return load_settings()


def get_conn():
    if "conn" not in st.session_state:
        st.session_state.conn = connect(get_settings())
    return st.session_state.conn


def show_error(e: Exception):
    st.error(str(e), icon="⛔")


def login_box():
    st.title("Cancer Burden and Health Spending Monitor for Africa")
    st.caption("Breast and cervical cancer among women in 54 African countries")
    with st.form("login"):
        username = st.text_input("Username", placeholder="analyst, officer_rwa, admin ...")
        if st.form_submit_button("Log in", type="primary"):
            try:
                info = call_function(get_conn(), "cm_report_pkg.get_user_info", username)
                st.session_state.user = info.iloc[0].to_dict()
                st.rerun()
            except OracleError as e:
                show_error(e)
    st.info("Test accounts: analyst, admin, officer_rwa, officer_ken, "
            "officer_old (inactive, to show that inactive users are blocked).")


# ======================================================================
# Dashboard
# ======================================================================
def page_dashboard(conn, user):
    is_officer = user["role_code"] == "OFFICER"
    username = user["username"]
    st.header("Dashboard" + (f" - {user['country_name']}" if is_officer else ""))

    try:
        ranking = report(conn, username, "RANKING")
        trend_change = report(conn, username, "TREND_CHANGE")
        warnings = report(conn, username, "WARNINGS")
    except OracleError as e:
        show_error(e)
        return

    year = int(ranking["year"].max()) if not ranking.empty else None

    # ---------------- Key figures ----------------
    if is_officer and not ranking.empty:
        r = ranking.iloc[0]
        c1, c2, c3, c4 = st.columns(4)
        c1.metric(f"Women who died, {year}", f"{int(r['deaths_total']):,}")
        c2.metric("Breast / cervical", f"{int(r['breast_deaths']):,} / {int(r['cervical_deaths']):,}")
        c3.metric("Rank by total deaths (of 54)", int(r["rank_by_deaths"]))
        c4.metric("Rank by death rate (of 54)", int(r["rank_by_rate"]))
    elif not ranking.empty:
        c1, c2, c3, c4 = st.columns(4)
        c1.metric(f"Women who died, {year}", f"{int(ranking['deaths_total'].sum()):,}")
        c2.metric("Most deaths", ranking.sort_values("rank_by_deaths").iloc[0]["country_name"])
        c3.metric("Highest death rate", ranking.sort_values("rank_by_rate").iloc[0]["country_name"])
        c4.metric("Warnings to 2030", len(warnings))

    # ---------------- Ranking (analysts and admins) ----------------
    if not is_officer:
        st.subheader("Which countries lose the most women?")
        left, right = st.columns([2, 1])
        measure = right.radio("Rank by", ["Total deaths", "Age-standardised death rate"],
                              help="Total deaths favours big countries; the age-standardised "
                                   "rate per 100,000 women is the fair comparison.")
        top_n = right.slider("Countries shown", 5, 54, 15)
        col = "deaths_total" if measure == "Total deaths" else "death_rate_age_std"
        data = ranking.sort_values(col, ascending=False).head(top_n)
        if col == "deaths_total":
            fig = px.bar(data, x=["breast_deaths", "cervical_deaths"], y="country_name",
                         orientation="h", labels={"value": f"Deaths in {year}", "country_name": ""},
                         color_discrete_sequence=["#D4537E", "#7F77DD"])
            fig.for_each_trace(lambda t: t.update(name="Breast" if "breast" in t.name else "Cervical"))
        else:
            fig = px.bar(data, x=col, y="country_name", orientation="h",
                         labels={col: "Deaths per 100,000 women (age-standardised)", "country_name": ""},
                         color_discrete_sequence=["#378ADD"])
        fig.update_layout(yaxis={"categoryorder": "total ascending"}, height=28 * top_n + 120,
                          legend_title_text="", margin={"t": 10})
        left.plotly_chart(fig, use_container_width=True)

    # ---------------- Trend lines ----------------
    st.subheader("Progress over time")
    try:
        countries = call_function(conn, "cm_report_pkg.get_countries", username)
    except OracleError as e:
        show_error(e)
        return
    c1, c2, c3 = st.columns(3)
    cancer = c1.selectbox("Cancer", list(CANCERS), format_func=CANCERS.get)
    metric_labels = {"death_rate_age_std": "Death rate (age-standardised, per 100,000 women)",
                     "deaths": "Number of deaths",
                     "mir_pct": "MIR (% of diagnosed women who die)"}
    metric = c2.selectbox("Show", list(metric_labels), format_func=metric_labels.get)
    if is_officer:
        chosen = [user["country_code"]]
    else:
        default = ranking.sort_values("rank_by_deaths").head(5)["country_code"].tolist()
        names = dict(zip(countries["country_code"], countries["country_name"]))
        chosen = c3.multiselect("Countries", list(names), default=default, format_func=names.get)

    frames = []
    for code in chosen:
        try:
            frames.append(report(conn, username, "TREND", cancer, code))
        except OracleError as e:
            show_error(e)
    if frames:
        # rows come from Oracle in no fixed order: sort by year so lines run left to right
        trend = pd.concat(frames).sort_values(["country_name", "year"])
        fig = px.line(trend, x="year", y=metric, color="country_name", markers=True,
                      labels={"year": "", "country_name": "Country", metric: metric_labels[metric]})
        fig.update_layout(margin={"t": 10})
        st.plotly_chart(fig, use_container_width=True)

    tc = trend_change[trend_change["cancer_code"] == cancer]
    if not tc.empty:
        counts = tc["trend"].value_counts()
        st.caption(f"Change in the age-standardised death rate since 2000 ({CANCERS[cancer].lower()}): "
                   f"{counts.get('IMPROVING', 0)} improving, {counts.get('STABLE', 0)} stable, "
                   f"{counts.get('WORSENING', 0)} worsening.")

    # ---------------- Prediction ----------------
    st.subheader("Prediction to 2030")
    p1, p2 = st.columns(2)
    if is_officer:
        pred_country = user["country_code"]
    else:
        names = dict(zip(countries["country_code"], countries["country_name"]))
        pred_country = p1.selectbox("Country", list(names),
                                    index=list(names).index("RWA") if "RWA" in names else 0,
                                    format_func=names.get)
    pred_cancer = p2.selectbox("Cancer ", list(CANCERS), format_func=CANCERS.get)
    try:
        hist = report(conn, username, "TREND", pred_cancer, pred_country).sort_values("year")
        pred = report(conn, username, "PREDICTIONS", pred_cancer, pred_country).sort_values("year")
        acc = report(conn, username, "ACCURACY")
    except OracleError as e:
        show_error(e)
        return
    fig = go.Figure()
    fig.add_scatter(x=hist["year"], y=hist["deaths"], name="Actual deaths", mode="lines+markers")
    fig.add_scatter(x=pred["year"], y=pred["linear_pred_deaths"], name="Prediction: linear trend",
                    line={"dash": "dash"})
    fig.add_scatter(x=pred["year"], y=pred["moving_avg_pred_deaths"],
                    name="Prediction: recent average change", line={"dash": "dot"})
    fig.update_layout(margin={"t": 10}, yaxis_title="Deaths per year")
    st.plotly_chart(fig, use_container_width=True)
    if not acc.empty:
        a = acc[acc["cancer"] == CANCERS[pred_cancer]].sort_values("avg_error_pct")
        best = a.iloc[0]
        st.caption(f"Backtest (predicting 2023 from data up to 2018): the {best['method']} method "
                   f"had the smaller average error ({best['avg_error_pct']}%), so it is used for warnings.")

    st.markdown("**Warnings: deaths expected to rise by 25% or more by 2030**")
    if warnings.empty:
        st.success("No warnings.")
    else:
        st.dataframe(warnings[["country_name", "cancer", "latest_deaths", "forecast_deaths",
                               "expected_rise_pct"]].sort_values("expected_rise_pct", ascending=False),
                     hide_index=True, use_container_width=True)

    # ---------------- Spending and findings (analysts and admins) ----------------
    if not is_officer:
        st.subheader("Health spending and survival")
        try:
            spend = report(conn, username, "SPENDING")
            low = report(conn, username, "LOW_SPEND")
        except OracleError as e:
            show_error(e)
            return
        fig = px.scatter(spend, x="health_spending_per_person_usd", y="mir_both_cancers",
                         hover_name="country_name", log_x=True, trendline=None,
                         labels={"health_spending_per_person_usd": "Health spending per person (US$, log scale)",
                                 "mir_both_cancers": "MIR, both cancers (%)"})
        fig.update_layout(margin={"t": 10})
        st.plotly_chart(fig, use_container_width=True)
        corr = spend["health_spending_per_person_usd"].corr(spend["mir_both_cancers"])

        st.subheader("Three findings")
        top_d = ranking.sort_values("rank_by_deaths").iloc[0]
        top_r = ranking.sort_values("rank_by_rate").iloc[0]
        worse = trend_change[trend_change["trend"] == "WORSENING"].groupby("cancer").size()
        st.info(f"**1. Most deaths is not highest risk.** {top_d['country_name']} lost the most women "
                f"({int(top_d['deaths_total']):,}) but ranks {int(top_d['rank_by_rate'])} by death rate; "
                f"{top_r['country_name']} has the highest rate ({top_r['death_rate_age_std']} per 100,000) "
                f"but ranks {int(top_r['rank_by_deaths'])} by deaths.")
        st.info("**2. Mostly getting worse since 2000.** Death rates rose in "
                + ", ".join(f"{n} countries for {c.lower()}" for c, n in worse.items()) + ".")
        st.info(f"**3. Spending matters.** Health spending per person and MIR have a correlation of "
                f"{corr:.2f}: countries that spend more tend to lose a smaller share of diagnosed women. "
                f"{len(low)} countries spend less than the median AND have a higher-than-median MIR.")


# ======================================================================
# Alerts
# ======================================================================
def page_alerts(conn, user):
    username = user["username"]
    st.header("Alerts")
    st.caption("Created automatically by a trigger when a recent MIR is above the limit set by an analyst.")
    status = st.radio("Status", ["OPEN", "ACKNOWLEDGED", "CLOSED", "All"], horizontal=True)
    try:
        alerts = call_function(conn, "cm_actions_pkg.get_alerts", username,
                               None if status == "All" else status)
    except OracleError as e:
        show_error(e)
        return
    if alerts.empty:
        st.success("No alerts with this status.")
    else:
        st.dataframe(alerts, hide_index=True, use_container_width=True)

    st.subheader("Handle an alert")
    c1, c2 = st.columns([1, 3])
    alert_id = c1.number_input("Alert ID", min_value=1, step=1)
    comment = c2.text_input("Comment (required to close)")
    b1, b2, _ = st.columns([1, 1, 4])
    if b1.button("Acknowledge"):
        try:
            for line in call_procedure(conn, "cm_actions_pkg.acknowledge_alert", username, alert_id, comment or None):
                st.success(line)
        except OracleError as e:
            show_error(e)
    if b2.button("Close"):
        try:
            for line in call_procedure(conn, "cm_actions_pkg.close_alert", username, alert_id, comment):
                st.success(line)
        except OracleError as e:
            show_error(e)


# ======================================================================
# Analyst tools
# ======================================================================
def page_data(conn, user):
    username = user["username"]
    st.header("Data loads and approval")

    st.subheader("Load the raw files again")
    st.caption("Stages the 6 CSV files (BULK COLLECT + FORALL), cleans them, and keeps rejected rows with reasons.")
    if st.button("Load all data now"):
        with st.spinner("Loading... this takes about 30 seconds"):
            try:
                out = call_procedure(conn, "cm_staging_pkg.stage_all", username)
                out += call_procedure(conn, "cm_clean_pkg.clean_all", username)
                st.code("\n".join(out))
            except OracleError as e:
                show_error(e)

    st.subheader("Load history")
    try:
        batches = call_function(conn, "cm_actions_pkg.get_load_batches", username)
        st.dataframe(batches, hide_index=True, use_container_width=True)
        summary = report(conn, username, "LOAD_SUMMARY")
        rejected = summary[summary["rejection_reason"].notna()]
        if not rejected.empty:
            st.markdown("**Rejected rows by reason**")
            st.dataframe(rejected[["batch_id", "source_code", "rejection_reason", "rows_with_reason"]],
                         hide_index=True, use_container_width=True)
    except OracleError as e:
        show_error(e)

    st.subheader("Approve a batch")
    st.caption("Health officers only see data from approved batches.")
    c1, c2 = st.columns([1, 4])
    batch_id = c1.number_input("Batch ID", min_value=1, step=1)
    if c2.button("Approve"):
        try:
            for line in call_procedure(conn, "cm_actions_pkg.approve_batch", username, batch_id):
                st.success(line)
        except OracleError as e:
            show_error(e)


def page_settings(conn, user):
    username = user["username"]
    st.header("Alert limits and predictions")

    st.subheader("MIR alert limit")
    c1, c2, c3 = st.columns([1, 1, 2])
    cancer = c1.selectbox("Cancer", list(CANCERS), format_func=CANCERS.get)
    limit = c2.number_input("Limit (%)", value=55.0 if cancer == "BREAST" else 45.0, step=1.0)
    if c3.button("Save limit"):
        try:
            for line in call_procedure(conn, "cm_actions_pkg.set_alert_limit", username, cancer, limit):
                st.success(line)
            st.caption("A trigger has re-checked the recent figures and created any new alerts.")
        except OracleError as e:
            show_error(e)

    st.subheader("Run the predictions again")
    c1, c2 = st.columns([1, 3])
    to_year = c1.number_input("Predict up to", value=2030, step=1)
    if c2.button("Run predictions"):
        try:
            for line in call_procedure(conn, "cm_predict_pkg.run_predictions", username, to_year):
                st.success(line)
        except OracleError as e:
            show_error(e)


# ======================================================================
# Admin
# ======================================================================
def page_users(conn, user):
    username = user["username"]
    st.header("Users")
    try:
        st.dataframe(call_function(conn, "cm_report_pkg.get_users", username),
                     hide_index=True, use_container_width=True)
    except OracleError as e:
        show_error(e)
        return

    st.subheader("Create a user")
    with st.form("create_user"):
        c1, c2, c3, c4 = st.columns(4)
        new_user = c1.text_input("Username")
        full_name = c2.text_input("Full name")
        role = c3.selectbox("Role", ["ANALYST", "OFFICER", "ADMIN"])
        country = c4.text_input("Country code (officers)", placeholder="RWA")
        if st.form_submit_button("Create"):
            try:
                for line in call_procedure(conn, "cm_actions_pkg.create_user", username,
                                           new_user, full_name, role, country or None):
                    st.success(line)
            except OracleError as e:
                show_error(e)

    st.subheader("Activate / deactivate")
    c1, c2, c3 = st.columns([2, 1, 1])
    target = c1.text_input("Username ")
    if c2.button("Activate"):
        try:
            for line in call_procedure(conn, "cm_actions_pkg.set_user_active", username, target, "Y"):
                st.success(line)
        except OracleError as e:
            show_error(e)
    if c3.button("Deactivate"):
        try:
            for line in call_procedure(conn, "cm_actions_pkg.set_user_active", username, target, "N"):
                st.success(line)
        except OracleError as e:
            show_error(e)


def page_history(conn, user):
    st.header("History (audit log)")
    st.caption("Recorded automatically by triggers: who changed what, and when.")
    try:
        st.dataframe(call_function(conn, "cm_actions_pkg.get_audit_log", user["username"], 200),
                     hide_index=True, use_container_width=True)
    except OracleError as e:
        show_error(e)


# ======================================================================
# Ask the data (AI)
# ======================================================================
def page_ai(conn, user):
    st.header("Ask the data")
    st.caption("A local AI model answers using only the analysis views. It can never change data, "
               "and if the data has no answer it says so.")
    question = st.text_input("Your question",
                             placeholder="Which 5 countries had the highest cervical cancer MIR in the latest year?")
    if st.button("Ask", type="primary"):
        try:
            call_procedure(conn, "cm_report_pkg.check_ai_access", user["username"])
        except OracleError as e:
            show_error(e)
            return
        with st.spinner("Thinking... (this can take up to a minute)"):
            try:
                result = ai_assistant.ask(question, get_settings())
            except ai_assistant.AIError as e:
                show_error(e)
                return
        st.markdown(f"**Answer:** {result['answer']}")
        with st.expander("How this answer was found"):
            st.code(result["sql"], language="sql", wrap_lines=True)
            st.dataframe(pd.DataFrame(result["rows"], columns=result["columns"]),
                         hide_index=True, use_container_width=True)


# ======================================================================
# Main
# ======================================================================
def main():
    if "user" not in st.session_state:
        login_box()
        return

    user = st.session_state.user
    conn = get_conn()

    with st.sidebar:
        st.markdown(f"**{user['full_name']}**  \n{user['role_name']}"
                    + (f" - {user['country_name']}" if user.get("country_name") else ""))
        pages = {"Dashboard": page_dashboard, "Alerts": page_alerts, "Ask the data": page_ai}
        if user["role_code"] == "ANALYST":
            pages |= {"Data loads": page_data, "Limits and predictions": page_settings}
        if user["role_code"] == "ADMIN":
            pages |= {"Users": page_users, "History": page_history, "Data loads": page_data}
        choice = st.radio("Go to", list(pages))
        if st.button("Log out"):
            del st.session_state.user
            st.rerun()

    pages[choice](conn, user)


main()

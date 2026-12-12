"""Screens and lookups used by more than one role."""
import os
import time

import oracledb
import pandas as pd
import streamlit as st

import ai_assistant as ai
import ai_intents as ai_fast
import ai_ollama as ai_local
import charts
import ui
from db import act, ai_conn, cached, call, query


def me():
    return st.session_state.get("user_id")


def districts():
    return cached("SELECT district_id, district_name, province FROM districts ORDER BY district_name")


def config():
    """Business-rule parameters, so texts always show the limits Oracle really uses."""
    df = cached("SELECT config_key, config_value FROM system_config")
    return dict(zip(df.config_key, df.config_value))


def kpis():
    return cached("SELECT * FROM v_dashboard_kpis").iloc[0]


def account():
    return cached("SELECT user_id, username, full_name, email, phone, account_status, created_at, last_login_at "
                  "FROM v_user_accounts WHERE user_id = :1", [me()]).iloc[0]


def profile_card():
    u = account()
    with ui.card("profile"):
        ui.facts([("Full name", u.full_name), ("Username", u.username), ("E-mail", u.email), ("Phone", u.phone),
                  ("Account", (ui.pill(u.account_status),)), ("Member since", ui.day(u.created_at))])
    st.caption("These details cannot be changed in the app yet.")


def payment_status(order):
    """Wording for one row of V_ORDER_DETAILS. Paid amounts in that view leave out refunded payments."""
    if order.paid_rwf >= order.order_total_rwf:
        return "PAID"
    return "REFUNDED" if order.refund_status == "PAID" else "NOT_PAID"


def sellers():
    return cached("SELECT seller_id, business_name, rdb_reg_number, district_name, province, seller_status, status_reason, "
                  "current_trust_score, latest_licence_status, licence_expiry FROM v_seller_directory "
                  "ORDER BY current_trust_score, seller_id")


def choose_seller(key, df=None):
    """Type-to-search seller box. Returns the seller row or None."""
    df = sellers() if df is None else df
    if df.empty:
        ui.empty("No sellers match these filters", ic="storefront")
        return None
    sid = ui.pick("Choose a seller (type a name to search)", df, "seller_id", "business_name", "seller_status", key=key)
    return df[df.seller_id == sid].iloc[0]


# -------------------------------------------------------------- Trust Score
def trust_panel(seller_id):
    """Latest Trust Score with the penalties Oracle stored when it calculated the score."""
    df = cached("SELECT score_value, late_penalty, complaint_penalty, review_penalty, violation_penalty, delivered_orders, "
                "late_orders, complaints_total, ack_missed, resp_missed, suspicious_days, active_violations, calculated_at "
                "FROM v_trust_score_history WHERE seller_id = :1 ORDER BY score_id DESC FETCH FIRST 1 ROWS ONLY", [int(seller_id)])
    if df.empty:
        ui.empty("No Trust Score yet", "The score appears after the first calculation.", "speed")
        return
    t, c = df.iloc[0], config()
    ui.trust(float(t.score_value), [
        ("Late deliveries", t.late_penalty, c["TS_W_LATE"], f"{t.late_orders:,} of {t.delivered_orders:,} orders late"),
        ("Complaint handling", t.complaint_penalty, c["TS_W_ACK"] + c["TS_W_RESP"],
         f"{t.ack_missed + t.resp_missed:,} missed deadlines"),
        ("Suspicious reviews", t.review_penalty, c["TS_CAP_SUSP"], f"{t.suspicious_days:,} flagged days"),
        ("Violations", t.violation_penalty, c["TS_CAP_VIOL"], f"{t.active_violations:,} active"),
    ])
    st.caption(f"Starts at 100 and loses points for the reasons shown. Calculated by Oracle on {ui.day(t.calculated_at)}. "
               "New sellers start slightly below 100 because the platform's average late rate is counted in.")


def trust_history(seller_id):
    hist = cached("SELECT calculated_at, score_value, trigger_event FROM v_trust_score_history WHERE seller_id = :1 "
                  "ORDER BY score_id", [int(seller_id)])
    if len(hist) < 2:
        ui.empty("Trust Score history", "The chart appears after the score has been calculated at least twice.", "show_chart")
    else:
        charts.line(hist, "calculated_at", "score_value", "Trust Score history")


def seller_file(seller_id):
    """Everything on record about one seller: score, evidence, decisions, violations. Read-only."""
    s = cached("SELECT * FROM v_seller_directory WHERE seller_id = :1", [int(seller_id)]).iloc[0]
    with ui.card("seller_file"):
        ui.facts([("Seller", s.business_name), ("RDB registration", s.rdb_reg_number), ("District", s.district_name),
                  ("Seller status", (ui.pill(s.seller_status),)), ("RDB licence", (ui.pill(s.latest_licence_status),)),
                  ("Licence valid until", ui.day(s.licence_expiry))])
        if s.status_reason:
            st.caption(f"Reason for the status: {s.status_reason}")
        trust_panel(seller_id)
    t1, t2, t3, t4 = st.tabs(["Evidence", "Decisions", "Violations", "Score history"])
    with t1:
        st.caption("Evidence can only be added, never changed: it stays after any later status change.")
        ui.table(cached("SELECT recorded_at, evidence_type, summary, seller_status_at_time, trust_score_at_time, recorded_by_name "
                        "FROM v_rica_evidence WHERE seller_id = :1 ORDER BY evidence_id DESC", [int(seller_id)]))
    with t2:
        ui.table(cached("SELECT decided_at, decision_type, decided_by_name, reason FROM v_rica_decisions WHERE seller_id = :1 "
                        "ORDER BY decision_id DESC", [int(seller_id)]))
    with t3:
        ui.table(cached("SELECT violation_id, violation_type, severity, violation_date, violation_status, description "
                        "FROM v_rica_violations WHERE seller_id = :1 ORDER BY violation_id DESC", [int(seller_id)]))
    with t4:
        trust_history(seller_id)


# ---------------------------------------------------------------- complaints
def deadline_state(df):
    """One readable deadline column from the flags the view calculates."""
    late = ((df.complaint_status == "OPEN") & (df.ack_missed == "Y")) | \
           (df.complaint_status.isin(["OPEN", "ACKNOWLEDGED"]) & (df.response_missed == "Y"))
    waiting = df.complaint_status.isin(["OPEN", "ACKNOWLEDGED"])
    out = pd.Series("CLOSED", index=df.index).where(~waiting, "ON_TRACK").mask(late, "OVERDUE")
    return out.mask(df.complaint_status == "RESPONDED", "RESPONDED")


def complaint_counts():
    return cached("SELECT COUNT(*) total, NVL(SUM(CASE WHEN complaint_status IN ('OPEN','ACKNOWLEDGED') THEN 1 ELSE 0 END), 0) waiting, "
                  "NVL(SUM(CASE WHEN (complaint_status = 'OPEN' AND ack_missed = 'Y') OR (complaint_status IN ('OPEN','ACKNOWLEDGED') "
                  "AND response_missed = 'Y') THEN 1 ELSE 0 END), 0) overdue, NVL(SUM(CASE WHEN ack_missed = 'Y' THEN 1 ELSE 0 END), 0) "
                  "ack_missed, NVL(SUM(CASE WHEN response_missed = 'Y' THEN 1 ELSE 0 END), 0) response_missed "
                  "FROM v_complaint_status").iloc[0]


def complaints_monitor():
    """Complaint list with filters, newest first. Read-only."""
    c1, c2 = st.columns([1, 2])
    status = c1.multiselect("Status", ["OPEN", "ACKNOWLEDGED", "RESPONDED", "CLOSED"], format_func=ui.words,
                            placeholder="All statuses", key="cm_status")
    text = c2.text_input("Search seller or complaint text", icon=":material/search:", key="cm_text")
    df = cached("SELECT complaint_id, business_name, complaint_status, ack_missed, response_missed, filed_at, ack_deadline, "
                "response_deadline, complaint_text, response_text FROM v_complaint_status "
                "WHERE (:t IS NULL OR INSTR(UPPER(business_name || ' ' || complaint_text), UPPER(:t)) > 0) "
                "AND (:s IS NULL OR INSTR(:s, complaint_status) > 0) ORDER BY complaint_id DESC FETCH FIRST 1000 ROWS ONLY",
                {"t": text.strip() or None, "s": ",".join(status) or None})
    if not df.empty:
        df.insert(3, "deadline", deadline_state(df))
    ui.table(df, empty_text="No complaints match these filters")
    if len(df) == 1000:
        st.caption("Showing the newest 1,000. Use the search box to find older complaints.")


def complaint_trend(key):
    m = cached("SELECT month_start, complaints, missed_ack, missed_response FROM v_q2_timeliness_by_month ORDER BY month_start")
    if m.empty:
        ui.empty("Complaints per month", ic="bar_chart")
        return
    m = ui.year_filter(m, "month_start", key)
    c1, c2 = st.columns(2)
    with c1:
        charts.monthly_bar(m, "month_start", "complaints", "Complaints per month")
    with c2:
        charts.line(m[["month_start", "missed_ack", "missed_response"]].melt("month_start", var_name="deadline", value_name="complaints"),
                    "month_start", "complaints", "Missed legal deadlines per month", color="deadline")
    st.caption("Handling times of imported complaints are simulated, because the Olist data has no seller responses.")


# --------------------------------------------------------------- monitoring
def suspicious_list():
    return cached("SELECT * FROM v_q3_suspicious_reviews ORDER BY flagged_days DESC, max_five_star_in_one_day DESC")


def suspicious_reviews():
    limit = int(config()["SUSPICIOUS_5STAR_THRESHOLD"])
    ui.banner("info", f"More than {limit} five-star reviews in one day is flagged",
              "Oracle flags the seller automatically and lowers the Trust Score. A flag is a warning sign, not proof.")
    df = suspicious_list()
    charts.bar(df.head(15), "business_name", "flagged_days", "Sellers with flagged days", horizontal=True)
    ui.table(df, empty_text="No suspicious review patterns found")


def violations_by_month(key):
    df = cached("SELECT TRUNC(violation_date, 'MM') month_start, COUNT(*) violations FROM v_violation_list "
                "WHERE violation_status <> 'DISMISSED' GROUP BY TRUNC(violation_date, 'MM') ORDER BY 1")
    if not df.empty:
        df = ui.year_filter(df, "month_start", key)
    charts.monthly_bar(df, "month_start", "violations", "Violations per month (not dismissed)")


def violations_by_category():
    charts.bar(cached("SELECT violation_type, active_violations FROM v_violations_by_category WHERE active_violations > 0 "
                      "ORDER BY active_violations DESC"),
               "violation_type", "active_violations", "Active violations by category", horizontal=True)


def trust_distribution():
    charts.bar(cached("SELECT band, sellers FROM v_trust_score_distribution ORDER BY band_order"), "band", "sellers",
               "Sellers by Trust Score")


def filter_sellers(key):
    """Seller filters. Returns the matching rows of sellers()."""
    df = sellers()
    c1, c2, c3 = st.columns([2, 1, 1])
    text = c1.text_input("Search name or RDB number", icon=":material/search:", key=f"{key}_text")
    status = c2.multiselect("Status", ["ACTIVE", "PENDING", "BLOCKED", "SUSPENDED"], format_func=ui.words,
                            placeholder="All", key=f"{key}_status")
    prov = c3.multiselect("Province", sorted(df.province.unique()), placeholder="All", key=f"{key}_prov")
    df = ui.search(df, text, "business_name", "rdb_reg_number")
    if status:
        df = df[df.seller_status.isin(status)]
    if prov:
        df = df[df.province.isin(prov)]
    return df


def late_deliveries(key):
    o = cached("SELECT * FROM v_q4_late_overall").iloc[0]
    d = cached("SELECT * FROM v_q4_late_by_district ORDER BY late_pct DESC")
    ui.stats([("Delivered orders", int(o.delivered_orders), "local_shipping"),
              ("Delivered late", int(o.late_orders), "schedule", "", "warn"), ("Share late", f"{o.late_pct}%", "percent")])
    big = st.slider("Only districts with at least this many delivered orders", 0, 500, 50, 10, key=key)
    charts.sequential_bar(d[d.delivered_orders >= big], "district_name", "late_pct", "Late deliveries by district (%)", height=620)
    ui.table(d)


# ------------------------------------------------------- analysis questions
def open_forecast_warnings():
    """Warnings Oracle raised in PREDICTION_PKG.RAISE_WARNING that no officer has acknowledged yet."""
    return cached("SELECT warning_id, target_month, severity, pct_above, message FROM v_forecast_warnings "
                  "WHERE warning_status = 'OPEN' ORDER BY warning_id DESC")


def forecast_warnings(can_acknowledge, key):
    """Show each open forecast warning; Compliance Officers can acknowledge it (with a note)."""
    for w in open_forecast_warnings().itertuples():
        month = f"{pd.to_datetime(w.target_month):%B %Y}"
        ui.banner("bad" if w.severity == "HIGH" else "warn",
                  f"Forecast warning: complaints in {month} are expected {w.pct_above:,.0f}% above a usual month",
                  w.message)
        if can_acknowledge:
            with st.form(f"{key}_ack_{w.warning_id}", border=False):
                c1, c2 = st.columns([3, 1], vertical_alignment="bottom")
                note = c1.text_input("What will you do about it?", placeholder="For example: extra staff on complaint handling")
                if c2.form_submit_button("Acknowledge", icon=":material/done:", width="stretch"):
                    if not note.strip():
                        st.error("Please write what you will do. It is kept in the audit log.")
                    else:
                        act("proc", "OFFICER_PKG.ACKNOWLEDGE_FORECAST_WARNING", me(), int(w.warning_id), note.strip(),
                            success="Warning acknowledged. Your note is in the audit log.")


def forecast(can_run):
    if can_run and st.button("Recalculate forecast", icon=":material/refresh:"):
        act("func", "OFFICER_PKG.RUN_FORECAST", me(), success="Forecast {value} calculated and stored.")
    forecast_warnings(can_run, "fc")
    fc = cached("SELECT * FROM v_q6_latest_forecast ORDER BY method")
    if fc.empty:
        ui.empty("No forecast yet", "A Compliance Officer can calculate it.", "trending_up")
        return
    ui.stats([(f"{ui.words(r.method)} for {pd.to_datetime(r.target_month):%b %Y}", f"{r.predicted_value:,.0f} complaints",
               "trending_up", f"Average error {r.mae:,.1f}" + (" - more accurate method" if r.is_best == "Y" else ""))
              for r in fc.itertuples()])
    run = int(fc.run_id[0])
    actual = cached("SELECT month_start, complaints value FROM v_q6_monthly_complaints WHERE complete_month = 'Y' ORDER BY month_start")
    bt = cached("SELECT target_month, method, actual_value, predicted_value, abs_error, model_params FROM v_q6_predictions "
                "WHERE run_id = :1 AND prediction_kind = 'BACKTEST' ORDER BY target_month, method", [run])
    tested = bt.rename(columns={"target_month": "month_start", "predicted_value": "value"})
    tested["series"] = tested.method.map(ui.words) + " (test)"
    charts.line(pd.concat([actual.assign(series="Actual complaints"), tested[["month_start", "value", "series"]]]),
                "month_start", "value", "Monthly complaints compared with tested predictions", color="series", height=400)
    ui.table(bt)
    st.caption(f"Forecast {run} uses {int(fc.months_used[0])} complete months from {pd.to_datetime(fc.first_month[0]):%b %Y} to "
               f"{pd.to_datetime(fc.last_month[0]):%b %Y}. The last {int(fc.test_months[0])} months were used to test the methods.")


def analysis(can_run_forecast=False):
    """The six project questions."""
    q1, q2, q3, q4, q5, q6 = st.tabs(["Q1 Violations", "Q2 Complaint speed", "Q3 Suspicious reviews",
                                      "Q4 Late deliveries", "Q5 Late vs complaints", "Q6 Forecast"])
    with q1:
        c1, c2 = st.columns(2)
        top = cached("SELECT * FROM v_q1_seller_violations ORDER BY total_violations DESC FETCH FIRST 50 ROWS ONLY")
        with c1:
            violations_by_category()
        with c2:
            charts.bar(top.head(10), "business_name", "total_violations", "Sellers with most active violations", horizontal=True)
        ui.table(top)
    with q2:
        ui.table(cached("SELECT * FROM v_q2_complaint_timeliness"))
        complaint_trend("q2_year")
    with q3:
        suspicious_reviews()
    with q4:
        late_deliveries("q4_min")
    with q5:
        lv = cached("SELECT * FROM v_q5_late_vs_complaints")
        c1, c2 = st.columns(2)
        with c1:
            charts.bar(lv, "delivery_group", "complaint_rate_pct", "Orders with a complaint (%)")
        with c2:
            charts.bar(lv, "delivery_group", "avg_review_score", "Average review score")
        charts.bar(cached("SELECT bucket, complaint_rate_pct FROM v_q5_by_days_late ORDER BY bucket_order"),
                   "bucket", "complaint_rate_pct", "Orders with a complaint (%) by days late")
        ui.table(cached("SELECT * FROM v_q5_correlation"))
    with q6:
        forecast(can_run_forecast)


def compliance_report():
    df = cached("SELECT * FROM v_rica_compliance_report ORDER BY active_violations DESC, current_trust_score")
    c1, c2, c3 = st.columns([2, 1, 1])
    text = c1.text_input("Search seller", icon=":material/search:", key="rep_text")
    dist = c2.multiselect("District", sorted(df.district_name.unique()), placeholder="All", key="rep_dist")
    status = c3.multiselect("Seller status", sorted(df.seller_status.unique()), format_func=ui.words, placeholder="All", key="rep_status")
    df = ui.search(df, text, "business_name")
    if dist:
        df = df[df.district_name.isin(dist)]
    if status:
        df = df[df.seller_status.isin(status)]
    ui.table(df, height=460, empty_text="No sellers match these filters")
    st.download_button(f"Download {len(df):,} rows (CSV)", df.to_csv(index=False), "sokotrust_compliance_report.csv",
                       icon=":material/download:", disabled=df.empty)


def audit_log(key, user=True):
    """Who did what. Filters run in Oracle because the log is long."""
    c1, c2, c3, c4 = st.columns(4)
    who = c1.text_input("Username", key=f"{key}_user") if user else ""
    tbl = c2.text_input("Table (for example SELLERS)", key=f"{key}_table")
    outcome = c3.selectbox("Outcome", [None, "SUCCESS", "DENIED", "FAILED"], key=f"{key}_outcome",
                           format_func=lambda v: "All" if v is None else ui.words(v))
    rec = c4.text_input("Record ID", key=f"{key}_rec")
    ui.table(cached("SELECT * FROM v_rica_audit WHERE (:w IS NULL OR INSTR(app_username, LOWER(:w)) > 0) "
                    "AND (:t IS NULL OR table_name = UPPER(:t)) AND (:o IS NULL OR outcome = :o) AND (:r IS NULL OR record_id = :r) "
                    "ORDER BY audit_id DESC FETCH FIRST 500 ROWS ONLY",
                    {"w": who.strip() or None, "t": tbl.strip() or None, "o": outcome, "r": rec.strip() or None}),
             height=520, empty_text="No activity matches these filters")


# ------------------------------------------------------------- AI assistant
def ai_mode():
    """ollama (default), anthropic or offline. Ollama falls back to keyword mode when it is not running."""
    provider = os.getenv("SOKO_AI_PROVIDER", "ollama").strip().lower()
    if provider == "ollama":
        # Once Ollama has answered, trust it for 5 minutes instead of checking on every click: a busy
        # Ollama can be slow to answer the check. If it stops, the answer falls back to keyword mode anyway.
        now = time.time()
        if now - st.session_state.get("_ollama_ok_at", 0) > 300:
            if not ai_local.ollama_available():
                return "offline"
            st.session_state["_ollama_ok_at"] = now
        return "ollama"
    if provider == "anthropic" and os.getenv("ANTHROPIC_API_KEY"):
        return "anthropic"
    return "offline"


AI_EXAMPLES = ["How many sellers are suspended and how many complaints are unanswered?",
               "Which sellers break the rules most often, and which rules?",
               "How many complaints are expected next month?",
               "Why does seller 12 have its current Trust Score?"]


def _ai_answer(q, mode):
    """One answer as {answer, sources, tables}, only ever from the database (or the fixed
    "does not contain this information" message)."""
    def run_query(sql):
        return query(sql, connection=ai_conn())

    def keyword(q):
        """Keyword mode: the fast router's exact phrases first, then the older keyword rules."""
        cue = ai_fast.classify_offline(q)
        return ai_fast.answer(cue["intent"], cue["seller_id"], run_query) if cue else ai.answer_offline(q, run_query)

    try:
        if mode == "ollama":
            try:
                c = ai_fast.classify(q)        # a phrase rule, or a short JSON reply from the model
                if c["intent"] != ai_fast.OTHER_DATA:   # a fixed query, or the fixed "not in the data" message
                    res = ai_fast.answer(c["intent"], c["seller_id"], run_query)
                else:                          # a database question outside the list: the model writes the SQL
                    r = ai_local.ask(q, ai_conn(), stream=True)
                    res = {"answer": r["answer"], "sources": [r["sql"]] if r["sql"] else [],
                           "tables": [("Rows used for the answer", pd.DataFrame(r["rows"], columns=r["columns"]))]
                           if r["rows"] else []}
                    if (r["sql"] and not r["rows"] and isinstance(r["answer"], str)
                            and r["answer"].startswith("I could not")):
                        fallback = keyword(q)
                        if fallback["sources"]:   # keyword mode knows this question
                            res = fallback
                            res["answer"] = ("The local model wrote a query Oracle could not run, "
                                             "so keyword mode answered. " + res["answer"])
            except OSError:   # Ollama stopped or timed out: answer in keyword mode instead
                res = keyword(q)
                res["answer"] = "The local model did not answer, so keyword mode was used. " + res["answer"]
        elif mode == "anthropic":
            cols = query("SELECT table_name, LISTAGG(LOWER(column_name), ',') WITHIN GROUP (ORDER BY column_id) cols "
                         "FROM all_tab_columns WHERE owner = 'SOKOTRUST' AND table_name LIKE 'AI\\_%' ESCAPE '\\' "
                         "GROUP BY table_name", connection=ai_conn())
            res = ai.answer_with_llm(q, run_query, dict(zip(cols.table_name, cols.cols)))
        else:
            res = keyword(q)
    except ai.UnsafeQuery as e:
        res = {"answer": f"Refused: {e}", "sources": [], "tables": []}
    except oracledb.DatabaseError as e:
        res = {"answer": f"Database refused the query: {str(e).splitlines()[0]}", "sources": [], "tables": []}
    return res


def _ai_message(m):
    """Draw one chat message."""
    if m["role"] == "user":
        with st.chat_message("user", avatar=":material/person:"):
            st.markdown(m["content"])
        return
    with st.chat_message("assistant", avatar=":material/verified_user:"):
        st.markdown(m["content"])
        if m["sources"]:
            st.caption(":material/database: From the SokoTrust database, read-only.")
        if m["sources"] or m["tables"]:
            with st.expander("SQL and rows used"):
                for sql in m["sources"]:
                    st.code(sql, language="sql")
                for title, df in m["tables"]:
                    st.caption(title)
                    ui.table(df, height=min(400, 35 * (len(df) + 1) + 20))   # room for the sideways scrollbar


def ai_page():
    mode = ai_mode()
    ollama_off = mode == "offline" and os.getenv("SOKO_AI_PROVIDER", "ollama").strip().lower() == "ollama"
    model = {"ollama": f"{ai_local.OLLAMA_MODEL} \u00b7 on this computer", "anthropic": "Claude API",
             "offline": "Keyword mode"}[mode]
    about = {"ollama": "Ask about sellers, licences, Trust Scores, complaints, violations, suspicious reviews, "
                       "late deliveries and complaint forecasts. Answers come only from the SokoTrust database, "
                       "read-only.",
             "anthropic": "Ask about sellers, licences, complaints and violations. Answers come from Oracle, read-only.",
             "offline": "Keyword mode understands the questions below about the database."
                        + (" Start Ollama to ask in your own words." if ollama_off else "")}[mode]
    chat = st.session_state.setdefault("ai_chat", [])
    # The input box is pinned to the bottom of the page wherever it is called.
    typed = st.chat_input("Ask about sellers, complaints or violations")
    q = typed or st.session_state.pop("ai_pending", None)

    if not chat and not q:
        st.html(f'<div class="sk-ai-hero"><span class="mark">{ui.icon("verified_user")}</span>'
                f'<h2>How can I help?</h2><p>{about}</p><span class="sk-ai-model">{ui.icon("memory")}{model}</span></div>')
        with st.container(key="ai_sugg"):
            cols = st.columns(2)
            for i, ex in enumerate(AI_EXAMPLES):
                if cols[i % 2].button(ex, key=f"ai_sugg_{i}", use_container_width=True):
                    st.session_state.ai_pending = ex
                    st.rerun()
    elif chat:
        with st.container(key="ai_top"):
            left, right = st.columns([4, 1])
            left.html(f'<span class="sk-ai-model">{ui.icon("memory")}{model}</span>')
            if right.button("New chat", icon=":material/add:", key="ai_new", use_container_width=True):
                st.session_state.ai_chat = []
                st.rerun()
        for m in chat:
            _ai_message(m)

    if q:
        user = {"role": "user", "content": q}
        _ai_message(user)
        with st.chat_message("assistant", avatar=":material/verified_user:"):
            with st.spinner("Thinking..." + (" Usually a few seconds." if mode == "ollama" else "")):
                res = _ai_answer(q, mode)
            if not isinstance(res["answer"], str):    # the model's answer, shown as it is written
                try:
                    res["answer"] = st.write_stream(res["answer"])
                except OSError:
                    res["answer"] = "The local model stopped before finishing its answer. Please ask again."
        chat += [user, {"role": "assistant", "content": res["answer"],
                        "sources": res["sources"], "tables": res["tables"]}]
        st.rerun()

    with st.expander("Prove that the assistant cannot change data"):
        if st.button("Try: DELETE FROM sokotrust.ai_violations"):
            try:
                with ai_conn().cursor() as cur:
                    cur.execute("DELETE FROM sokotrust.ai_violations")
                st.error("Unexpected: the delete was accepted")
                ai_conn().rollback()
            except oracledb.DatabaseError as e:
                st.success(f"Oracle refused it: {str(e).splitlines()[0]}")


AI_PAGE = ("AI Assistant", "smart_toy", "Chat about sellers, complaints, violations and more", ai_page)

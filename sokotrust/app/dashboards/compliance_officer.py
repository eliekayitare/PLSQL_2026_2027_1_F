"""Compliance officer: alerts, violations, suspensions and monitoring.

The rules themselves (72 hours, 15 days, review limit, suspension) run in Oracle.
These screens show their results and send the officer's decisions to OFFICER_PKG.
"""
import streamlit as st

import charts
import ui
from dashboards import shared
from dashboards.shared import me
from db import act, cached

AT_RISK = 60      # display filter only: sellers below this score that are not suspended yet


def alerts():
    return cached("SELECT alert_id, seller_id, business_name, alert_type, severity, alert_status, raised_at, message, "
                  "current_trust_score, seller_status, resolution_note FROM v_alert_queue ORDER BY alert_id DESC")


def violations():
    return cached("SELECT violation_id, seller_id, business_name, violation_type, severity, violation_date, violation_status, "
                  "description, seller_status FROM v_violation_list ORDER BY violation_id DESC")


def violation_types():
    df = cached("SELECT violation_type, description FROM violation_types ORDER BY violation_type")
    return dict(zip(df.violation_type, df.description))


def at_risk():
    df = shared.sellers()
    return df[(df.current_trust_score < AT_RISK) & (df.seller_status != "SUSPENDED")]


def record_violation(seller_id, kind, note, alert_id=None):
    act("func", "OFFICER_PKG.RECORD_VIOLATION", me(), int(seller_id), kind, note, alert_id,
        success="Violation {value} recorded. Oracle updated the Trust Score and checked the suspension rule.")


def overview():
    k, c, risk = shared.kpis(), shared.complaint_counts(), at_risk()
    v = violations()
    ui.stats([("Total violations", len(v), "report"), ("Active violations", int(k.active_violations), "gavel", "Not dismissed"),
              ("Overdue complaints", int(c.overdue), "alarm", "", "bad" if c.overdue else ""),
              ("Active alerts", int(k.open_alerts), "notifications_active", "", "warn" if k.open_alerts else ""),
              ("Suspended sellers", int(k.suspended_sellers), "person_off"),
              ("Sellers at risk", len(risk), "trending_down", f"Score below {AT_RISK}, not suspended", "warn" if len(risk) else ""),
              ("Average Trust Score", float(k.avg_trust_score or 0), "speed")])
    a = alerts()
    urgent = a[(a.alert_status != "RESOLVED") & (a.severity == "CRITICAL")]
    if not urgent.empty:
        ui.banner("bad", f"{len(urgent)} critical alert(s) need attention", "Open the Alert Centre to investigate them.")
    shared.forecast_warnings(True, "ov")
    c1, c2 = st.columns(2)
    with c1:
        shared.violations_by_category()
    with c2:
        shared.trust_distribution()
    shared.violations_by_month("ov_year")
    ui.section("Newest alerts")
    ui.table(a[a.alert_status != "RESOLVED"].head(6)[["alert_id", "business_name", "alert_type", "severity", "raised_at", "alert_status"]],
             empty_text="No active alerts")
    st.button("Open the Alert Centre", type="primary", on_click=ui.go, args=["Alert Centre"])


def alert_centre():
    a = alerts()
    c1, c2, c3, c4 = st.columns([1.3, 1, 1.3, 1.4])
    status = c1.multiselect("Status", ["OPEN", "INVESTIGATING", "RESOLVED"], default=["OPEN", "INVESTIGATING"], format_func=ui.words)
    sev = c2.multiselect("Severity", ["CRITICAL", "HIGH", "MEDIUM", "LOW"], format_func=ui.words, placeholder="All")
    kind = c3.multiselect("Type", sorted(a.alert_type.unique()), format_func=ui.words, placeholder="All")
    text = c4.text_input("Search seller", icon=":material/search:")
    df = ui.search(a, text, "business_name")
    for col, chosen in (("alert_status", status), ("severity", sev), ("alert_type", kind)):
        if chosen:
            df = df[df[col].isin(chosen)]
    ui.table(df[["alert_id", "business_name", "alert_type", "severity", "alert_status", "raised_at", "message"]],
             empty_text="No alerts match these filters")
    if df.empty:
        return
    aid = ui.pick("Choose an alert", df, "alert_id", "alert_type", "business_name")
    x = df[df.alert_id == aid].iloc[0]
    with ui.card("alert"):
        ui.facts([("Seller", x.business_name), ("Seller status", (ui.pill(x.seller_status),)), ("Trust Score", f"{x.current_trust_score:.1f}"),
                  ("Severity", (ui.pill(x.severity),)), ("Alert status", (ui.pill(x.alert_status),)), ("Detected", ui.day(x.raised_at))])
        st.markdown(f"**{ui.words(x.alert_type)}**")
        st.text(x.message)
        if not ui.missing(x.resolution_note):
            st.caption(f"Resolution: {x.resolution_note}")
        if x.alert_status != "RESOLVED":
            b1, b2, b3 = st.columns(3)
            if x.alert_status == "OPEN" and b1.button("Start investigating", type="primary", icon=":material/search:", width="stretch"):
                act("proc", "OFFICER_PKG.UPDATE_ALERT", me(), aid, "INVESTIGATING", None, success="You are now investigating this alert.")
            if b2.button("Resolve", icon=":material/task_alt:", width="stretch"):
                ui.confirm("Close this alert as resolved?", "Resolve alert", lambda note: act(
                    "proc", "OFFICER_PKG.UPDATE_ALERT", me(), aid, "RESOLVED", note, success="Alert resolved."), reason="required")
            if b3.button("Record a violation", icon=":material/gavel:", width="stretch"):
                violation_dialog(int(x.seller_id), x.business_name, aid)
    with st.expander("Evidence about this seller", icon=":material/folder_open:"):
        ui.table(cached("SELECT recorded_at, evidence_type, summary, seller_status_at_time, trust_score_at_time FROM v_rica_evidence "
                        "WHERE seller_id = :1 ORDER BY evidence_id DESC", [int(x.seller_id)]))


@st.dialog("Record a violation")
def violation_dialog(seller_id, name, alert_id=None, kind="OTHER"):
    types = violation_types()
    st.write(f"Seller: **{name}**")
    chosen = st.selectbox("Type of violation", list(types), index=list(types).index(kind), format_func=ui.words, key="vio_type")
    st.caption(types[chosen])
    note = st.text_area("What happened? (required)", max_chars=500, key="vio_note")
    st.caption("This lowers the Trust Score and can suspend the seller automatically (Rule 8).")
    if st.button("Record violation", type="primary", width="stretch", key="vio_yes"):
        if not note.strip():
            st.error("Please describe what happened.")
        else:
            record_violation(seller_id, chosen, note.strip(), alert_id)


def violations_page():
    df = violations()
    c1, c2, c3 = st.columns([1, 1.4, 1.6])
    status = c1.multiselect("Status", ["OPEN", "CONFIRMED", "DISMISSED"], format_func=ui.words, placeholder="All")
    kind = c2.multiselect("Type", sorted(df.violation_type.unique()), format_func=ui.words, placeholder="All")
    text = c3.text_input("Search seller or description", icon=":material/search:")
    df = ui.search(df, text, "business_name", "description")
    if status:
        df = df[df.violation_status.isin(status)]
    if kind:
        df = df[df.violation_type.isin(kind)]
    ui.table(df.drop(columns="seller_id"), empty_text="No violations match these filters")
    if df.empty:
        return
    vid = ui.pick("Choose a violation", df, "violation_id", "violation_type", "business_name", "violation_status")
    x = df[df.violation_id == vid].iloc[0]
    with ui.card("violation"):
        ui.facts([("Seller", x.business_name), ("Type", ui.words(x.violation_type)), ("Severity", (ui.pill(x.severity),)),
                  ("Status", (ui.pill(x.violation_status),)), ("Date", ui.day(x.violation_date))])
        st.text(x.description)
        a, b = st.columns(2)
        if x.violation_status != "CONFIRMED" and a.button("Confirm violation", type="primary", width="stretch"):
            ui.confirm(f"Confirm violation {vid}?", "Confirm violation", lambda note: act(
                "proc", "OFFICER_PKG.CONFIRM_VIOLATION", me(), vid, note, success="Violation confirmed."), reason="required")
        if x.violation_status != "DISMISSED" and b.button("Dismiss violation", width="stretch"):
            ui.confirm(f"Dismiss violation {vid}? The seller's Trust Score will be recalculated.", "Dismiss violation", lambda note: act(
                "proc", "OFFICER_PKG.DISMISS_VIOLATION", me(), vid, note, success="Violation dismissed. The Trust Score was recalculated."),
                reason="required")


def seller_actions(s):
    a, b = st.columns(2)
    if s.seller_status == "SUSPENDED":
        if a.button("Reactivate seller", type="primary", icon=":material/restart_alt:", width="stretch"):
            ui.confirm(f"Reactivate {s.business_name}? They can sell again if their RDB licence is valid.", "Reactivate seller",
                       lambda note: act("proc", "OFFICER_PKG.REACTIVATE_SELLER", me(), int(s.seller_id), note, success="Seller reactivated."),
                       reason="required")
    elif a.button("Suspend seller", icon=":material/person_off:", width="stretch"):
        ui.confirm(f"Suspend {s.business_name}? Their products will be hidden and sales will stop.", "Suspend seller",
                   lambda note: act("proc", "OFFICER_PKG.SUSPEND_SELLER", me(), int(s.seller_id), note, success="Seller suspended."),
                   reason="required")
    if b.button("Record a violation", icon=":material/gavel:", width="stretch"):
        violation_dialog(int(s.seller_id), s.business_name)


def monitoring():
    st.caption(f"Automatic suspension rule in force: {cached('SELECT officer_pkg.suspension_rule rule_text FROM dual').rule_text[0]}")
    df = shared.filter_sellers("mon")
    ui.table(df[["seller_id", "business_name", "district_name", "seller_status", "current_trust_score", "latest_licence_status",
                 "status_reason"]], height=320, empty_text="No sellers match these filters")
    s = shared.choose_seller("mon_seller", df)
    if s is not None:
        seller_actions(s)
        shared.seller_file(s.seller_id)


def complaints():
    c = shared.complaint_counts()
    ui.stats([("All complaints", int(c.total), "feedback"), ("Waiting for the seller", int(c.waiting), "hourglass_top"),
              ("Overdue now", int(c.overdue), "alarm", "", "bad" if c.overdue else ""),
              ("Late acknowledgements", int(c.ack_missed), "timer_off", "More than 72 hours, all time"),
              ("Late responses", int(c.response_missed), "event_busy", "More than 15 days, all time")])
    shared.complaints_monitor()
    ui.section("Deadline checks", "Oracle runs these automatically every 15 minutes and every hour. Run them now to see the result immediately.")
    a, b = st.columns(2)
    if a.button("Check 72-hour acknowledgements now", width="stretch"):
        act("proc", "COMPLAINT_PKG.CHECK_ACK_DEADLINES", success="Acknowledgement deadlines checked. New alerts are in the Alert Centre.")
    if b.button("Check 15-day responses now", width="stretch"):
        act("proc", "COMPLAINT_PKG.CHECK_RESPONSE_DEADLINES", success="Response deadlines checked. New violations are recorded.")
    ui.section("Trends")
    shared.complaint_trend("cmp_year")


def suspicious():
    shared.suspicious_reviews()
    df = shared.suspicious_list()
    if not df.empty:
        ui.section("Investigate a seller")
        sid = ui.pick("Choose a seller", df, "seller_id", "business_name", "seller_status")
        if st.button("Record a violation for fake reviews", icon=":material/gavel:"):
            violation_dialog(sid, df[df.seller_id == sid].business_name.iloc[0], kind="FAKE_REVIEWS")


def trust_scores():
    shared.trust_distribution()
    ui.section("Sellers at risk", f"Trust Score below {AT_RISK} and not suspended")
    cols = ["seller_id", "business_name", "district_name", "current_trust_score", "seller_status", "latest_licence_status"]
    ui.table(at_risk()[cols], empty_text="No sellers at risk")
    ui.section("Look up a score")
    s = shared.choose_seller("ts_seller")
    if s is not None:
        with ui.card("ts"):
            shared.trust_panel(s.seller_id)
        shared.trust_history(s.seller_id)


def suspended():
    df = shared.sellers()
    df = df[df.seller_status == "SUSPENDED"]
    over_time = cached("SELECT TRUNC(decided_at, 'MM') month_start, COUNT(*) suspensions FROM v_rica_decisions "
                       "WHERE decision_type IN ('SUSPEND','AUTO_SUSPEND') GROUP BY TRUNC(decided_at, 'MM') ORDER BY 1")
    ui.table(df[["seller_id", "business_name", "district_name", "current_trust_score", "latest_licence_status", "status_reason"]],
             empty_text="No suspended sellers")
    s = shared.choose_seller("sus_seller", df) if not df.empty else None
    if s is not None:
        seller_actions(s)
    charts.monthly_bar(over_time, "month_start", "suspensions", "Suspensions per month")


def reports():
    t1, t2 = st.tabs(["Seller compliance report", "Analysis questions Q1-Q6"])
    with t1:
        shared.compliance_report()
    with t2:
        shared.analysis(can_run_forecast=True)


def notifications():
    a, c = alerts(), shared.complaint_counts()
    active = a[a.alert_status != "RESOLVED"]
    critical = int((active.severity == "CRITICAL").sum())
    warn = len(shared.open_forecast_warnings())
    return [n for n in [critical and (f"{critical} critical alert(s)", "gpp_bad", "Alert Centre"),
                        warn and (f"{warn} complaint forecast warning(s)", "trending_up", "Compliance Reports"),
                        len(active) > critical and (f"{len(active) - critical} other active alert(s)", "notifications_active", "Alert Centre"),
                        int(c.overdue) and (f"{int(c.overdue)} overdue complaint(s)", "alarm", "Complaints")] if n]


PAGES = [
    ("Overview", "dashboard", "Compliance and risk across the platform", overview),
    ("Alert Centre", "notifications_active", "Investigate alerts and record decisions", alert_centre),
    ("Violations", "gavel", "Confirm or dismiss recorded violations", violations_page),
    ("Seller Monitoring", "storefront", "Search sellers, read their file, suspend or reactivate", monitoring),
    ("Complaints", "feedback", "Follow the 72-hour and 15-day deadlines", complaints),
    ("Suspicious Reviews", "reviews", "Unusual numbers of five-star reviews", suspicious),
    ("Trust Scores", "speed", "Score distribution and sellers at risk", trust_scores),
    ("Suspended Sellers", "person_off", "Who is suspended, why, and reactivation", suspended),
    ("Compliance Reports", "summarize", "Reports, analysis and the complaint forecast", reports),
    shared.AI_PAGE,
]

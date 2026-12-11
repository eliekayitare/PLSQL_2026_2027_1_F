"""RICA inspector: read-only monitoring.

No function here calls db.act(). Oracle also refuses: no package procedure that
changes data accepts the RICA_INSPECTOR role.
"""
import streamlit as st

import charts
import ui
from dashboards import shared
from db import cached


def by_region():
    """Sellers, violations and deliveries per district, from the existing views."""
    df = cached("SELECT d.district_name, d.province, NVL(s.sellers, 0) sellers, NVL(v.violations, 0) violations, "
                "NVL(q.delivered_orders, 0) delivered_orders, NVL(q.late_orders, 0) late_orders FROM districts d "
                "LEFT JOIN (SELECT district_name, COUNT(*) sellers FROM v_seller_directory GROUP BY district_name) s "
                "ON s.district_name = d.district_name "
                "LEFT JOIN (SELECT x.district_name, COUNT(*) violations FROM v_violation_list y JOIN v_seller_directory x "
                "ON x.seller_id = y.seller_id WHERE y.violation_status <> 'DISMISSED' GROUP BY x.district_name) v "
                "ON v.district_name = d.district_name "
                "LEFT JOIN v_q4_late_by_district q ON q.district_name = d.district_name ORDER BY d.province, d.district_name")
    return df


def province_totals(df):
    out = df.groupby("province", as_index=False)[["sellers", "violations", "delivered_orders", "late_orders"]].sum()
    out["late_pct"] = (100 * out.late_orders / out.delivered_orders.where(out.delivered_orders > 0)).round(2)
    return out


def overview():
    k, c = shared.kpis(), shared.complaint_counts()
    ui.stats([("Active violations", int(k.active_violations), "gavel"), ("Complaints", int(k.total_complaints), "feedback", f"{int(c.overdue)} overdue"),
              ("Suspicious-review days", int(k.suspicious_review_days), "reviews"), ("Late deliveries", int(k.late_deliveries), "schedule"),
              ("Sellers", int(k.total_sellers), "storefront", f"{int(k.verified_sellers):,} with a valid licence"),
              ("Suspended sellers", int(k.suspended_sellers), "person_off"), ("Average Trust Score", float(k.avg_trust_score or 0), "speed")])
    c1, c2 = st.columns(2)
    prov = province_totals(by_region())
    with c1:
        charts.bar(prov.sort_values("violations", ascending=False), "province", "violations", "Active violations by province")
    with c2:
        charts.bar(prov.dropna(subset="late_pct").sort_values("late_pct", ascending=False), "province", "late_pct", "Late deliveries by province (%)")
    c1, c2 = st.columns(2)
    with c1:
        shared.violations_by_category()
    with c2:
        shared.trust_distribution()


def monitoring():
    df = shared.filter_sellers("rica")
    ui.table(df[["seller_id", "business_name", "district_name", "province", "seller_status", "current_trust_score", "latest_licence_status"]],
             height=320, empty_text="No sellers match these filters")
    s = shared.choose_seller("rica_seller", df)
    if s is not None:
        shared.seller_file(s.seller_id)


def complaints():
    shared.complaint_trend("rica_year")
    ui.section("All complaints")
    shared.complaints_monitor()


def violation_history():
    t1, t2, t3 = st.tabs(["Violations", "Evidence", "Over time"])
    with t1:
        df = cached("SELECT violation_id, business_name, violation_type, severity, violation_date, violation_status, description, seller_status "
                    "FROM v_rica_violations ORDER BY violation_id DESC")
        c1, c2, c3 = st.columns([1.6, 1.2, 1])
        text = c1.text_input("Search seller or description", icon=":material/search:")
        kind = c2.multiselect("Type", sorted(df.violation_type.unique()), format_func=ui.words, placeholder="All")
        status = c3.multiselect("Status", ["OPEN", "CONFIRMED", "DISMISSED"], format_func=ui.words, placeholder="All")
        df = ui.search(df, text, "business_name", "description")
        if kind:
            df = df[df.violation_type.isin(kind)]
        if status:
            df = df[df.violation_status.isin(status)]
        ui.table(df, height=460, empty_text="No violations match these filters")
    with t2:
        st.caption("Evidence shows the seller's status and score at that time, even if they changed later.")
        ui.table(cached("SELECT recorded_at, business_name, evidence_type, summary, seller_status_at_time, trust_score_at_time, "
                        "current_seller_status FROM v_rica_evidence ORDER BY evidence_id DESC FETCH FIRST 1000 ROWS ONLY"), height=460)
    with t3:
        shared.violations_by_month("rica_vyear")


def regions():
    df = by_region()
    prov = st.selectbox("Province", ["All provinces"] + sorted(df.province.unique()))
    if prov != "All provinces":
        df = df[df.province == prov]
        name = "district_name"
        totals = df.assign(late_pct=(100 * df.late_orders / df.delivered_orders.where(df.delivered_orders > 0)).round(2))
    else:
        name, totals = "province", province_totals(df)
    c1, c2 = st.columns(2)
    with c1:
        charts.bar(totals.sort_values("violations", ascending=False), name, "violations", "Active violations (by seller location)", horizontal=True, height=400)
    with c2:
        charts.bar(totals.dropna(subset="late_pct").sort_values("late_pct", ascending=False), name, "late_pct",
                   "Late deliveries % (by customer location)", horizontal=True, height=400)
    ui.table(totals)


def reports():
    t1, t2, t3 = st.tabs(["Seller compliance report", "Analysis questions Q1-Q6", "Audit history"])
    with t1:
        shared.compliance_report()
    with t2:
        shared.analysis()
    with t3:
        shared.audit_log("rica")


def notifications():
    k, c = shared.kpis(), shared.complaint_counts()
    return [n for n in [int(k.open_alerts) and (f"{int(k.open_alerts)} active compliance alerts", "notifications_active", "Violation History"),
                        int(c.overdue) and (f"{int(c.overdue)} overdue complaint(s)", "alarm", "Complaints")] if n]


PAGES = [
    ("Overview", "dashboard", "Consumer protection across Rwanda. Read-only", overview),
    ("Seller Monitoring", "storefront", "Search sellers and read their complete file. Read-only", monitoring),
    ("Complaints", "feedback", "Complaint trends and details. Read-only", complaints),
    ("Suspicious Reviews", "reviews", "Unusual numbers of five-star reviews. Read-only", shared.suspicious_reviews),
    ("Violation History", "gavel", "Violations and the evidence behind them. Read-only", violation_history),
    ("Delivery Analytics", "local_shipping", "Late deliveries by district. Read-only", lambda: shared.late_deliveries("rica_min")),
    ("Regional Analytics", "map", "Compare provinces and districts. Read-only", regions),
    ("Reports", "summarize", "Reports, analysis and audit history. Read-only", reports),
    shared.AI_PAGE,
]

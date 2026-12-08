"""
SokoTrust - E-Commerce Consumer Protection & Compliance Monitoring System
Streamlit web application.   Run:  streamlit run app/app.py

The app is a thin client: it reads Oracle views and calls PL/SQL packages.
All business rules, role checks and account-status checks run in Oracle,
so a page shown here can never do more than the database allows.
"""
import datetime as dt
import os

import oracledb
import pandas as pd
import streamlit as st

import ai_assistant as ai
import charts
from db import act, ai_conn, call, conn, query, scalar

st.set_page_config(page_title="SokoTrust", page_icon="🛡️", layout="wide")

ROLE_LABEL = {"CONSUMER": "Consumer", "SELLER": "Seller", "RDB_OFFICER": "RDB Officer",
              "COMPLIANCE_OFFICER": "Compliance Officer", "RICA_INSPECTOR": "RICA Inspector", "ADMIN": "Administrator"}


def me():
    return st.session_state.get("user_id")


def table(df, height=None, **kw):
    if df is None or df.empty:
        st.caption("No records.")
    else:
         st.dataframe(df, width="stretch", hide_index=True, height=height or "auto", **kw)


def districts():
    return query("SELECT district_id, district_name FROM districts ORDER BY district_name")


def rwf(v):
    return f"{int(v):,} RWF" if v is not None and not pd.isna(v) else "-"


# =================================================================== LOGIN
def login_page():
    st.title("🛡️ SokoTrust")
    st.caption("E-Commerce Consumer Protection & Compliance Monitoring System - Rwanda")
    tab_login, tab_reg = st.tabs(["Log in", "Register (consumer / seller)"])
    with tab_login:
        with st.form("login"):
            u = st.text_input("Username")
            p = st.text_input("Password", type="password")
            if st.form_submit_button("Log in", type="primary"):
                ok, value = call("func", "SECURITY_PKG.LOGIN", u, p)
                if ok:
                    info = query("SELECT user_id, full_name, roles FROM v_user_accounts WHERE user_id = :1", [value])
                    st.session_state.update(user_id=int(value), full_name=info.full_name[0],
                                            roles=(info.roles[0] or "").split(","))
                    st.rerun()
                else:
                    st.error(value)
        st.caption("Demo accounts (password Demo#2026): admin, rdb_officer, compliance, rica_inspector, "
                   "consumer1, consumer2, kigali_crafts, nyamirambo_mart")
    with tab_reg:
        with st.form("register"):
            role = st.radio("I am a", ["CONSUMER", "SELLER"], horizontal=True, format_func=ROLE_LABEL.get)
            c1, c2 = st.columns(2)
            username = c1.text_input("Username")
            full_name = c2.text_input("Full name / business contact")
            email = c1.text_input("E-mail")
            phone = c2.text_input("Phone (e.g. +250788123456)")
            pwd = c1.text_input("Password (8+ chars, letters and digits)", type="password")
            d = districts()
            dist = c2.selectbox("District", d.district_id, format_func=lambda i: d.set_index("district_id").district_name[i])
            if st.form_submit_button("Create account"):
                act("func", "SECURITY_PKG.REGISTER_USER", username, pwd, full_name, email, phone or None, role, int(dist),
                    success="Account {value} created - you can log in now.")


# =============================================================== CONSUMER
def consumer_shop():
    st.header("Browse sellers and products")
    st.caption("Only products of sellers with a verified, valid RDB licence are shown (Rule 1).")
    prods = query("SELECT * FROM v_public_products ORDER BY product_id DESC FETCH FIRST 2000 ROWS ONLY")
    c1, c2 = st.columns([2, 1])
    search = c1.text_input("Search products")
    cats = ["(all)"] + sorted(prods.category_name.dropna().unique().tolist()) if not prods.empty else ["(all)"]
    cat = c2.selectbox("Category", cats)
    if search:
        prods = prods[prods.product_name.str.contains(search, case=False, na=False)]
    if cat != "(all)":
        prods = prods[prods.category_name == cat]
    table(prods.head(300), height=320)
    with st.form("order"):
        st.subheader("Place an order")
        c1, c2 = st.columns(2)
        pid = c1.number_input("Product ID", min_value=1, step=1)
        qty = c2.number_input("Quantity", min_value=1, value=1, step=1)
        if st.form_submit_button("Place order", type="primary"):
            act("func", "ORDER_PKG.PLACE_ORDER", me(), int(pid), int(qty),
                success="Order {value} created. Pay it from 'My orders'.")
    with st.expander("Seller directory (licence status and Trust Score)"):
        table(query("SELECT seller_id, business_name, district_name, seller_status, current_trust_score, "
                    "latest_licence_status, can_sell FROM v_seller_directory ORDER BY current_trust_score DESC "
                    "FETCH FIRST 500 ROWS ONLY"))


def consumer_orders():
    st.header("My orders")
    orders = query("SELECT order_id, order_status, purchase_ts, estimated_delivery_date, delivered_ts, order_total_rwf, "
                   "paid_rwf, is_late, late_days, refund_status, review_count, main_seller_id "
                   "FROM v_order_details WHERE customer_user_id = :1 ORDER BY order_id DESC", [me()])
    table(orders)
    if orders.empty:
        return
    oid = st.selectbox("Select an order", orders.order_id)
    o = orders.set_index("order_id").loc[oid]
    st.write(f"**Status:** {o.order_status} · **Total:** {rwf(o.order_total_rwf)} · **Paid:** {rwf(o.paid_rwf)}"
             f" · **Late:** {o.is_late}")
    t_pay, t_track, t_review, t_compl, t_ref = st.tabs(["Pay", "Delivery", "Review", "Complaint", "Refund"])
    with t_pay:
        with st.form("pay"):
            method = st.radio("Method", ["MTN_MOMO", "AIRTEL_MONEY"], horizontal=True)
            amount = st.number_input("Amount (RWF) - must equal the order total (Rule 6)", min_value=0,
                                     value=int(o.order_total_rwf - o.paid_rwf), step=100)
            ref = st.text_input("Mobile-money reference")
            if st.form_submit_button("Pay"):
                act("func", "PAYMENT_PKG.MAKE_PAYMENT", me(), int(oid), method, int(amount), ref or None,
                    success="Payment {value} recorded.")
    with t_track:
        st.write("Status sequence: CREATED → APPROVED → SHIPPED → DELIVERED")
        c1, c2 = st.columns(2)
        if c1.button("I received this order"):
            act("proc", "ORDER_PKG.DELIVER_ORDER", me(), int(oid), success="Delivery confirmed.")
        if c2.button("Cancel order"):
            act("proc", "ORDER_PKG.CANCEL_ORDER", me(), int(oid), success="Order cancelled.")
    with t_review:
        with st.form("review"):
            score = st.slider("Score", 1, 5, 5)
            title = st.text_input("Title")
            text = st.text_area("Comment")
            if st.form_submit_button("Submit review"):
                act("func", "REVIEW_PKG.SUBMIT_REVIEW", me(), int(oid), int(score), title or None, text or None,
                    success="Review {value} saved.")
    with t_compl:
        with st.form("complaint"):
            text = st.text_area("Describe the problem")
            if st.form_submit_button("File complaint"):
                act("func", "COMPLAINT_PKG.FILE_COMPLAINT", me(), int(oid), None, text,
                    success="Complaint {value} filed. The seller must acknowledge within 72 hours.")
    with t_ref:
        st.caption("Refunds are available when an order was delivered late (Rule 7).")
        st.write("Eligibility check: **" + str(scalar("SELECT payment_pkg.refund_eligibility(:1) FROM dual", [int(oid)])) + "**")
        if st.button("Request refund"):
            act("func", "PAYMENT_PKG.REQUEST_REFUND", me(), int(oid), success="Refund {value} requested.")


def consumer_complaints():
    st.header("My complaints")
    df = query("SELECT complaint_id, order_id, business_name, complaint_status, filed_at, ack_deadline, acknowledged_at, "
               "response_deadline, responded_at, response_text FROM v_complaint_status WHERE customer_user_id = :1 "
               "ORDER BY complaint_id DESC", [me()])
    table(df)
    if not df.empty:
        cid = st.selectbox("Complaint", df.complaint_id)
        if st.button("Close complaint (I am satisfied with the response)"):
            act("proc", "COMPLAINT_PKG.CLOSE_COMPLAINT", me(), int(cid), success="Complaint closed.")


# ================================================================= SELLER
def seller_id_of_me():
    v = scalar("SELECT seller_id FROM v_seller_directory WHERE user_id = :1", [me()])
    return None if v is None else int(v)


def seller_profile():
    st.header("Seller profile and licence")
    sid = seller_id_of_me()
    if sid is None:
        st.info("No seller profile yet. Register your business with its RDB registration number.")
        with st.form("seller_reg"):
            name = st.text_input("Business name")
            rdb = st.text_input("RDB registration number (9 digits)")
            d = districts()
            dist = st.selectbox("District", d.district_id, format_func=lambda i: d.set_index("district_id").district_name[i])
            if st.form_submit_button("Register business"):
                act("func", "SELLER_PKG.REGISTER_SELLER", me(), name, rdb, int(dist), success="Seller profile {value} created.")
        return
    prof = query("SELECT * FROM v_seller_directory WHERE seller_id = :1", [sid]).iloc[0]
    c = st.columns(4)
    c[0].metric("Status", prof.seller_status)
    c[1].metric("Trust Score", f"{prof.current_trust_score:.1f}")
    c[2].metric("Licence", prof.latest_licence_status or "none")
    c[3].metric("Can sell", "Yes" if prof.can_sell == "Y" else "No")
    st.caption(prof.status_reason or "")
    st.subheader("Licence applications")
    table(query("SELECT licence_id, licence_number, issue_date, expiry_date, licence_status, decision_at, decision_note, "
                "is_simulated FROM v_licence_applications WHERE seller_id = :1 ORDER BY licence_id DESC", [sid]))
    with st.form("licence"):
        st.write("Submit licence information for RDB verification")
        c1, c2, c3 = st.columns(3)
        num = c1.text_input("Licence number")
        issue = c2.date_input("Issue date", dt.date.today() - dt.timedelta(days=30))
        exp = c3.date_input("Expiry date", dt.date.today() + dt.timedelta(days=365))
        if st.form_submit_button("Submit"):
            act("func", "SELLER_PKG.SUBMIT_LICENCE", me(), num, dt.datetime.combine(issue, dt.time()),
                dt.datetime.combine(exp, dt.time()), success="Licence application {value} submitted.")


def seller_trust():
    st.header("My Trust Score")
    sid = seller_id_of_me()
    if sid is None:
        st.info("Register a seller profile first.")
        return
    ok, text = call("func", "OFFICER_PKG.EXPLAIN_SCORE", me(), sid, returns=str)
    st.info(text)
    hist = query("SELECT calculated_at, score_value, trigger_event FROM v_trust_score_history WHERE seller_id = :1 "
                 "ORDER BY score_id", [sid])
    charts.line(hist, "calculated_at", "score_value", "Trust Score history")
    st.subheader("Violations")
    table(query("SELECT violation_id, violation_type, severity, violation_date, violation_status, description "
                "FROM v_violation_list WHERE seller_id = :1 ORDER BY violation_id DESC", [sid]))
    st.subheader("Compliance alerts")
    table(query("SELECT alert_id, alert_type, severity, alert_status, raised_at, message FROM v_alert_queue "
                "WHERE seller_id = :1 ORDER BY alert_id DESC", [sid]))


def seller_products():
    st.header("Products")
    sid = seller_id_of_me()
    if sid is None:
        st.info("Register a seller profile first.")
        return
    table(query("SELECT product_id, product_name, category_name, unit_price_rwf, stock_qty, is_visible, hidden_reason "
                "FROM v_seller_products WHERE seller_id = :1 ORDER BY product_id DESC FETCH FIRST 500 ROWS ONLY", [sid]))
    c1, c2 = st.columns(2)
    with c1.form("add_prod"):
        st.write("Add product (requires a verified licence)")
        name = st.text_input("Name")
        cat = st.text_input("Category")
        price = st.number_input("Price (RWF)", min_value=1, value=10000, step=500)
        stock = st.number_input("Stock", min_value=0, value=10)
        if st.form_submit_button("Add"):
            act("func", "ORDER_PKG.ADD_PRODUCT", me(), name, cat, int(price), int(stock), success="Product {value} added.")
    with c2.form("upd_prod"):
        st.write("Update product")
        pid = st.number_input("Product ID", min_value=1, step=1)
        price = st.number_input("New price (0 = keep)", min_value=0, step=500)
        stock = st.number_input("New stock (-1 = keep)", min_value=-1, value=-1)
        vis = st.selectbox("Visible", ["(keep)", "Y", "N"])
        if st.form_submit_button("Update"):
            act("proc", "ORDER_PKG.UPDATE_PRODUCT", me(), int(pid), int(price) or None,
                None if stock < 0 else int(stock), None if vis == "(keep)" else vis, success="Product updated.")


def seller_orders():
    st.header("Orders")
    sid = seller_id_of_me()
    if sid is None:
        st.info("Register a seller profile first.")
        return
    live_only = st.toggle("Only orders placed in SokoTrust (hide imported history)", value=True)
    df = query("SELECT order_id, order_status, customer_name, purchase_ts, estimated_delivery_date, order_total_rwf, paid_rwf, "
               "is_late, refund_status FROM v_order_details WHERE order_id IN (SELECT order_id FROM v_order_items_detail "
               "WHERE seller_id = :1)" + (" AND is_imported = 'N'" if live_only else "") +
               " ORDER BY order_id DESC FETCH FIRST 500 ROWS ONLY", [sid])
    table(df)
    if not df.empty:
        oid = st.selectbox("Order", df.order_id)
        c1, c2, c3 = st.columns(3)
        if c1.button("Approve (requires full payment)"):
            act("proc", "ORDER_PKG.APPROVE_ORDER", me(), int(oid), success="Order approved.")
        if c2.button("Mark shipped"):
            act("proc", "ORDER_PKG.SHIP_ORDER", me(), int(oid), success="Order shipped.")
        if c3.button("Mark delivered"):
            act("proc", "ORDER_PKG.DELIVER_ORDER", me(), int(oid), success="Order delivered.")
    st.subheader("Refund requests")
    rf = query("SELECT refund_id, order_id, amount_rwf, refund_status, requested_at, late_days FROM v_refunds "
               "WHERE seller_id = :1 ORDER BY refund_id DESC", [sid])
    table(rf)
    if not rf.empty:
        rid = st.selectbox("Refund", rf.refund_id)
        c1, c2, c3 = st.columns(3)
        if c1.button("Approve refund"):
            act("proc", "PAYMENT_PKG.DECIDE_REFUND", me(), int(rid), "APPROVED", success="Refund approved.")
        if c2.button("Reject refund"):
            act("proc", "PAYMENT_PKG.DECIDE_REFUND", me(), int(rid), "REJECTED",
                success="Refund rejected - note: rejecting an eligible refund is recorded as a violation.")
        if c3.button("Pay refund"):
            act("proc", "PAYMENT_PKG.PAY_REFUND", me(), int(rid), success="Refund paid.")


def seller_complaints():
    st.header("Complaints")
    sid = seller_id_of_me()
    if sid is None:
        st.info("Register a seller profile first.")
        return
    status = st.multiselect("Status", ["OPEN", "ACKNOWLEDGED", "RESPONDED", "CLOSED"], default=["OPEN", "ACKNOWLEDGED"])
    df = query("SELECT complaint_id, order_id, complaint_status, filed_at, hours_left_to_ack, days_left_to_respond, "
               "ack_missed, response_missed, complaint_text FROM v_complaint_status WHERE seller_id = :1 "
               "ORDER BY complaint_id DESC FETCH FIRST 500 ROWS ONLY", [sid])
    if status:
        df = df[df.complaint_status.isin(status)]
    table(df)
    if not df.empty:
        cid = st.selectbox("Complaint", df.complaint_id)
        if st.button("Acknowledge (within 72 hours)"):
            act("proc", "COMPLAINT_PKG.ACKNOWLEDGE", me(), int(cid), success="Acknowledged.")
        with st.form("respond"):
            txt = st.text_area("Formal response (within 15 days)")
            if st.form_submit_button("Send formal response"):
                act("proc", "COMPLAINT_PKG.RESPOND", me(), int(cid), txt, success="Response recorded.")


# ============================================================ RDB OFFICER
def rdb_applications():
    st.header("Licence applications")
    df = query("SELECT licence_id, seller_id, business_name, seller_rdb_number, licence_number, licence_rdb_number, "
               "issue_date, expiry_date, submitted_at, district_name, is_simulated FROM v_licence_applications "
               "WHERE licence_status = 'SUBMITTED' ORDER BY submitted_at")
    table(df)
    if not df.empty:
        lid = st.selectbox("Application", df.licence_id)
        note = st.text_input("Decision note")
        c1, c2 = st.columns(2)
        if c1.button("Verify licence", type="primary"):
            act("proc", "SELLER_PKG.VERIFY_LICENCE", me(), int(lid), note or None, success="Licence verified.")
        if c2.button("Reject licence"):
            act("proc", "SELLER_PKG.REJECT_LICENCE", me(), int(lid), note or None, success="Licence rejected.")


def rdb_licences():
    st.header("Seller verification and licence suspension")
    status = st.selectbox("Licence status", ["VERIFIED", "SUSPENDED", "EXPIRED", "REJECTED", "SUBMITTED"])
    search = st.text_input("Seller name contains")
    df = query("SELECT licence_id, seller_id, business_name, licence_number, expiry_date, licence_status, seller_status, "
               "officer_name, decision_at, is_simulated FROM v_licence_applications WHERE licence_status = :1 "
               "AND UPPER(business_name) LIKE '%' || UPPER(:2) || '%' ORDER BY licence_id FETCH FIRST 500 ROWS ONLY",
               [status, search or ""])
    table(df)
    if not df.empty:
        lid = st.selectbox("Licence", df.licence_id)
        note = st.text_input("Reason")
        c1, c2 = st.columns(2)
        if c1.button("Suspend licence"):
            act("proc", "SELLER_PKG.SUSPEND_LICENCE", me(), int(lid), note or None, success="Licence suspended - products hidden.")
        if c2.button("Reinstate licence"):
            act("proc", "SELLER_PKG.REINSTATE_LICENCE", me(), int(lid), note or None, success="Licence reinstated.")
    st.subheader("Verification history")
    table(query("SELECT decided_at, business_name, decision_type, decided_by_name, reason FROM v_rica_decisions "
                "WHERE decision_type LIKE 'LICENCE%' ORDER BY decision_id DESC FETCH FIRST 200 ROWS ONLY"))


# ===================================================== COMPLIANCE OFFICER
def co_alerts():
    st.header("Compliance alerts")
    c1, c2 = st.columns(2)
    status = c1.multiselect("Status", ["OPEN", "INVESTIGATING", "RESOLVED"], default=["OPEN", "INVESTIGATING"])
    types = c2.multiselect("Type", ["ACK_DEADLINE_MISSED", "RESPONSE_DEADLINE_MISSED", "SUSPICIOUS_REVIEWS", "LATE_DELIVERY",
                                    "LICENCE_EXPIRED", "LICENCE_EXPIRING", "LOW_TRUST_SCORE", "AUTO_SUSPENSION"])
    df = query("SELECT alert_id, seller_id, business_name, alert_type, severity, alert_status, raised_at, message, "
               "current_trust_score FROM v_alert_queue WHERE alert_status IN (SELECT column_value FROM "
               "TABLE(sys.odcivarchar2list(:1, :2, :3))) ORDER BY alert_id DESC FETCH FIRST 1000 ROWS ONLY",
               (status + ["-", "-", "-"])[:3])
    if types:
        df = df[df.alert_type.isin(types)]
    table(df)
    if not df.empty:
        aid = st.selectbox("Alert", df.alert_id)
        note = st.text_input("Note")
        c1, c2, c3 = st.columns(3)
        if c1.button("Investigate"):
            act("proc", "OFFICER_PKG.UPDATE_ALERT", me(), int(aid), "INVESTIGATING", note or None, success="Alert under investigation.")
        if c2.button("Resolve"):
            act("proc", "OFFICER_PKG.UPDATE_ALERT", me(), int(aid), "RESOLVED", note or "Resolved", success="Alert resolved.")
        vt = c3.selectbox("Record violation of type", ["FAKE_REVIEWS", "REPEATED_ACK_FAILURE", "UNLICENSED_SELLING",
                                                        "MISLEADING_INFORMATION", "OTHER"])
        if c3.button("Record violation from this alert"):
            sid = int(df.set_index("alert_id").seller_id[aid])
            act("func", "OFFICER_PKG.RECORD_VIOLATION", me(), sid, vt, note or f"From alert {aid}", int(aid),
                success="Violation {value} recorded (Trust Score and Rule 8 re-evaluated).")


def co_violations():
    st.header("Violations")
    df = query("SELECT violation_id, seller_id, business_name, violation_type, severity, violation_date, violation_status, "
               "description, seller_status FROM v_violation_list ORDER BY violation_id DESC FETCH FIRST 1000 ROWS ONLY")
    table(df)
    if not df.empty:
        vid = st.selectbox("Violation", df.violation_id)
        reason = st.text_input("Decision reason")
        c1, c2 = st.columns(2)
        if c1.button("Confirm violation"):
            act("proc", "OFFICER_PKG.CONFIRM_VIOLATION", me(), int(vid), reason or None, success="Violation confirmed.")
        if c2.button("Dismiss violation"):
            act("proc", "OFFICER_PKG.DISMISS_VIOLATION", me(), int(vid), reason or None,
                success="Violation dismissed - Trust Score recalculated.")


def co_deadlines():
    st.header("Complaint deadlines")
    df = query("SELECT complaint_id, business_name, complaint_status, filed_at, ack_deadline, hours_left_to_ack, "
               "response_deadline, days_left_to_respond, ack_missed, response_missed FROM v_complaint_status "
               "WHERE complaint_status IN ('OPEN','ACKNOWLEDGED') ORDER BY response_deadline")
    table(df)
    c1, c2 = st.columns(2)
    if c1.button("Run 72-hour acknowledgement check now"):
        act("proc", "COMPLAINT_PKG.CHECK_ACK_DEADLINES", success="Acknowledgement check completed.")
    if c2.button("Run 15-day response check now"):
        act("proc", "COMPLAINT_PKG.CHECK_RESPONSE_DEADLINES", success="Response check completed.")


def co_sellers():
    st.header("Sellers - suspension, reactivation and Trust Scores")
    st.caption(scalar("SELECT officer_pkg.suspension_rule FROM dual"))
    dist = query("SELECT band, sellers FROM v_trust_score_distribution ORDER BY band_order")
    charts.bar(dist, "band", "sellers", "Trust Score distribution")
    df = query("SELECT seller_id, business_name, district_name, seller_status, current_trust_score, latest_licence_status, "
               "status_reason FROM v_seller_directory ORDER BY current_trust_score FETCH FIRST 300 ROWS ONLY")
    table(df, height=300)
    sid = st.number_input("Seller ID", min_value=1, step=1)
    reason = st.text_input("Reason")
    c1, c2, c3 = st.columns(3)
    if c1.button("Suspend seller"):
        act("proc", "OFFICER_PKG.SUSPEND_SELLER", me(), int(sid), reason or None, success="Seller suspended.")
    if c2.button("Reactivate seller"):
        act("proc", "OFFICER_PKG.REACTIVATE_SELLER", me(), int(sid), reason or None, success="Seller reactivated.")
    if c3.button("Explain Trust Score"):
        ok, txt = call("func", "OFFICER_PKG.EXPLAIN_SCORE", me(), int(sid), returns=str)
        (st.info if ok else st.error)(txt)


def evidence_history(read_only_label=""):
    st.header("Seller history and evidence" + read_only_label)
    sid = st.number_input("Seller ID", min_value=1, step=1, key="ev_sid")
    info = query("SELECT business_name, seller_status, current_trust_score FROM v_seller_directory WHERE seller_id = :1", [int(sid)])
    if info.empty:
        st.caption("Unknown seller.")
        return
    st.write(f"**{info.business_name[0]}** - current status {info.seller_status[0]}, score {info.current_trust_score[0]}")
    st.caption("Evidence is append-only: it stays available after any later status change.")
    table(query("SELECT recorded_at, evidence_type, summary, seller_status_at_time, trust_score_at_time, recorded_by_name "
                "FROM v_rica_evidence WHERE seller_id = :1 ORDER BY evidence_id DESC", [int(sid)]))
    st.subheader("Compliance decisions")
    table(query("SELECT decided_at, decision_type, decided_by_name, reason FROM v_rica_decisions WHERE seller_id = :1 "
                "ORDER BY decision_id DESC", [int(sid)]))
    st.subheader("Violations")
    table(query("SELECT violation_id, violation_type, severity, violation_date, violation_status, description "
                "FROM v_rica_violations WHERE seller_id = :1 ORDER BY violation_id DESC", [int(sid)]))


def predictions_page(can_run):
    st.header("Complaint forecast (moving average vs linear regression)")
    if can_run and st.button("Recalculate forecast now"):
        act("func", "OFFICER_PKG.RUN_FORECAST", me(), success="Forecast run {value} stored.")
    fc = query("SELECT * FROM v_q6_latest_forecast ORDER BY method")
    if fc.empty:
        st.info("No forecast stored yet. Run the forecast (Compliance Officer) or prediction_pkg.run_forecast.")
        return
    cols = st.columns(len(fc))
    for c, (_, r) in zip(cols, fc.iterrows()):
        c.metric(f"{r.method.replace('_', ' ').title()} - {pd.to_datetime(r.target_month):%b %Y}",
                 f"{r.predicted_value:,.0f} complaints", f"MAE {r.mae:,.1f}" + ("  ✓ best" if r.is_best == "Y" else ""),
                 delta_color="off")
    run = int(fc.run_id[0])
    series = query("SELECT month_start, complaints FROM v_q6_monthly_complaints WHERE complete_month = 'Y' ORDER BY month_start")
    bt = query("SELECT target_month month_start, method, predicted_value FROM v_q6_predictions WHERE run_id = :1 "
               "AND prediction_kind = 'BACKTEST'", [run])
    actual = series.rename(columns={"complaints": "value"}).assign(series="Actual complaints")
    preds = bt.rename(columns={"predicted_value": "value"}).assign(series=lambda d: d.method.str.replace("_", " ").str.title() + " (back-test)")
    charts.line(pd.concat([actual, preds[["month_start", "value", "series"]]]), "month_start", "value",
                "Monthly complaints and walk-forward back-test", color="series")
    st.subheader("Back-test detail")
    table(query("SELECT method, target_month, actual_value, predicted_value, abs_error, model_params FROM v_q6_predictions "
                "WHERE run_id = :1 AND prediction_kind = 'BACKTEST' ORDER BY target_month, method", [run]))
    st.caption(f"Run {run}: months {pd.to_datetime(fc.first_month[0]):%b %Y}-{pd.to_datetime(fc.last_month[0]):%b %Y} "
               f"({int(fc.months_used[0])} complete months), last {int(fc.test_months[0])} months held out; "
               f"moving-average window {int(fc.ma_window[0])}.")


# ====================================================== ANALYTICS (shared)
def analytics_page():
    st.header("Compliance analytics")
    k = query("SELECT * FROM v_dashboard_kpis").iloc[0]
    charts.kpi_row([("Registered sellers", int(k.total_sellers)), ("Verified", int(k.verified_sellers)),
                    ("Unverified", int(k.unverified_sellers)), ("Suspended", int(k.suspended_sellers))])
    charts.kpi_row([("Orders", int(k.total_orders)), ("Late deliveries", int(k.late_deliveries)),
                    ("Complaints", int(k.total_complaints)), ("Unanswered complaints", int(k.unanswered_complaints))])
    charts.kpi_row([("Open alerts", int(k.open_alerts)), ("Active violations", int(k.active_violations)),
                    ("Suspicious-review days", int(k.suspicious_review_days)), ("Avg Trust Score", float(k.avg_trust_score or 0))])
    q1, q2, q3, q4, q5, q6 = st.tabs(["Q1 Violations", "Q2 Complaint speed", "Q3 Suspicious reviews",
                                      "Q4 Late deliveries", "Q5 Late vs complaints", "Q6 Forecast"])
    with q1:
        c1, c2 = st.columns(2)
        with c1:
            charts.bar(query("SELECT violation_type, violations FROM v_violations_by_category ORDER BY violations DESC"),
                       "violation_type", "violations", "Violations by category", horizontal=True)
        with c2:
            top = query("SELECT business_name, total_violations FROM v_q1_seller_violations ORDER BY total_violations DESC "
                        "FETCH FIRST 10 ROWS ONLY")
            charts.bar(top, "business_name", "total_violations", "Sellers with most active violations", horizontal=True)
        table(query("SELECT * FROM v_q1_seller_violations ORDER BY total_violations DESC FETCH FIRST 50 ROWS ONLY"))
    with q2:
        table(query("SELECT * FROM v_q2_complaint_timeliness"))
        m = query("SELECT month_start, missed_ack, missed_response FROM v_q2_timeliness_by_month ORDER BY month_start")
        if not m.empty:
            charts.line(m.melt("month_start", var_name="deadline", value_name="complaints"), "month_start", "complaints",
                        "Missed legal deadlines per month", color="deadline")
        st.caption("Imported complaints have SIMULATED handling times (Olist has no seller-response data).")
    with q3:
        s = query("SELECT business_name, flagged_days, max_five_star_in_one_day FROM v_q3_suspicious_reviews "
                  "ORDER BY flagged_days DESC, max_five_star_in_one_day DESC FETCH FIRST 15 ROWS ONLY")
        charts.bar(s, "business_name", "flagged_days", "Days with more than the allowed 5-star reviews", horizontal=True)
        table(query("SELECT * FROM v_q3_suspicious_reviews ORDER BY flagged_days DESC"))
    with q4:
        o = query("SELECT * FROM v_q4_late_overall").iloc[0]
        st.metric("Delivered late", f"{o.late_pct}%", f"{int(o.late_orders):,} of {int(o.delivered_orders):,} delivered orders",
                  delta_color="off")
        d = query("SELECT district_name, late_pct, delivered_orders FROM v_q4_late_by_district WHERE delivered_orders >= 50 "
                  "ORDER BY late_pct DESC")
        charts.sequential_bar(d, "district_name", "late_pct", "Late deliveries (%) by district (districts with 50+ orders)", height=600)
        table(query("SELECT * FROM v_q4_late_by_district ORDER BY late_pct DESC"))
    with q5:
        lv = query("SELECT * FROM v_q5_late_vs_complaints")
        c1, c2 = st.columns(2)
        with c1:
            charts.bar(lv, "delivery_group", "complaint_rate_pct", "Orders with a complaint (%)")
        with c2:
            charts.bar(lv, "delivery_group", "avg_review_score", "Average review score")
        b = query("SELECT bucket, complaint_rate_pct, avg_review_score FROM v_q5_by_days_late ORDER BY bucket_order")
        charts.bar(b, "bucket", "complaint_rate_pct", "Complaint rate (%) by days late")
        table(query("SELECT * FROM v_q5_correlation"))
    with q6:
        predictions_page(can_run=False)


# ================================================================== RICA
def rica_report():
    st.header("Compliance report (read-only)")
    st.caption("RICA inspectors have read-only access: this dashboard offers no actions.")
    df = query("SELECT * FROM v_rica_compliance_report ORDER BY active_violations DESC, current_trust_score "
               "FETCH FIRST 500 ROWS ONLY")
    table(df)
    st.download_button("Download report (CSV)", df.to_csv(index=False), "sokotrust_compliance_report.csv")


def rica_audit():
    st.header("Audit history (read-only)")
    c1, c2, c3 = st.columns(3)
    tbl = c1.text_input("Table (e.g. SELLERS)")
    outcome = c2.selectbox("Outcome", ["(all)", "SUCCESS", "DENIED"])
    rec = c3.text_input("Record id")
    sql = "SELECT * FROM v_rica_audit WHERE 1 = 1"
    params = {}
    if tbl:
        sql += " AND table_name = UPPER(:t)"; params["t"] = tbl
    if outcome != "(all)":
        sql += " AND outcome = :o"; params["o"] = outcome
    if rec:
        sql += " AND record_id = :r"; params["r"] = rec
    table(query(sql + " ORDER BY audit_id DESC FETCH FIRST 500 ROWS ONLY", params))


def rica_violations():
    st.header("Violation evidence (read-only)")
    table(query("SELECT e.recorded_at, e.business_name, e.evidence_type, e.summary, e.seller_status_at_time, "
                "e.trust_score_at_time, e.current_seller_status FROM v_rica_evidence e "
                "WHERE e.evidence_type IN ('VIOLATION','SUSPENSION','SUSPICIOUS_REVIEWS','COMPLIANCE_DECISION') "
                "ORDER BY e.evidence_id DESC FETCH FIRST 500 ROWS ONLY"))


# ================================================================= ADMIN
def admin_users():
    st.header("User management")
    users = query("SELECT * FROM v_user_accounts ORDER BY user_id")
    table(users)
    roles = list(ROLE_LABEL)
    c1, c2 = st.columns(2)
    with c1.form("create_user"):
        st.write("Create user account")
        u = st.text_input("Username"); n = st.text_input("Full name"); e = st.text_input("E-mail")
        p = st.text_input("Temporary password", type="password")
        r = st.selectbox("Role", roles, format_func=ROLE_LABEL.get)
        if st.form_submit_button("Create"):
            act("func", "SECURITY_PKG.ADMIN_CREATE_USER", me(), u, p, n, e, None, r, 1, success="User {value} created.")
    with c2:
        uid = st.number_input("User ID", min_value=1, step=1)
        r = st.selectbox("Role to assign / revoke", roles, format_func=ROLE_LABEL.get, key="r2")
        a, b = st.columns(2)
        if a.button("Assign role"):
            act("proc", "SECURITY_PKG.ASSIGN_ROLE", me(), int(uid), r, success="Role assigned.")
        if b.button("Revoke role"):
            act("proc", "SECURITY_PKG.REVOKE_ROLE", me(), int(uid), r, success="Role revoked.")
        a, b = st.columns(2)
        if a.button("Activate account"):
            act("proc", "SECURITY_PKG.SET_ACCOUNT_STATUS", me(), int(uid), "ACTIVE", success="Account activated.")
        if b.button("Deactivate account"):
            act("proc", "SECURITY_PKG.SET_ACCOUNT_STATUS", me(), int(uid), "INACTIVE", success="Account deactivated.")


def admin_config():
    st.header("System configuration (business-rule parameters)")
    cfg = query("SELECT config_key, config_value, min_value, max_value, description, updated_at FROM system_config ORDER BY config_key")
    table(cfg)
    with st.form("cfg"):
        key = st.selectbox("Parameter", cfg.config_key)
        val = st.number_input("New value", value=float(cfg.set_index("config_key").config_value[key]) if key else 0.0)
        if st.form_submit_button("Save (validated and audited in Oracle)"):
            act("proc", "SECURITY_PKG.SET_CONFIG", me(), key, val, success="Saved.")
    st.subheader("Data import report")
    table(query("SELECT * FROM v_import_report ORDER BY import_id"))
    table(query("SELECT * FROM v_import_reject_reasons ORDER BY entity_name, rejected_rows DESC"))


# ==================================================================== AI
def ai_page():
    st.header("🤖 SokoTrust AI assistant")
    st.caption("Answers come only from approved read-only views (account SOKO_AI). The assistant cannot change data.")
    mode = "Claude (natural language)" if os.getenv("ANTHROPIC_API_KEY") else "Offline keyword mode (set ANTHROPIC_API_KEY for full NL)"
    st.caption(f"Mode: {mode}")
    examples = ["How many sellers are suspended and how many complaints are unanswered?",
                "Which sellers break the rules most often, and which rules?",
                "How many complaints are expected next month?",
                "Why does seller 12 have its current Trust Score?",
                "What is the weather in Kigali tomorrow?"]
    pick = st.selectbox("Example questions", [""] + examples)
    q = st.text_input("Your question", value=pick)

    def run_query(sql):
        return query(sql, connection=ai_conn())

    if st.button("Ask", type="primary") and q:
        with st.spinner("Querying approved views..."):
            try:
                if os.getenv("ANTHROPIC_API_KEY"):
                    cols = query("SELECT table_name, LISTAGG(LOWER(column_name), ',') WITHIN GROUP (ORDER BY column_id) cols "
                                 "FROM all_tab_columns WHERE owner = 'SOKOTRUST' AND table_name LIKE 'AI\\_%' ESCAPE '\\' "
                                 "GROUP BY table_name", connection=ai_conn())
                    res = ai.answer_with_llm(q, run_query, dict(zip(cols.table_name, cols.cols)))
                else:
                    res = ai.answer_offline(q, run_query)
            except ai.UnsafeQuery as e:
                res = {"answer": f"Refused: {e}", "sources": [], "tables": []}
            except oracledb.DatabaseError as e:
                res = {"answer": f"Database refused the query: {str(e).splitlines()[0]}", "sources": [], "tables": []}
        st.markdown(res["answer"])
        for title, df in res["tables"]:
            st.write(f"**{title}**")
            table(df)
        if res["sources"]:
            with st.expander("Sources (SQL executed as SOKO_AI)"):
                for s in res["sources"]:
                    st.code(s, language="sql")
    with st.expander("Prove the assistant is read-only"):
        if st.button("Try: DELETE FROM sokotrust.ai_violations"):
            try:
                with ai_conn().cursor() as cur:
                    cur.execute("DELETE FROM sokotrust.ai_violations")
                st.error("Unexpected: the delete was accepted")
                ai_conn().rollback()
            except oracledb.DatabaseError as e:
                st.success(f"Oracle refused it: {str(e).splitlines()[0]}")


# ================================================================ ROUTER
PAGES = {
    "CONSUMER": {"Shop": consumer_shop, "My orders": consumer_orders, "My complaints": consumer_complaints, "AI assistant": ai_page},
    "SELLER": {"Profile & licence": seller_profile, "Trust Score & violations": seller_trust, "Products": seller_products,
               "Orders & refunds": seller_orders, "Complaints": seller_complaints, "AI assistant": ai_page},
    "RDB_OFFICER": {"Licence applications": rdb_applications, "Verification & suspension": rdb_licences,
                    "Seller history": evidence_history, "AI assistant": ai_page},
    "COMPLIANCE_OFFICER": {"Analytics dashboard": analytics_page, "Alerts": co_alerts, "Violations": co_violations,
                           "Complaint deadlines": co_deadlines, "Sellers & Trust Scores": co_sellers,
                           "Evidence history": evidence_history, "Predictions": lambda: predictions_page(True),
                           "AI assistant": ai_page},
    "RICA_INSPECTOR": {"Analytics": analytics_page, "Compliance report": rica_report, "Seller histories":
                       lambda: evidence_history(" (read-only)"), "Violation evidence": rica_violations,
                       "Audit history": rica_audit, "AI assistant": ai_page},
    "ADMIN": {"Users & roles": admin_users, "Configuration & import": admin_config, "Analytics": analytics_page,
              "AI assistant": ai_page},
}


def main():
    try:
        conn()
    except Exception as e:
        st.error(f"Cannot connect to Oracle ({e}). Check SOKO_DB_DSN / SOKO_APP_PASSWORD.")
        return
    if not me():
        login_page()
        return
    roles = [r for r in st.session_state.roles if r in PAGES]
    with st.sidebar:
        st.markdown(f"### 🛡️ SokoTrust\n**{st.session_state.full_name}**")
        role = st.selectbox("Acting as", roles, format_func=ROLE_LABEL.get) if len(roles) > 1 else roles[0]
        if len(roles) == 1:
            st.caption(ROLE_LABEL[role])
        page = st.radio("Menu", list(PAGES[role]))
        if st.button("Log out"):
            for k in ("user_id", "full_name", "roles"):
                st.session_state.pop(k, None)
            st.rerun()
    PAGES[role][page]()


main()

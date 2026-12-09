"""
PROJECT : SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
SCRIPT  : python/streamlit_app.py
PURPOSE : Phase 9  Web Interface (Streamlit).
          - Presentation layer ONLY: all 7 business rules, role checks,
            triggers, and audit logs remain strictly inside Oracle PL/SQL.
          - Auto-discovers schema columns (USER_TAB_COLUMNS) and PL/SQL
            package signatures (USER_ARGUMENTS) and persists feedback across reruns.
"""

import os
import re
import warnings
import oracledb
import pandas as pd
import streamlit as st

from db_config import DB_CONFIG
from ask_system_ai import answer_question

warnings.filterwarnings("ignore", category=UserWarning)

SCREENSHOT_DIR = os.path.join(os.path.dirname(__file__), "..", "screenshots")

st.set_page_config(
    page_title="STFL-RMS | SmartTrade & Freight Logistics Risk Management",
    page_icon="🚢",
    layout="wide",
)


# ============================================================================
# DATABASE CONNECTION & SCHEMA / PL/SQL METADATA HELPERS
# ============================================================================
def get_connection():
    return oracledb.connect(
        user=DB_CONFIG["user"],
        password=DB_CONFIG["password"],
        dsn=DB_CONFIG["dsn"],
    )


def run_query(sql: str, params: dict | None = None) -> pd.DataFrame:
    conn = get_connection()
    try:
        df = pd.read_sql(sql, con=conn, params=params or {})
        df.columns = [c.lower() for c in df.columns]
        return df
    finally:
        conn.close()


@st.cache_data(ttl=300)
def get_schema_columns() -> dict[str, set[str]]:
    df = run_query("SELECT table_name, column_name FROM user_tab_columns")
    mapping: dict[str, set[str]] = {}
    for row in df.itertuples():
        mapping.setdefault(row.table_name.upper(), set()).add(row.column_name.upper())
    return mapping


def resolve_col(table_name: str, candidates: list[str], fallback: str | None = None) -> str:
    cols = get_schema_columns().get(table_name.upper(), set())
    for cand in candidates:
        if cand.upper() in cols:
            return cand.lower()
    if fallback is not None:
        return fallback
    raise KeyError(f"None of {candidates} found in {table_name}. Available: {sorted(cols)}")


def format_oracle_error(exc: Exception) -> str:
    raw = str(exc)
    lines = [ln.strip() for ln in raw.splitlines() if ln.strip()]
    for ln in lines:
        if re.search(r"ORA-20\d{3}", ln):
            return ln
    return lines[0] if lines else raw


def call_plsql_procedure(package_name: str, candidate_procs: list[str], inputs: dict) -> tuple[str, dict]:
    """
    Finds the matching procedure inside `package_name` via USER_ARGUMENTS,
    maps IN/OUT parameters flexibly, executes the PL/SQL block, and commits.
    Returns (resolved_proc_name, out_values_dict).
    """
    conn = get_connection()
    try:
        cur = conn.cursor()
        chosen_proc = None
        args_meta = []

        for proc in candidate_procs:
            cur.execute(
                """
                SELECT argument_name, position, data_type, in_out, defaulted
                FROM user_arguments
                WHERE package_name = UPPER(:pkg)
                  AND object_name  = UPPER(:proc)
                  AND argument_name IS NOT NULL
                ORDER BY position
                """,
                {"pkg": package_name, "proc": proc},
            )
            rows = cur.fetchall()
            if rows:
                chosen_proc = proc.upper()
                args_meta = rows
                break

        if not chosen_proc:
            cur.execute(
                """
                SELECT DISTINCT object_name
                FROM user_arguments
                WHERE package_name = UPPER(:pkg)
                ORDER BY object_name
                """,
                {"pkg": package_name},
            )
            avail = [r[0] for r in cur.fetchall()]
            raise RuntimeError(
                f"None of {candidate_procs} found in {package_name.upper()}. Available procedures: {avail}"
            )

        # Build synonym lookup so P_USER_ID / P_ACTOR_USER_ID / P_ADMIN_ID all resolve cleanly
        norm = {k.upper(): v for k, v in inputs.items()}
        user_val = norm.get("USER_ID") or norm.get("ACTOR_USER_ID") or norm.get("ADMIN_USER_ID")
        if user_val is not None:
            for alias in ["USER_ID", "ACTOR_USER_ID", "ADMIN_USER_ID", "ADMIN_ID", "CHANGED_BY", "APP_USER_ID"]:
                norm.setdefault(alias, user_val)

        bind_vars = {}
        out_vars = {}
        call_clauses = []

        for arg_name, _pos, data_type, in_out, defaulted in args_meta:
            arg_upper = arg_name.upper()
            short_key = arg_upper[2:] if arg_upper.startswith("P_") else arg_upper
            bind_name = f"b_{arg_upper.lower()}"

            if in_out == "OUT":
                ora_type = oracledb.DB_TYPE_NUMBER if "NUMBER" in data_type else oracledb.DB_TYPE_VARCHAR
                var_obj = cur.var(ora_type)
                bind_vars[bind_name] = var_obj
                out_vars[arg_upper] = var_obj
                call_clauses.append(f"{arg_name} => :{bind_name}")
            else:
                if arg_upper in norm:
                    val = norm[arg_upper]
                elif short_key in norm:
                    val = norm[short_key]
                elif defaulted == "Y":
                    continue
                else:
                    # Provide sensible default for optional text notes/reasons if omitted
                    if "VARCHAR" in data_type and any(w in short_key for w in ["REASON", "NOTE", "COMMENT", "DESC"]):
                        val = "Updated via STFL-RMS Web Console"
                    else:
                        continue
                bind_vars[bind_name] = val
                call_clauses.append(f"{arg_name} => :{bind_name}")

        plsql_block = f"BEGIN {package_name.upper()}.{chosen_proc}({', '.join(call_clauses)}); END;"
        cur.execute(plsql_block, bind_vars)
        conn.commit()

        return chosen_proc, {k: v.getvalue() for k, v in out_vars.items()}
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


# ============================================================================
# SIDEBAR: APPLICATION USER & ROLE SELECTOR
# ============================================================================
st.sidebar.title("🚢 STFL-RMS Control Panel")
st.sidebar.caption("INSY 8311 Final Project — Tuyumvire Elissa (29736)")

try:
    user_status_col = resolve_col("APP_USERS", ["ACCOUNT_STATUS", "STATUS", "USER_STATUS", "IS_ACTIVE"])
    user_name_col = resolve_col("APP_USERS", ["FULL_NAME", "DISPLAY_NAME", "USERNAME"])
    users_df = run_query(
        f"""
        SELECT u.user_id,
               u.username,
               u.{user_name_col} AS full_name,
               u.{user_status_col} AS account_status,
               r.role_name
        FROM app_users u
        JOIN roles r ON u.role_id = r.role_id
        ORDER BY u.user_id
        """
    )
except Exception as db_err:
    st.error(f"Database connection failed: {db_err}")
    st.stop()

user_labels = [
    f"[{row.user_id}] {row.username} — {row.role_name} ({row.account_status})"
    for row in users_df.itertuples()
]
selected_label = st.sidebar.selectbox("Active Session User (PL/SQL Actor):", user_labels)
selected_idx = user_labels.index(selected_label)
current_user = users_df.iloc[selected_idx]

is_active_user = str(current_user["account_status"]).upper() in {"ACTIVE", "Y", "1", "TRUE"}
if is_active_user:
    st.sidebar.success(f"Logged in as **{current_user['username']}** (`{current_user['role_name']}`)")
else:
    st.sidebar.error(
        f"Account **{current_user['username']}** is **{current_user['account_status']}** (PL/SQL will block actions)"
    )

st.sidebar.info(
    "**Security Architecture:** All tabs remain visible so you can test PL/SQL role & "
    "active-status enforcement directly in Oracle."
)

# ============================================================================
# MAIN HEADER & TOP KPI METRICS
# ============================================================================
st.title("SmartTrade & Freight Logistics Risk Management System (STFL-RMS)")
st.markdown(
    "Operational governance, automated PL/SQL risk controls, read-only analytics, "
    "next-quarter forecasting, and natural-language AI Q&A."
)

kpi_df = run_query(
    """
    SELECT
        (SELECT COUNT(*) FROM orders) AS total_orders,
        (SELECT COUNT(*) FROM shipments WHERE delivery_status = 'DELAYED_RISK') AS delayed_shipments,
        (SELECT COUNT(*) FROM risk_reviews WHERE review_status = 'PENDING') AS pending_reviews,
        (SELECT COUNT(*) FROM shipment_alerts WHERE alert_status = 'OPEN') AS open_alerts,
        (SELECT COUNT(*) FROM audit_log) AS audit_entries
    FROM dual
    """
)
k1, k2, k3, k4, k5 = st.columns(5)
k1.metric("Total Orders", f"{int(kpi_df['total_orders'].iloc[0]):,}")
k2.metric("Delayed Risk Shipments", f"{int(kpi_df['delayed_shipments'].iloc[0]):,}")
k3.metric("Pending Risk Reviews", f"{int(kpi_df['pending_reviews'].iloc[0]):,}")
k4.metric("Open Shipment Alerts", f"{int(kpi_df['open_alerts'].iloc[0]):,}")
k5.metric("Audit Log Records", f"{int(kpi_df['audit_entries'].iloc[0]):,}")

st.divider()

# ============================================================================
# NAVIGATION TABS
# ============================================================================
(
    tab_orders,
    tab_shipping,
    tab_risk,
    tab_admin,
    tab_audit,
    tab_analytics,
    tab_ai,
) = st.tabs(
    [
        "📦 1. Order Management",
        "🚚 2. Shipping & SLA",
        "🛡️ 3. Risk & Compliance",
        "⚙️ 4. Admin & Live Rules",
        "📜 5. Audit History",
        "📊 6. Analytics & Forecast",
        "🤖 7. Ask Your System (AI)",
    ]
)

# ----------------------------------------------------------------------------
# TAB 1: ORDER MANAGEMENT (ORDER_PKG)
# ----------------------------------------------------------------------------
with tab_orders:
    st.subheader("Create Customer Order & Add Line Items (`ORDER_PKG`)")
    col_ord, col_item = st.columns(2)

    with col_ord:
        st.markdown("#### Step A: Create Order Header (`ORDER_PKG.CREATE_ORDER`)")
        cust_cols = get_schema_columns().get("CUSTOMERS", set())
        if "FIRST_NAME" in cust_cols and "LAST_NAME" in cust_cols:
            cust_expr = "first_name || ' ' || last_name"
        else:
            cust_expr = resolve_col("CUSTOMERS", ["CUSTOMER_NAME", "FULL_NAME", "SEGMENT"])

        cust_df = run_query(f"SELECT customer_id, {cust_expr} AS cname FROM customers FETCH FIRST 25 ROWS ONLY")
        loc_df = run_query("SELECT location_id, country || ' (' || market || ')' AS loc_label FROM geo_locations FETCH FIRST 25 ROWS ONLY")

        cust_choice = st.selectbox("Customer:", [f"{r.customer_id} - {r.cname}" for r in cust_df.itertuples()])
        loc_choice = st.selectbox("Destination Location:", [f"{r.location_id} - {r.loc_label}" for r in loc_df.itertuples()])
        pay_type = st.selectbox("Payment Method:", ["DEBIT", "TRANSFER", "CASH", "PAYMENT"])
        pay_status = st.selectbox("Payment Status:", ["PAID", "PENDING"])

        if st.button("Create Order via PL/SQL", type="primary"):
            try:
                proc, res = call_plsql_procedure(
                    "ORDER_PKG",
                    ["CREATE_ORDER", "PLACE_ORDER", "NEW_ORDER"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "CUSTOMER_ID": int(cust_choice.split(" - ")[0]),
                        "LOCATION_ID": int(loc_choice.split(" - ")[0]),
                        "ORDER_LOCATION_ID": int(loc_choice.split(" - ")[0]),
                        "PAYMENT_TYPE": pay_type,
                        "PAYMENT_STATUS": pay_status,
                    },
                )
                st.success(f"Executed `ORDER_PKG.{proc}` in Oracle! Output: {res}")
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")

    with col_item:
        st.markdown("#### Step B: Add Order Line Item (`ORDER_PKG.ADD_ORDER_ITEM`)")
        recent_orders = run_query(
            "SELECT order_id, order_status, net_sales, net_profit, is_suspected_fraud FROM orders ORDER BY order_id DESC FETCH FIRST 15 ROWS ONLY"
        )
        p_price_col = resolve_col("PRODUCTS", ["UNIT_PRICE", "PRODUCT_PRICE", "LIST_PRICE"])
        p_cost_col = resolve_col("PRODUCTS", ["UNIT_COST", "PRODUCT_COST", "COST_PRICE"], fallback=p_price_col)
        prod_df = run_query(
            f"""
            SELECT product_id, product_name,
                   {p_price_col} AS unit_price,
                   {p_cost_col}  AS unit_cost
            FROM products
            WHERE {p_price_col} > 0
            FETCH FIRST 25 ROWS ONLY
            """
        )

        ord_id_input = st.selectbox("Target Order ID:", recent_orders["order_id"].tolist())
        prod_choice = st.selectbox(
            "Product:",
            [f"{r.product_id} - {r.product_name} (${r.unit_price:.2f} | cost ${r.unit_cost:.2f})" for r in prod_df.itertuples()],
        )
        qty_input = st.number_input("Quantity (Rule 6 allows 1–50):", min_value=0, max_value=100, value=2)
        disc_pct_input = st.number_input(
            "Discount % (Try > current MAX_DISCOUNT_PCT to test Rule 2):",
            min_value=0.0,
            max_value=80.0,
            value=10.0,
            step=1.0,
        )

        if st.button("Add Line Item via PL/SQL", type="primary"):
            try:
                proc, res = call_plsql_procedure(
                    "ORDER_PKG",
                    ["ADD_ORDER_ITEM", "ADD_ITEM", "INSERT_ORDER_ITEM"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ORDER_ID": int(ord_id_input),
                        "PRODUCT_ID": int(prod_choice.split(" - ")[0]),
                        "QUANTITY": int(qty_input),
                        "DISCOUNT_RATE": round(float(disc_pct_input) / 100.0, 4),
                        "ITEM_DISCOUNT_RATE": round(float(disc_pct_input) / 100.0, 4),
                    },
                )
                st.success(f"Executed `ORDER_PKG.{proc}` — order totals recalculated! Output: {res}")
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")

    st.markdown("#### Recent Orders Snapshot")
    st.dataframe(recent_orders, use_container_width=True)

# ----------------------------------------------------------------------------
# TAB 2: SHIPPING & LOGISTICS (LOGISTICS_PKG)
# ----------------------------------------------------------------------------
with tab_shipping:
    st.subheader("Shipment Assignment & Delivery Recording (`LOGISTICS_PKG`)")
    col_ship1, col_ship2 = st.columns(2)

    with col_ship1:
        st.markdown("#### Assign Shipping Mode & Dispatch (`LOGISTICS_PKG.ASSIGN_SHIPMENT`)")
        ship_orders = run_query(
            "SELECT order_id, order_status, net_sales, is_suspected_fraud FROM orders ORDER BY order_id DESC FETCH FIRST 20 ROWS ONLY"
        )
        modes_df = run_query("SELECT shipping_mode_id, mode_name, max_sla_days FROM shipping_modes ORDER BY max_sla_days")

        target_ord = st.selectbox("Order ID to Dispatch:", ship_orders["order_id"].tolist(), key="ship_ord_sel")
        mode_choice = st.selectbox(
            "Shipping Mode:",
            [f"{r.shipping_mode_id} - {r.mode_name} (Max SLA: {r.max_sla_days}d)" for r in modes_df.itertuples()],
        )
        sched_days = st.number_input("Scheduled Transit Days (Rule 4 check):", min_value=0, max_value=15, value=1)
        carrier_name = st.text_input("Carrier Name:", value="DHL Express Africa")

        if st.button("Assign Shipment via PL/SQL", type="primary"):
            try:
                proc, res = call_plsql_procedure(
                    "LOGISTICS_PKG",
                    ["ASSIGN_SHIPMENT", "CREATE_SHIPMENT", "DISPATCH_ORDER"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ORDER_ID": int(target_ord),
                        "SHIPPING_MODE_ID": int(mode_choice.split(" - ")[0]),
                        "SCHEDULED_DAYS": int(sched_days),
                        "SCHEDULED_TRANSIT_DAYS": int(sched_days),
                        "CARRIER_NAME": carrier_name,
                    },
                )
                st.success(f"Executed `LOGISTICS_PKG.{proc}` in Oracle! Output: {res}")
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")

    with col_ship2:
        st.markdown("#### Record Actual Delivery (`LOGISTICS_PKG.RECORD_DELIVERY`)")
        shipments_df = run_query(
            """
            SELECT s.shipment_id, s.order_id, sm.mode_name, s.scheduled_transit_days,
                   s.actual_transit_days, s.delivery_status
            FROM shipments s
            JOIN shipping_modes sm ON s.shipping_mode_id = sm.shipping_mode_id
            ORDER BY s.shipment_id DESC
            FETCH FIRST 20 ROWS ONLY
            """
        )
        ship_id_sel = st.selectbox("Shipment ID:", shipments_df["shipment_id"].tolist())
        actual_days_in = st.number_input(
            "Actual Transit Days (Exceeding scheduled SLA triggers Rule 7 alert):",
            min_value=0,
            max_value=30,
            value=5,
        )

        if st.button("Record Delivery via PL/SQL", type="primary"):
            try:
                proc, res = call_plsql_procedure(
                    "LOGISTICS_PKG",
                    ["RECORD_DELIVERY", "UPDATE_DELIVERY", "COMPLETE_DELIVERY"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "SHIPMENT_ID": int(ship_id_sel),
                        "ACTUAL_DAYS": int(actual_days_in),
                        "ACTUAL_TRANSIT_DAYS": int(actual_days_in),
                    },
                )
                st.success(f"Executed `LOGISTICS_PKG.{proc}` — SLA trigger checked automatically! Output: {res}")
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")

    st.markdown("#### Recent Shipments")
    st.dataframe(shipments_df, use_container_width=True)

# ----------------------------------------------------------------------------
# TAB 3: RISK & COMPLIANCE (RISK_PKG)
# ----------------------------------------------------------------------------
with tab_risk:
    st.subheader("Risk Reviews & High-Value Clearances (`RISK_PKG`)")
    col_r1, col_r2 = st.columns(2)

    with col_r1:
        st.markdown("#### Open Risk Reviews (`RISK_REVIEWS`)")
        reviews_df = run_query("SELECT * FROM risk_reviews ORDER BY review_id DESC FETCH FIRST 20 ROWS ONLY")
        st.dataframe(reviews_df, use_container_width=True)

    with col_r2:
        st.markdown("#### Open Late-Delivery Alerts (`SHIPMENT_ALERTS`)")
        alerts_df = run_query("SELECT * FROM shipment_alerts ORDER BY alert_id DESC FETCH FIRST 20 ROWS ONLY")
        st.dataframe(alerts_df, use_container_width=True)

    st.markdown("#### Approve / Reject Risk Case (`RISK_PKG`)")
    if not reviews_df.empty:
        rev_id = st.selectbox("Select Review ID:", reviews_df["review_id"].tolist())
        decision = st.selectbox("Compliance Decision:", ["APPROVED", "REJECTED"])
        reason_note = st.text_input("Officer Justification:", value="Verified customer contract and margin exception.")
        if st.button("Submit Compliance Decision via PL/SQL", type="primary"):
            try:
                proc, res = call_plsql_procedure(
                    "RISK_PKG",
                    ["DECIDE_RISK_REVIEW", "REVIEW_RISK_CASE", "APPROVE_RISK_OVERRIDE", "PROCESS_RISK_REVIEW"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "REVIEW_ID": int(rev_id),
                        "DECISION": decision,
                        "REVIEW_STATUS": decision,
                        "NOTES": reason_note,
                        "DECISION_NOTES": reason_note,
                        "REASON": reason_note,
                    },
                )
                st.success(f"Executed `RISK_PKG.{proc}` and logged decision in `AUDIT_LOG`! Output: {res}")
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")

# ----------------------------------------------------------------------------
# TAB 4: ADMINISTRATION & LIVE RULE CHANGE (POLICY_PKG & SECURITY_PKG — Demo Part 14)
# ----------------------------------------------------------------------------
with tab_admin:
    st.subheader("Live Policy Threshold Configuration & User Management (Demo Part 14)")

    if "admin_feedback" in st.session_state:
        level, msg = st.session_state.pop("admin_feedback")
        if level == "success":
            st.success(msg)
        else:
            st.error(msg)

    pol_df = run_query("SELECT * FROM policy_config ORDER BY policy_key")
    st.dataframe(pol_df, use_container_width=True)

    col_p1, col_p2 = st.columns(2)
    with col_p1:
        st.markdown("#### Modify Policy Threshold Live (`POLICY_PKG`)")
        pol_key = st.selectbox("Policy Key:", pol_df["policy_key"].tolist())
        curr_val = float(pol_df.loc[pol_df["policy_key"] == pol_key, "policy_value"].iloc[0])
        new_val = st.number_input("New Policy Value:", value=curr_val, step=1.0)
        if st.button("Update Policy Rule in Oracle", type="primary"):
            try:
                proc, _ = call_plsql_procedure(
                    "POLICY_PKG",
                   ["UPDATE_THRESHOLD", "UPDATE_POLICY", "SET_POLICY", "SET_POLICY_VALUE", "UPDATE_POLICY_VALUE", "MODIFY_POLICY"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "POLICY_KEY": pol_key,
                        "NEW_VALUE": float(new_val),
                        "POLICY_VALUE": float(new_val),
                        "VALUE": float(new_val),
                    },
                )
                st.session_state["admin_feedback"] = (
                    "success",
                    f"Executed `POLICY_PKG.{proc}`: `{pol_key}` changed from {curr_val} to {new_val} in Oracle and recorded in `AUDIT_LOG`!",
                )
                st.rerun()
            except Exception as exc:
                st.session_state["admin_feedback"] = ("error", f"PL/SQL Blocked Action: {format_oracle_error(exc)}")
                st.rerun()

    with col_p2:
        st.markdown("#### Toggle User Account Status (`SECURITY_PKG`)")
        target_u = st.selectbox(
            "Target User:",
            [f"{r.user_id} - {r.username} ({r.account_status})" for r in users_df.itertuples()],
        )
        new_status = st.selectbox("New Status:", ["ACTIVE", "INACTIVE"])
        if st.button("Update User Status via PL/SQL"):
            try:
                proc, _ = call_plsql_procedure(
                    "SECURITY_PKG",
                    ["SET_USER_STATUS", "UPDATE_USER_STATUS", "CHANGE_USER_STATUS"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "TARGET_USER_ID": int(target_u.split(" - ")[0]),
                        "NEW_STATUS": new_status,
                        "STATUS": new_status,
                        "ACCOUNT_STATUS": new_status,
                    },
                )
                st.session_state["admin_feedback"] = (
                    "success",
                    f"Executed `SECURITY_PKG.{proc}`: user updated to {new_status} and logged in `AUDIT_LOG`!",
                )
                st.rerun()
            except Exception as exc:
                st.session_state["admin_feedback"] = ("error", f"PL/SQL Blocked Action: {format_oracle_error(exc)}")
                st.rerun()

# ----------------------------------------------------------------------------
# TAB 5: AUDIT HISTORY (AUDIT_LOG)
# ----------------------------------------------------------------------------
with tab_audit:
    st.subheader("Immutable Audit Trail (`AUDIT_LOG`)")
    if st.button("Refresh Audit Log"):
        st.rerun()
    audit_user_col = resolve_col("AUDIT_LOG", ["APP_USER_ID", "CHANGED_BY_USER_ID", "USER_ID"])
    audit_df = run_query(
        f"""
        SELECT a.*, u.username AS actor_user, r.role_name
        FROM audit_log a
        LEFT JOIN app_users u ON a.{audit_user_col} = u.user_id
        LEFT JOIN roles r     ON u.role_id = r.role_id
        ORDER BY a.audit_id DESC
        FETCH FIRST 50 ROWS ONLY
        """
    )
    st.dataframe(audit_df, use_container_width=True)

# ----------------------------------------------------------------------------
# TAB 6: ANALYTICS & FORECASTING CHARTS
# ----------------------------------------------------------------------------
with tab_analytics:
    st.subheader("Analytical Findings (Q1–Q4) & Two-Method Next-Quarter Forecast (Q5)")
    charts = [
        ("Question 1: Late-Delivery Rates by Shipping Mode (Africa vs. Other Regions)", "05_q1_shipping_performance.png"),
        ("Question 2: Promotional Discount Band vs. Profitability Crossover", "06_q2_discount_profitability.png"),
        ("Question 3: Suspected Fraud & Cancellations by Payment Type and Market", "07_q3_fraud_cancellations.png"),
        ("Question 4: Top 12 Countries by Transit SLA Delay Gap", "08_q4_country_delay_gaps.png"),
        ("Question 5: Moving Average vs. Linear Regression & Next-Quarter Forecast", "09_q5_forecast_evaluation.png"),
    ]
    for title, fname in charts:
        st.markdown(f"#### {title}")
        img_path = os.path.join(SCREENSHOT_DIR, fname)
        if os.path.exists(img_path):
            st.image(img_path, use_container_width=True)
        else:
            st.warning(f"Chart {fname} not found. Run `py python/analytics_and_forecast.py` first.")

# ----------------------------------------------------------------------------
# TAB 7: ASK YOUR SYSTEM (READ-ONLY AI Q&A)
# ----------------------------------------------------------------------------
with tab_ai:
    st.subheader("Ask Your System — Natural-Language AI Q&A (Read-Only Views Only)")
    st.caption(
        "Connected strictly to the 7 WITH READ ONLY Oracle views (VW_AI_*). "
        "Cannot modify records and refuses to fabricate unavailable attributes."
    )

    sample_qs = [
        "Which shipping mode has the highest late-delivery rate globally?",
        "Which shipping mode in the Africa market has the highest late-delivery rate?",
        "Which payment type has the highest concentration of suspected fraud?",
        "What are the predicted order volumes and late-delivery rates for the next quarter?",
        "What were the driver fuel costs and truck maintenance expenses in 2017?",
    ]
    chosen_sample = st.selectbox("Quick Sample Questions (Supported + Out-of-Scope):", [""] + sample_qs)
    user_question = st.text_input("Or type your own question in plain English:", value=chosen_sample)

    if st.button("Ask STFL-RMS AI", type="primary") and user_question.strip():
        ai_res = answer_question(user_question)
        if ai_res["status"] == "ANSWERED":
            st.success(ai_res["answer"])
        else:
            st.warning(ai_res["answer"])
        with st.expander("Inspect Read-Only View & SQL Audit Trail"):
            st.write(f"**Engine:** {ai_res['engine']}")
            st.write(f"**Read-Only View Used:** `{ai_res['view_used']}`")
            st.code(ai_res["sql"], language="sql")
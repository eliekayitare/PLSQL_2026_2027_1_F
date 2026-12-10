"""
PROJECT : SmartTrade & Freight Logistics Risk Management System (STFL-RMS)
SCRIPT  : python/streamlit_app.py
PURPOSE : Web Application Interface (Option A — Streamlit).
          - High-contrast Maritime Slate & Ocean-Teal enterprise theme with
            zero greyed-out text across all views.
          - Presentation layer ONLY: all 7 business rules, role checks,
            triggers, and audit logs remain strictly inside Oracle PL/SQL.
"""

import os
import re
import uuid
import warnings
import oracledb
import pandas as pd
import streamlit as st

from db_config import DB_CONFIG
from ask_system_ai import answer_question

warnings.filterwarnings("ignore", category=UserWarning)

SCREENSHOT_DIR = os.path.join(os.path.dirname(__file__), "..", "screenshots")

st.set_page_config(
    page_title="STFL-RMS | SmartTrade & Freight Logistics",
    page_icon="🚢",
    layout="wide",
    initial_sidebar_state="expanded",
)


# ============================================================================
# DATABASE CONNECTION & SCHEMA METADATA HELPERS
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
    """Loads table -> column set from USER_TAB_COLUMNS to prevent ORA-00904 mismatches."""
    df = run_query("SELECT table_name, column_name FROM user_tab_columns")
    mapping: dict[str, set[str]] = {}
    for row in df.itertuples():
        mapping.setdefault(row.table_name.upper(), set()).add(row.column_name.upper())
    return mapping


def resolve_col(table_name: str, candidates: list[str], fallback: str | None = None) -> str:
    """Returns the first candidate column name that exists on `table_name`."""
    cols = get_schema_columns().get(table_name.upper(), set())
    for cand in candidates:
        if cand.upper() in cols:
            return cand.lower()
    if fallback is not None:
        return fallback
    raise KeyError(f"None of {candidates} found in {table_name}. Available: {sorted(cols)}")


def format_oracle_error(exc: Exception) -> str:
    """Extracts clean ORA-20xxx business-rule messages from Oracle exceptions."""
    raw = str(exc)
    lines = [ln.strip() for ln in raw.splitlines() if ln.strip()]
    for ln in lines:
        if re.search(r"ORA-20\d{3}", ln):
            return ln
    return lines[0] if lines else raw


def call_plsql_procedure(package_name: str, procedure_candidates: str | list[str], inputs: dict) -> dict:
    """
    Inspects USER_ARGUMENTS in Oracle to find the matching procedure name,
    binds IN/OUT parameters dynamically, and executes inside Oracle PL/SQL.
    """
    candidates = [procedure_candidates] if isinstance(procedure_candidates, str) else list(procedure_candidates)
    conn = get_connection()
    try:
        cur = conn.cursor()
        selected_proc = None
        args_meta = []

        for proc_name in candidates:
            cur.execute(
                """
                SELECT argument_name, position, data_type, in_out
                FROM user_arguments
                WHERE package_name = UPPER(:pkg)
                  AND object_name  = UPPER(:proc)
                  AND argument_name IS NOT NULL
                ORDER BY position
                """,
                {"pkg": package_name, "proc": proc_name},
            )
            rows = cur.fetchall()
            if rows:
                selected_proc = proc_name.upper()
                args_meta = rows
                break

        if not selected_proc:
            raise RuntimeError(
                f"None of {candidates} found in {package_name.upper()} (check USER_ARGUMENTS)."
            )

        normalized_inputs = {k.upper(): v for k, v in inputs.items()}
        bind_vars = {}
        out_vars = {}
        call_clauses = []

        for arg_name, _pos, data_type, in_out in args_meta:
            arg_upper = arg_name.upper()
            short_key = arg_upper[2:] if arg_upper.startswith("P_") else arg_upper
            bind_name = f"b_{arg_upper.lower()}"

            if in_out == "OUT":
                ora_type = oracledb.DB_TYPE_NUMBER if "NUMBER" in data_type else oracledb.DB_TYPE_VARCHAR
                var_obj = cur.var(ora_type)
                bind_vars[bind_name] = var_obj
                out_vars[arg_upper] = var_obj
            else:
                if arg_upper in normalized_inputs:
                    val = normalized_inputs[arg_upper]
                elif short_key in normalized_inputs:
                    val = normalized_inputs[short_key]
                else:
                    continue
                bind_vars[bind_name] = val

            call_clauses.append(f"{arg_name} => :{bind_name}")

        plsql_block = f"BEGIN {package_name.upper()}.{selected_proc}({', '.join(call_clauses)}); END;"
        cur.execute(plsql_block, bind_vars)
        conn.commit()

        return {k: v.getvalue() for k, v in out_vars.items()}
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


# ============================================================================
# SESSION STATE: NAVIGATION & MULTI-SESSION AI CONVERSATIONS
# ============================================================================
if "active_page" not in st.session_state:
    st.session_state.active_page = "home"

if "ai_sessions" not in st.session_state:
    first_id = str(uuid.uuid4())[:8]
    st.session_state.ai_sessions = {
        first_id: {"title": "Session 1", "messages": []}
    }
    st.session_state.current_ai_session_id = first_id


def go_to(page_key: str):
    st.session_state.active_page = page_key
    st.rerun()


def create_new_ai_chat():
    new_id = str(uuid.uuid4())[:8]
    session_num = len(st.session_state.ai_sessions) + 1
    st.session_state.ai_sessions[new_id] = {"title": f"Session {session_num}", "messages": []}
    st.session_state.current_ai_session_id = new_id
    st.session_state.active_page = "ai"
    st.rerun()


# ============================================================================
# HIGH-CONTRAST MARITIME SLATE & OCEAN-TEAL THEME (ZERO GREYED TEXT)
# ============================================================================
st.markdown(
    """
    <style>
    /* Unified high-contrast light workspace across all pages */
    .stApp {
        background-color: #F8FAFC !important;
        color: #0F172A !important;
    }
    .block-container {
        padding-top: 1.2rem !important;
        padding-bottom: 2.5rem !important;
        max-width: 1240px;
    }
    header[data-testid="stHeader"] {
        background: transparent;
        height: 0.5rem;
    }

    /* Force crisp dark ink and full opacity on all main-pane text, labels, and captions */
    div.block-container p,
    div.block-container span,
    div.block-container label,
    div.block-container li,
    div.block-container div[data-testid="stCaptionContainer"] *,
    div.block-container div[data-testid="stWidgetLabel"] * {
        color: #0F172A !important;
        opacity: 1 !important;
    }

    /* Left Navigation Sidebar (crisp white & sky-blue text on deep navy) */
    section[data-testid="stSidebar"] {
        background-color: #0F172A !important;
        border-right: 1px solid #1E293B;
    }
    section[data-testid="stSidebar"] * {
        color: #FFFFFF !important;
        opacity: 1 !important;
    }
    .sidebar-brand-box {
        padding: 4px 2px 12px 2px;
        border-bottom: 1px solid #1E293B;
        margin-bottom: 10px;
    }
    .sidebar-brand-title {
        font-size: 1.15rem;
        font-weight: 800;
        color: #38BDF8 !important;
        letter-spacing: 0.4px;
        margin: 0;
    }
    .sidebar-brand-sub {
        font-size: 0.76rem;
        color: #E0F2FE !important;
        margin: 2px 0 0 0;
    }
    .sidebar-section-label {
        font-size: 0.70rem;
        font-weight: 700;
        letter-spacing: 1.1px;
        color: #7DD3FC !important;
        text-transform: uppercase;
        margin: 14px 0 6px 4px;
    }

    /* Sidebar Navigation Buttons */
    section[data-testid="stSidebar"] div.stButton > button {
        width: 100%;
        text-align: left !important;
        justify-content: flex-start !important;
        border-radius: 8px !important;
        padding: 0.50rem 0.80rem !important;
        font-size: 0.88rem !important;
        font-weight: 600 !important;
        border: none !important;
        margin-bottom: 2px !important;
    }
    section[data-testid="stSidebar"] div.stButton > button[kind="primary"] {
        background-color: #0284C7 !important;
        color: #FFFFFF !important;
    }
    section[data-testid="stSidebar"] div.stButton > button[kind="secondary"] {
        background-color: transparent !important;
        color: #F8FAFC !important;
    }
    section[data-testid="stSidebar"] div.stButton > button[kind="secondary"]:hover {
        background-color: #1E293B !important;
        color: #FFFFFF !important;
    }
    section[data-testid="stSidebar"] div[data-baseweb="select"] > div {
        background-color: #1E293B !important;
        border-color: #334155 !important;
        color: #FFFFFF !important;
    }

    /* Top Executive Header Card */
    .stfl-header-card {
        background-color: #FFFFFF;
        border: 1px solid #CBD5E1;
        border-left: 5px solid #0284C7;
        border-radius: 10px;
        padding: 16px 22px;
        margin-bottom: 16px;
        box-shadow: 0 1px 3px rgba(15, 23, 42, 0.05);
    }
    .stfl-header-title {
        font-size: 1.45rem;
        font-weight: 800;
        color: #0F172A !important;
        margin: 0 0 4px 0;
    }
    .stfl-header-sub {
        font-size: 0.90rem;
        color: #1E293B !important;
        margin: 0;
    }

    /* High-Contrast KPI Metric Cards */
    div[data-testid="stMetric"] {
        background-color: #FFFFFF !important;
        border: 1px solid #CBD5E1 !important;
        border-radius: 10px;
        padding: 12px 16px;
        box-shadow: 0 1px 3px rgba(15, 23, 42, 0.06);
    }
    div[data-testid="stMetricLabel"] p,
    div[data-testid="stMetricLabel"] label {
        color: #1E293B !important;
        font-weight: 700 !important;
        opacity: 1 !important;
    }
    div[data-testid="stMetricValue"] div {
        color: #0F172A !important;
        font-weight: 800 !important;
        opacity: 1 !important;
    }

    /* Section Headings & Module Descriptions */
    .module-group-title {
        font-size: 1.08rem;
        font-weight: 800;
        color: #0F172A !important;
        margin: 18px 0 8px 0;
        padding-bottom: 5px;
        border-bottom: 2px solid #CBD5E1;
    }
    .module-desc-text {
        font-size: 0.84rem;
        color: #1E293B !important;
        font-weight: 500;
        margin-top: -6px;
        margin-bottom: 12px;
        padding-left: 2px;
    }

    /* Inputs, Selectboxes, Placeholders & Bottom Chat Bar */
    div.block-container input,
    div.block-container textarea,
    div.block-container div[data-baseweb="select"] > div,
    div[data-testid="stBottom"] textarea {
        background-color: #FFFFFF !important;
        color: #0F172A !important;
        border-color: #94A3B8 !important;
    }
    div.block-container input::placeholder,
    div[data-testid="stBottom"] textarea::placeholder {
        color: #334155 !important;
        opacity: 1 !important;
    }
    div[data-testid="stBottom"] {
        background-color: #F8FAFC !important;
    }

    /* Main Content Buttons */
    div.block-container div.stButton > button[kind="primary"] {
        background-color: #0284C7 !important;
        border-color: #0284C7 !important;
        color: #FFFFFF !important;
        border-radius: 8px !important;
        font-weight: 700 !important;
    }
    div.block-container div.stButton > button[kind="primary"] * {
        color: #FFFFFF !important;
    }
    div.block-container div.stButton > button[kind="primary"]:hover {
        background-color: #0369A1 !important;
        border-color: #0369A1 !important;
    }
    div.block-container div.stButton > button[kind="secondary"] {
        background-color: #FFFFFF !important;
        border: 1px solid #94A3B8 !important;
        color: #0F172A !important;
        border-radius: 8px !important;
        font-weight: 600 !important;
        text-align: left !important;
    }
    div.block-container div.stButton > button[kind="secondary"]:hover {
        border-color: #0284C7 !important;
        background-color: #F0F9FF !important;
    }
    </style>
    """,
    unsafe_allow_html=True,
)


# ============================================================================
# LOAD ORACLE USERS & LIVE KPI METRICS
# ============================================================================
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
except Exception as db_err:
    st.error(f"Database connection failed: {db_err}")
    st.stop()


# ============================================================================
# LEFT SIDEBAR NAVIGATION
# ============================================================================
with st.sidebar:
    st.markdown(
        """
        <div class="sidebar-brand-box">
            <p class="sidebar-brand-title">🚢 STFL-RMS</p>
            <p class="sidebar-brand-sub">SmartTrade &amp; Freight Logistics</p>
        </div>
        """,
        unsafe_allow_html=True,
    )

    st.markdown('<div class="sidebar-section-label">Operations</div>', unsafe_allow_html=True)
    ops_nav = [
        ("home", "🏠 System Overview"),
        ("orders", "📦 Order Management"),
        ("shipping", "🚚 Shipping & SLA"),
        ("risk", "🛡️ Risk & Compliance"),
    ]
    for p_key, p_label in ops_nav:
        if st.button(
            p_label,
            key=f"sb_nav_{p_key}",
            type="primary" if st.session_state.active_page == p_key else "secondary",
        ):
            go_to(p_key)

    st.markdown('<div class="sidebar-section-label">Governance &amp; Analytics</div>', unsafe_allow_html=True)
    gov_nav = [
        ("admin", "⚙️ Admin & Live Rules"),
        ("audit", "📜 Audit History"),
        ("analytics", "📊 Analytics & Forecast"),
        ("ai", "💬 Ask Your System (AI)"),
    ]
    for p_key, p_label in gov_nav:
        if st.button(
            p_label,
            key=f"sb_nav_{p_key}",
            type="primary" if st.session_state.active_page == p_key else "secondary",
        ):
            go_to(p_key)

    # Show conversation controls in sidebar when AI Q&A tab is active
    if st.session_state.active_page == "ai":
        st.markdown('<div class="sidebar-section-label">AI Conversations</div>', unsafe_allow_html=True)
        if st.button("＋ New Conversation", key="sb_new_ai_chat", type="secondary"):
            create_new_ai_chat()
        for sid, sdata in reversed(list(st.session_state.ai_sessions.items())):
            is_curr = sid == st.session_state.current_ai_session_id
            marker = "▸ " if is_curr else "· "
            short_title = (sdata["title"][:24] + "…") if len(sdata["title"]) > 25 else sdata["title"]
            if st.button(
                f"{marker}{short_title}",
                key=f"sb_chat_{sid}",
                type="primary" if is_curr else "secondary",
            ):
                st.session_state.current_ai_session_id = sid
                st.rerun()

    st.divider()

    st.markdown('<div class="sidebar-section-label">Active PL/SQL Session Actor</div>', unsafe_allow_html=True)
    user_labels = [
        f"[{row.user_id}] {row.username} — {row.role_name} ({row.account_status})"
        for row in users_df.itertuples()
    ]
    selected_label = st.selectbox(
        "Active Session User:",
        user_labels,
        key="sidebar_user_selector",
        label_visibility="collapsed",
    )
    selected_idx = user_labels.index(selected_label)
    current_user = users_df.iloc[selected_idx]
    is_active_user = str(current_user["account_status"]).upper() in {"ACTIVE", "Y", "1", "TRUE"}

    if is_active_user:
        st.success(f"🟢 {current_user['username']} ({current_user['role_name']})")
    else:
        st.error(f"🔴 {current_user['username']} ({current_user['account_status']})")


# ============================================================================
# SHARED HEADER & LIVE KPI STRIP
# ============================================================================
actor_summary = (
    f"Active Actor: {current_user['username']} ({current_user['role_name']})"
    if is_active_user
    else f"Inactive Actor: {current_user['username']} — Oracle PL/SQL will reject write actions"
)

st.markdown(
    f"""
    <div class="stfl-header-card">
        <p class="stfl-header-title">SmartTrade &amp; Freight Logistics Risk Management System (STFL-RMS)</p>
        <p class="stfl-header-sub">
            Oracle PL/SQL Business-Rule Enforcement, Real-Time Audit Governance, Forecasting &amp; Read-Only AI Q&amp;A &nbsp;|&nbsp;
            <b>{actor_summary}</b>
        </p>
    </div>
    """,
    unsafe_allow_html=True,
)


def render_back_bar(module_title: str):
    c_back, c_title = st.columns([1.3, 4.7])
    with c_back:
        if st.button("← Back to Overview", key=f"back_{module_title}", use_container_width=True):
            go_to("home")
    with c_title:
        st.markdown(f"### {module_title}")
    st.divider()


# ============================================================================
# PAGE 1: SYSTEM OVERVIEW (KPIs + FILTERABLE MODULE DIRECTORY)
# ============================================================================
if st.session_state.active_page == "home":
    k1, k2, k3, k4, k5 = st.columns(5)
    k1.metric("Total Orders", f"{int(kpi_df['total_orders'].iloc[0]):,}")
    k2.metric("Delayed Risk Shipments", f"{int(kpi_df['delayed_shipments'].iloc[0]):,}")
    k3.metric("Pending Risk Reviews", f"{int(kpi_df['pending_reviews'].iloc[0]):,}")
    k4.metric("Open Shipment Alerts", f"{int(kpi_df['open_alerts'].iloc[0]):,}")
    k5.metric("Audit Log Records", f"{int(kpi_df['audit_entries'].iloc[0]):,}")

    st.write("")
    search_query = st.text_input(
        "Filter system modules:",
        placeholder="Filter modules by keyword (e.g., orders, shipping, fraud, policy rules, forecast, AI)...",
        label_visibility="collapsed",
        key="portal_service_search",
    )

    catalog = [
        {
            "category": "Trade & Order Operations",
            "services": [
                {
                    "key": "orders",
                    "title": "📦 Create & Manage Orders",
                    "desc": "Create orders & line items via ORDER_PKG (Rules 1, 2 & 6)",
                    "tags": "order merchant discount quantity price create add item",
                },
                {
                    "key": "shipping",
                    "title": "🚚 Shipping & SLA Dispatch",
                    "desc": "Assign carriers & validate SLA limits via LOGISTICS_PKG (Rules 3, 4 & 5)",
                    "tags": "shipping dispatch carrier sla same day first class standard",
                },
                {
                    "key": "shipping",
                    "title": "⏱️ Delivery & Delay Alerts",
                    "desc": "Record actual transit days & trigger DELAYED_RISK alerts (Rule 7)",
                    "tags": "delivery delay alert transit late escalation",
                },
            ],
        },
        {
            "category": "Risk, Compliance & Governance",
            "services": [
                {
                    "key": "risk",
                    "title": "🛡️ Risk & Fraud Compliance",
                    "desc": "Review suspected fraud, negative-profit orders & high-value holds (RISK_PKG)",
                    "tags": "risk fraud compliance override review clearance pending",
                },
                {
                    "key": "admin",
                    "title": "⚙️ Live Policy Thresholds & Users",
                    "desc": "Modify MAX_DISCOUNT_PCT live & toggle user status (Demo Part 14)",
                    "tags": "admin policy threshold rule live change user status activate",
                },
                {
                    "key": "audit",
                    "title": "📜 Immutable Audit Trail",
                    "desc": "Inspect every who, what, old/new value & timestamp in AUDIT_LOG",
                    "tags": "audit log history trail accountability compliance",
                },
            ],
        },
        {
            "category": "Analytics, Forecasting & AI",
            "services": [
                {
                    "key": "analytics",
                    "title": "📊 Analytical Findings (Q1–Q4)",
                    "desc": "Shipping SLAs, discount profit erosion, fraud & country delay gaps",
                    "tags": "analytics charts findings q1 q2 q3 q4 profit fraud africa",
                },
                {
                    "key": "analytics",
                    "title": "📈 Next-Quarter Demand Forecast",
                    "desc": "Moving Average vs. Linear Regression & hub capacity warnings (Q5)",
                    "tags": "forecast prediction next quarter moving average regression capacity",
                },
                {
                    "key": "ai",
                    "title": "💬 Ask Your System (Read-Only AI)",
                    "desc": "Continuous natural-language Q&A strictly over 7 WITH READ ONLY views",
                    "tags": "ai chat assistant natural language question read only view",
                },
            ],
        },
    ]

    q_filter = search_query.strip().lower()
    matched_any = False

    for group in catalog:
        visible_services = [
            srv
            for srv in group["services"]
            if not q_filter
            or q_filter in srv["title"].lower()
            or q_filter in srv["desc"].lower()
            or q_filter in srv["tags"].lower()
            or q_filter in group["category"].lower()
        ]
        if not visible_services:
            continue

        matched_any = True
        st.markdown(f'<div class="module-group-title">{group["category"]}</div>', unsafe_allow_html=True)
        cols = st.columns(3)
        for idx, srv in enumerate(visible_services):
            with cols[idx % 3]:
                if st.button(srv["title"], key=f"srv_{group['category']}_{idx}", use_container_width=True):
                    go_to(srv["key"])
                st.markdown(f'<div class="module-desc-text">{srv["desc"]}</div>', unsafe_allow_html=True)

    if not matched_any:
        st.info(f"No modules matched '{search_query}'. Clear the filter or select **💬 Ask Your System (AI)** in the left menu.")


# ============================================================================
# PAGE 2: ORDER MANAGEMENT
# ============================================================================
elif st.session_state.active_page == "orders":
    render_back_bar("📦 Order Management (`ORDER_PKG` — Rules 1, 2 & 6)")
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
                res = call_plsql_procedure(
                    "ORDER_PKG",
                    ["CREATE_ORDER"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ACTOR_USER_ID": int(current_user["user_id"]),
                        "CUSTOMER_ID": int(cust_choice.split(" - ")[0]),
                        "LOCATION_ID": int(loc_choice.split(" - ")[0]),
                        "ORDER_LOCATION_ID": int(loc_choice.split(" - ")[0]),
                        "PAYMENT_TYPE": pay_type,
                        "PAYMENT_STATUS": pay_status,
                    },
                )
                st.success(f"Order created successfully in Oracle! Output: {res}")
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
                res = call_plsql_procedure(
                    "ORDER_PKG",
                    ["ADD_ORDER_ITEM"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ACTOR_USER_ID": int(current_user["user_id"]),
                        "ORDER_ID": int(ord_id_input),
                        "PRODUCT_ID": int(prod_choice.split(" - ")[0]),
                        "QUANTITY": int(qty_input),
                        "DISCOUNT_RATE": round(float(disc_pct_input) / 100.0, 4),
                    },
                )
                st.success(f"Order item added & totals recalculated by trigger! Output: {res}")
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")

    st.markdown("#### Recent Orders Snapshot")
    st.dataframe(recent_orders, use_container_width=True)


# ============================================================================
# PAGE 3: SHIPPING & LOGISTICS
# ============================================================================
elif st.session_state.active_page == "shipping":
    render_back_bar("🚚 Shipping & SLA Logistics (`LOGISTICS_PKG` — Rules 3, 4, 5 & 7)")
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
                res = call_plsql_procedure(
                    "LOGISTICS_PKG",
                    ["ASSIGN_SHIPMENT"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ACTOR_USER_ID": int(current_user["user_id"]),
                        "ORDER_ID": int(target_ord),
                        "SHIPPING_MODE_ID": int(mode_choice.split(" - ")[0]),
                        "SCHEDULED_DAYS": int(sched_days),
                        "SCHEDULED_TRANSIT_DAYS": int(sched_days),
                        "CARRIER_NAME": carrier_name,
                    },
                )
                st.success(f"Shipment assigned in Oracle! Output: {res}")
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
                res = call_plsql_procedure(
                    "LOGISTICS_PKG",
                    ["RECORD_DELIVERY"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ACTOR_USER_ID": int(current_user["user_id"]),
                        "SHIPMENT_ID": int(ship_id_sel),
                        "ACTUAL_DAYS": int(actual_days_in),
                        "ACTUAL_TRANSIT_DAYS": int(actual_days_in),
                    },
                )
                st.success(f"Delivery updated in Oracle (Trigger checked SLA automatically)! Output: {res}")
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")

    st.markdown("#### Recent Shipments")
    st.dataframe(shipments_df, use_container_width=True)


# ============================================================================
# PAGE 4: RISK & COMPLIANCE
# ============================================================================
elif st.session_state.active_page == "risk":
    render_back_bar("🛡️ Risk & Compliance Governance (`RISK_PKG`)")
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
                res = call_plsql_procedure(
                    "RISK_PKG",
                    ["DECIDE_RISK_REVIEW", "REVIEW_RISK_CASE", "PROCESS_RISK_REVIEW", "APPROVE_OVERRIDE"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ACTOR_USER_ID": int(current_user["user_id"]),
                        "REVIEW_ID": int(rev_id),
                        "DECISION": decision,
                        "REVIEW_STATUS": decision,
                        "NOTES": reason_note,
                        "DECISION_NOTES": reason_note,
                    },
                )
                st.success(f"Compliance decision recorded in Oracle & audited! Output: {res}")
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")


# ============================================================================
# PAGE 5: ADMIN & LIVE RULE CHANGE (DEMO PART 14)
# ============================================================================
elif st.session_state.active_page == "admin":
    render_back_bar("⚙️ Administration & Live Policy Rules (`POLICY_PKG` & `SECURITY_PKG` — Demo Part 14)")
    st.info(
        "**Live Rule Change Demo:** Select an active **Administrator** in the left sidebar, "
        "lower `MAX_DISCOUNT_PCT` from `25` to `15`, then switch to a **Merchant** in **Order Management** "
        "to verify Oracle immediately blocks a 20% discount and logs the change in `AUDIT_LOG`."
    )

    pol_df = run_query("SELECT * FROM policy_config ORDER BY policy_key")
    st.dataframe(pol_df, use_container_width=True)

    col_p1, col_p2 = st.columns(2)
    with col_p1:
        st.markdown("#### Modify Policy Threshold Live (`POLICY_PKG.UPDATE_THRESHOLD`)")
        pol_key = st.selectbox("Policy Key:", pol_df["policy_key"].tolist())
        curr_val = float(pol_df.loc[pol_df["policy_key"] == pol_key, "policy_value"].iloc[0])
        new_val = st.number_input("New Policy Value:", value=curr_val, step=1.0)
        if st.button("Update Policy Rule in Oracle", type="primary"):
            try:
                call_plsql_procedure(
                    "POLICY_PKG",
                    ["UPDATE_THRESHOLD", "UPDATE_POLICY", "SET_POLICY", "SET_POLICY_VALUE"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ACTOR_USER_ID": int(current_user["user_id"]),
                        "POLICY_KEY": pol_key,
                        "NEW_VALUE": float(new_val),
                        "POLICY_VALUE": float(new_val),
                    },
                )
                st.success(f"Rule '{pol_key}' updated to {new_val} in Oracle and logged in AUDIT_LOG!")
                st.rerun()
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")

    with col_p2:
        st.markdown("#### Toggle User Account Status (`SECURITY_PKG`)")
        target_u = st.selectbox(
            "Target User:",
            [f"{r.user_id} - {r.username} ({r.account_status})" for r in users_df.itertuples()],
        )
        new_status = st.selectbox("New Status:", ["ACTIVE", "INACTIVE"])
        if st.button("Update User Status via PL/SQL"):
            try:
                call_plsql_procedure(
                    "SECURITY_PKG",
                    ["SET_USER_STATUS", "UPDATE_USER_STATUS", "TOGGLE_USER_STATUS"],
                    {
                        "USER_ID": int(current_user["user_id"]),
                        "ACTOR_USER_ID": int(current_user["user_id"]),
                        "TARGET_USER_ID": int(target_u.split(" - ")[0]),
                        "NEW_STATUS": new_status,
                        "STATUS": new_status,
                        "ACCOUNT_STATUS": new_status,
                    },
                )
                st.success(f"User status updated to {new_status} and logged in AUDIT_LOG!")
                st.rerun()
            except Exception as exc:
                st.error(f"PL/SQL Blocked Action: {format_oracle_error(exc)}")


# ============================================================================
# PAGE 6: AUDIT HISTORY
# ============================================================================
elif st.session_state.active_page == "audit":
    render_back_bar("📜 Immutable Audit Trail (`AUDIT_LOG`)")
    if st.button("🔄 Refresh Audit Log", type="primary"):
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


# ============================================================================
# PAGE 7: ANALYTICS & FORECASTING
# ============================================================================
elif st.session_state.active_page == "analytics":
    render_back_bar("📊 Analytical Findings (Q1–Q4) & Next-Quarter Demand Forecast (Q5)")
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


# ============================================================================
# PAGE 8: ASK YOUR SYSTEM (CONTINUOUS MULTI-TURN AI Q&A)
# ============================================================================
elif st.session_state.active_page == "ai":
    render_back_bar("💬 Ask Your System — Read-Only Natural-Language AI Assistant")

    curr_sid = st.session_state.current_ai_session_id
    curr_session = st.session_state.ai_sessions[curr_sid]
    messages = curr_session["messages"]

    info_col, new_col, clear_col = st.columns([4.0, 1.1, 1.1])
    with info_col:
        st.caption(
            "Connected strictly to the 7 **WITH READ ONLY** Oracle views (`VW_AI_*`). "
            "Cannot modify database records and refuses to fabricate unavailable data."
        )
    with new_col:
        if st.button("＋ New Chat", key="ai_main_new_chat", use_container_width=True):
            create_new_ai_chat()
    with clear_col:
        if st.button("🗑️ Clear", key="ai_main_clear_chat", use_container_width=True):
            curr_session["messages"] = []
            st.rerun()

    with st.expander("💡 Sample Questions (Supported Analytics + Out-of-Scope Guardrail)", expanded=not bool(messages)):
        starter_qs = [
            "Which shipping mode has the highest late-delivery rate globally?",
            "Which shipping mode in the Africa market has the highest late-delivery rate?",
            "Which market has the highest fraud and cancellation rate?",
            "How do discount bands affect average profit?",
            "What are the predicted order volumes and late-delivery rates for the next quarter?",
            "What were the driver fuel costs and truck maintenance expenses in 2017?",
        ]
        s_cols = st.columns(2)
        for idx, sq in enumerate(starter_qs):
            with s_cols[idx % 2]:
                if st.button(sq, key=f"ai_sample_btn_{idx}", use_container_width=True):
                    st.session_state.pending_ai_prompt = sq
                    st.rerun()

    # Continuous multi-turn conversation window
    chat_box = st.container(height=420, border=True)
    with chat_box:
        with st.chat_message("assistant"):
            st.markdown(
                "Ask a question about **shipping SLA performance**, **Africa vs. global markets**, "
                "**discount & category profits**, **fraud & cancellations**, **country delay gaps**, "
                "**policy thresholds**, or **next-quarter forecasts**."
            )

        for msg in messages:
            with st.chat_message(msg["role"]):
                if msg["role"] == "user":
                    st.markdown(msg["content"])
                else:
                    if msg.get("status") == "ANSWERED":
                        st.markdown(msg["content"])
                    else:
                        st.warning(msg["content"])

                    with st.expander("Inspect Read-Only View & SQL Audit Trail"):
                        st.write(f"**Engine:** {msg['engine']}")
                        st.write(f"**Read-Only View Used:** `{msg['view_used']}`")
                        st.code(msg["sql"], language="sql")

    typed_q = st.chat_input(
        "Ask STFL-RMS a question in plain English...",
        key="stfl_ai_chat_input",
    )
    active_q = typed_q or st.session_state.pop("pending_ai_prompt", None)

    if active_q and active_q.strip():
        clean_q = active_q.strip()
        if not curr_session["messages"]:
            curr_session["title"] = clean_q[:32]
        curr_session["messages"].append({"role": "user", "content": clean_q})

        ai_res = answer_question(clean_q)
        curr_session["messages"].append(
            {
                "role": "assistant",
                "content": ai_res["answer"],
                "status": ai_res["status"],
                "engine": ai_res["engine"],
                "view_used": ai_res["view_used"],
                "sql": ai_res["sql"],
            }
        )
        st.rerun()
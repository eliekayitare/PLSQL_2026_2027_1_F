"""
CarbonWatch RW — Streamlit Web Application
INSY 8311: Database Development with PL/SQL

Board-style Python/Streamlit interface modeled after INTERFACE.html:
- Left sidebar with CarbonWatch branding, grouped role navigation, and user profile card.
- Public Home page with Rwanda next-year forecast chart, Biggest global CO2 emitters,
  East Africa CO2 per person, About & Business Rules, Who Uses It role board,
  and a floating pop-up Ask AI icon.
- Real APP_USERS login validated in Oracle PL/SQL (blocks INACTIVE accounts).
- Strictly role-filtered workspace (CITIZEN, ANALYST, ADMIN) including a 3-column
  Kanban board (Pending / Approved / Rejected) for Flagged Outliers and inline
  user activation toggles for Admins.
- Ollama AI ("Ask Your System") returning real natural-language answers from
  read-only Oracle views (never dumping raw SQL queries as the answer).
"""
import os
import html
import pandas as pd
import plotly.express as px
import plotly.graph_objects as go
import streamlit as st
import oracledb

import db
import ai_assistant

st.set_page_config(
    page_title="CarbonWatch RW | Rwanda & East Africa CO₂ Monitor",
    page_icon="🌍",
    layout="wide",
)

if "theme_mode" not in st.session_state:
    st.session_state.theme_mode = "White"

is_dark = st.session_state.theme_mode == "Dark"

# ---------------------------------------------------------
# Styling (matches INTERFACE.html board style + White/Dark theme)
# ---------------------------------------------------------
theme_vars = (
    """
    --cw-page: #0f1117;
    --cw-win: #1a1d26;
    --cw-bg: #232736;
    --cw-ink: #f3f4f6;
    --cw-mute: #9ca3af;
    --cw-line: #2e3345;
    --cw-acc: #8b78f0;
    --cw-blue: #52a2f7;
    --cw-yel: #f6cb0e;
    --cw-pink: #fc625b;
    --cw-teal: #4fd3a9;
    --cw-bad: #ff5c82;
    --cw-ok: #34d399;
    --cw-sh: 0 4px 16px rgba(0, 0, 0, 0.35);
    --cw-ans-bg: #221e3a;
    --cw-ans-bd: #5b47d6;
    --cw-pill-bg: #28224a;
    --cw-pill-ink: #c8bfff;
    --cw-ico-bg: #1e293b;
    """
    if is_dark
    else """
    --cw-page: #f4f4f7;
    --cw-win: #ffffff;
    --cw-bg: #f8f7fa;
    --cw-ink: #292d34;
    --cw-mute: #6b7280;
    --cw-line: #eeeff2;
    --cw-acc: #7c69e2;
    --cw-blue: #4293eb;
    --cw-yel: #f6cb0e;
    --cw-pink: #fc625b;
    --cw-teal: #4fd3a9;
    --cw-bad: #d92d5a;
    --cw-ok: #16866e;
    --cw-sh: 0 2px 10px rgba(30, 30, 60, 0.06);
    --cw-ans-bg: #f5f3ff;
    --cw-ans-bd: #d9cffc;
    --cw-pill-bg: #efeafd;
    --cw-pill-ink: #5b47d6;
    --cw-ico-bg: #e0f2fe;
    """
)

theme_overrides_css = (
    """
header[data-testid="stHeader"] {
    background-color: var(--cw-page) !important;
}
.stApp, .stApp p, .stApp li, .stApp label, .stApp h1, .stApp h2, .stApp h3, .stApp h4,
section[data-testid="stSidebar"] p, section[data-testid="stSidebar"] label,
section[data-testid="stSidebar"] span, [data-testid="stMetricValue"], [data-testid="stMetricLabel"] {
    color: var(--cw-ink) !important;
}
.stApp input, .stApp textarea,
.stApp [data-baseweb="input"] > div,
.stApp [data-baseweb="base-input"],
.stApp [data-baseweb="select"] > div {
    background-color: var(--cw-bg) !important;
    color: var(--cw-ink) !important;
    border-color: var(--cw-line) !important;
}
.stApp [data-baseweb="input"] button {
    background-color: transparent !important;
    color: var(--cw-ink) !important;
}
[data-testid="stExpander"],
[data-testid="stExpander"] summary {
    background-color: var(--cw-win) !important;
    color: var(--cw-ink) !important;
    border-color: var(--cw-line) !important;
}
[data-testid="stDialog"] > div > div {
    background-color: var(--cw-win) !important;
    color: var(--cw-ink) !important;
}
/* Secondary buttons (replaces dark/black background with blue + crisp white text) */
.stApp button[kind="secondary"],
.stApp button[kind="secondaryFormSubmit"],
.stApp button[data-testid="stBaseButton-secondary"],
.stApp button[data-testid="stBaseButton-secondaryFormSubmit"],
section[data-testid="stSidebar"] button[kind="secondary"],
section[data-testid="stSidebar"] button[data-testid="stBaseButton-secondary"] {
    background-color: #2563eb !important;
    color: #ffffff !important;
    border: 1px solid #1d4ed8 !important;
    font-weight: 600 !important;
}
.stApp button[kind="secondary"]:hover,
.stApp button[kind="secondaryFormSubmit"]:hover,
.stApp button[data-testid="stBaseButton-secondary"]:hover,
.stApp button[data-testid="stBaseButton-secondaryFormSubmit"]:hover,
section[data-testid="stSidebar"] button[kind="secondary"]:hover,
section[data-testid="stSidebar"] button[data-testid="stBaseButton-secondary"]:hover {
    background-color: #1d4ed8 !important;
    border-color: #1e40af !important;
    color: #ffffff !important;
}
/* Primary buttons (replaces default Streamlit red with purple + crisp white text) */
.stApp button[kind="primary"],
.stApp button[kind="primaryFormSubmit"],
.stApp button[data-testid="stBaseButton-primary"],
.stApp button[data-testid="stBaseButton-primaryFormSubmit"],
section[data-testid="stSidebar"] button[kind="primary"],
section[data-testid="stSidebar"] button[data-testid="stBaseButton-primary"] {
    background-color: #7c69e2 !important;
    color: #ffffff !important;
    border: 1px solid #6b57d6 !important;
    font-weight: 600 !important;
}
.stApp button[kind="primary"]:hover,
.stApp button[kind="primaryFormSubmit"]:hover,
.stApp button[data-testid="stBaseButton-primary"]:hover,
.stApp button[data-testid="stBaseButton-primaryFormSubmit"]:hover,
section[data-testid="stSidebar"] button[kind="primary"]:hover,
section[data-testid="stSidebar"] button[data-testid="stBaseButton-primary"]:hover {
    background-color: #6652d4 !important;
    border-color: #5844c7 !important;
    color: #ffffff !important;
}
/* Keep button labels crisp white across both themes */
.stApp button[kind="secondary"] *,
.stApp button[kind="secondaryFormSubmit"] *,
.stApp button[data-testid="stBaseButton-secondary"] *,
.stApp button[data-testid="stBaseButton-secondaryFormSubmit"] *,
.stApp button[kind="primary"] *,
.stApp button[kind="primaryFormSubmit"] *,
.stApp button[data-testid="stBaseButton-primary"] *,
.stApp button[data-testid="stBaseButton-primaryFormSubmit"] *,
section[data-testid="stSidebar"] button[kind="secondary"] *,
section[data-testid="stSidebar"] button[kind="primary"] *,
section[data-testid="stSidebar"] button[data-testid="stBaseButton-secondary"] *,
section[data-testid="stSidebar"] button[data-testid="stBaseButton-primary"] * {
    color: #ffffff !important;
}
"""
)

st.markdown(
    """
<style>
@import url('https://fonts.googleapis.com/css2?family=Figtree:wght@400;500;600;700&display=swap');

:root {
    __THEME_VARS__
}

html, body, [class*="css"] {
    font-family: 'Figtree', system-ui, -apple-system, sans-serif;
}

.stApp {
    background-color: var(--cw-page);
    color: var(--cw-ink);
}

__DARK_OVERRIDES__

/* Sidebar styling matching .side from INTERFACE.html */
section[data-testid="stSidebar"] {
    background-color: var(--cw-win);
    border-right: 1px solid var(--cw-line);
}

.cw-side-logo {
    font-weight: 700;
    font-size: 1.35rem;
    display: flex;
    align-items: center;
    gap: 10px;
    padding: 4px 4px 14px 4px;
    color: var(--cw-ink);
}

.cw-side-dot {
    width: 32px;
    height: 32px;
    border-radius: 50%;
    background: var(--cw-ico-bg);
    display: inline-grid;
    place-items: center;
    font-size: 1.35rem;
    line-height: 1;
    flex: none;
}

.cw-side-grp {
    color: var(--cw-mute);
    font-size: 0.78rem;
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: 0.04em;
    padding: 12px 4px 4px 4px;
}

.cw-me-card {
    display: flex;
    align-items: center;
    gap: 10px;
    padding: 12px 10px;
    margin-top: 8px;
    border-top: 1px solid var(--cw-line);
    background: var(--cw-bg);
    border-radius: 12px;
}

.cw-av {
    width: 36px;
    height: 36px;
    border-radius: 50%;
    background: linear-gradient(135deg, var(--cw-pink), var(--cw-acc));
    color: #fff;
    display: grid;
    place-items: center;
    font-weight: 700;
    flex: none;
}

.cw-me-card small {
    display: block;
    color: var(--cw-mute);
    font-size: 0.78rem;
}

/* Topbar matching .topbar from INTERFACE.html */
.cw-topbar {
    background: var(--cw-win);
    border: 1px solid var(--cw-line);
    border-radius: 18px;
    padding: 14px 22px;
    margin-bottom: 16px;
    box-shadow: var(--cw-sh);
    display: flex;
    align-items: center;
    justify-content: space-between;
    flex-wrap: wrap;
    gap: 12px;
}

.cw-brand {
    display: flex;
    align-items: center;
    gap: 12px;
}

.cw-ico {
    width: 42px;
    height: 42px;
    border-radius: 12px;
    background: var(--cw-ico-bg);
    display: grid;
    place-items: center;
    font-size: 1.25rem;
}

.cw-brand-title {
    font-size: 1.3rem;
    font-weight: 700;
    color: var(--cw-ink);
    margin: 0;
    line-height: 1.15;
}

.cw-brand-sub {
    font-size: 0.82rem;
    color: var(--cw-mute);
    margin: 2px 0 0 0;
}

.cw-role-pill {
    display: inline-block;
    padding: 5px 13px;
    border-radius: 999px;
    font-size: 0.84rem;
    font-weight: 700;
    background: var(--cw-pill-bg);
    color: var(--cw-pill-ink);
    border: 1px solid var(--cw-ans-bd);
}

/* Hero & stat chips */
.cw-hero {
    background: var(--cw-win);
    border: 1px solid var(--cw-line);
    border-radius: 20px;
    padding: 26px 28px;
    box-shadow: 0 6px 24px rgba(30, 30, 60, 0.06);
    margin-bottom: 18px;
}

.cw-hero h1 {
    font-size: clamp(1.75rem, 3.6vw, 2.55rem);
    font-weight: 700;
    line-height: 1.15;
    margin: 0 0 10px 0;
    color: var(--cw-ink);
    max-width: 22ch;
}

.cw-hero p {
    color: var(--cw-mute);
    font-size: 1.0rem;
    max-width: 68ch;
    margin: 0 0 16px 0;
}

.cw-chips {
    display: flex;
    gap: 12px;
    flex-wrap: wrap;
}

.cw-stat {
    background: var(--cw-bg);
    border: 1px solid var(--cw-line);
    border-radius: 14px;
    padding: 10px 16px;
    min-width: 150px;
}

.cw-stat b {
    display: block;
    font-size: 1.4rem;
    color: var(--cw-acc);
    line-height: 1.15;
}

.cw-stat span {
    font-size: 0.85rem;
    color: var(--cw-mute);
}

/* Cards with colored top border (.card.top3) */
.cw-card {
    background: var(--cw-win);
    border: 1px solid var(--cw-line);
    border-radius: 16px;
    padding: 18px 20px;
    box-shadow: var(--cw-sh);
    margin-bottom: 12px;
}

.cw-card h3 {
    font-size: 1.06rem;
    margin: 0 0 8px 0;
}

.cw-top-acc { border-top: 4px solid var(--cw-acc); }
.cw-top-blue { border-top: 4px solid var(--cw-blue); }
.cw-top-yel { border-top: 4px solid var(--cw-yel); }
.cw-top-pink { border-top: 4px solid var(--cw-pink); }
.cw-top-teal { border-top: 4px solid var(--cw-teal); }

/* Kanban Board columns & tickets (.colh, .cnt, .tk, .flag) */
.cw-colh {
    background: var(--cw-win);
    border-radius: 10px;
    padding: 10px 14px;
    margin-bottom: 10px;
    font-weight: 700;
    display: flex;
    gap: 8px;
    align-items: center;
    box-shadow: var(--cw-sh);
}

.cw-cnt {
    border: 1px solid var(--cw-line);
    border-radius: 99px;
    padding: 0 8px;
    font-size: 0.8rem;
    color: var(--cw-mute);
    font-weight: 600;
}

.cw-tk {
    background: var(--cw-win);
    border: 1px solid var(--cw-line);
    border-radius: 12px;
    padding: 12px 14px;
    margin-bottom: 8px;
    box-shadow: var(--cw-sh);
}

.cw-tk small {
    color: var(--cw-mute);
    display: block;
}

.cw-tk b {
    display: block;
    margin: 3px 0 4px 0;
    color: var(--cw-ink);
}

.cw-flag {
    display: inline-block;
    width: 14px;
    height: 10px;
    border-radius: 2px;
    background: var(--cw-pink);
    margin-right: 6px;
}

/* Status pills (.tag) */
.cw-tag {
    padding: 2px 10px;
    border-radius: 99px;
    font-size: 0.78rem;
    font-weight: 600;
    border: 1px solid;
    display: inline-block;
}
.cw-tag-p { color: #a56b00; border-color: var(--cw-yel); background: #fffbeb; }
.cw-tag-a { color: var(--cw-ok); border-color: var(--cw-teal); background: #ecfdf5; }
.cw-tag-r { color: var(--cw-bad); border-color: var(--cw-pink); background: #fff1f2; }

.cw-answer-box {
    background: var(--cw-ans-bg);
    border: 1px solid var(--cw-ans-bd);
    border-left: 5px solid var(--cw-acc);
    border-radius: 12px;
    padding: 14px 16px;
    margin: 10px 0;
    color: var(--cw-ink);
    line-height: 1.55;
}

.cw-footer {
    margin-top: 28px;
    background: var(--cw-win);
    border: 1px solid var(--cw-line);
    border-radius: 16px;
    padding: 16px 24px;
    color: var(--cw-mute);
    font-size: 0.88rem;
    display: flex;
    justify-content: space-between;
    align-items: center;
    flex-wrap: wrap;
    gap: 10px;
}

/* Floating Ask AI Pop-up Icon on Home Page */
.st-key-fab_ask_ai {
    position: fixed !important;
    bottom: 26px !important;
    right: 26px !important;
    z-index: 9999 !important;
    width: auto !important;
}

.st-key-fab_ask_ai button {
    background: linear-gradient(135deg, #7c69e2, #4293eb) !important;
    color: #ffffff !important;
    border: none !important;
    border-radius: 999px !important;
    padding: 14px 22px !important;
    font-weight: 700 !important;
    font-size: 0.98rem !important;
    box-shadow: 0 10px 26px rgba(124, 105, 226, 0.42) !important;
    transition: transform 0.15s ease, box-shadow 0.15s ease !important;
}

.st-key-fab_ask_ai button:hover {
    transform: translateY(-2px) scale(1.03) !important;
    box-shadow: 0 14px 32px rgba(124, 105, 226, 0.55) !important;
}
</style>
""".replace("__THEME_VARS__", theme_vars).replace("__DARK_OVERRIDES__", theme_overrides_css),
    unsafe_allow_html=True,
)

# ---------------------------------------------------------
# Session State & Role Navigation Config (from INTERFACE.html)
# ---------------------------------------------------------
if "page" not in st.session_state:
    st.session_state.page = "home"  # home | login | app
if "logged_in_user" not in st.session_state:
    st.session_state.logged_in_user = None
if "active_view" not in st.session_state:
    st.session_state.active_view = None
if "home_section" not in st.session_state:
    st.session_state.home_section = "overview"  # overview | about | roles
if "login_prefill_user" not in st.session_state:
    st.session_state.login_prefill_user = ""
if "login_prefill_pass" not in st.session_state:
    st.session_state.login_prefill_pass = ""
if "login_error" not in st.session_state:
    st.session_state.login_error = ""
if "ai_last_result" not in st.session_state:
    st.session_state.ai_last_result = None
if "ai_last_question" not in st.session_state:
    st.session_state.ai_last_question = ""

# Grouped navigation mirroring INTERFACE.html (M + GR)
ROLE_MENUS = {
    "CITIZEN": [
        ("Explore", "trends", "📊", "Country trends"),
        ("Explore", "predictions", "📈", "Predictions"),
        ("Explore", "alerts", "🚨", "Alerts"),
        ("Explore", "ask", "🤖", "Ask a question"),
    ],
    "ANALYST": [
        ("Explore", "trends", "📊", "Country trends"),
        ("Explore", "predictions", "📈", "Predictions (2 methods)"),
        ("Explore", "alerts", "🚨", "Alerts"),
        ("Explore", "ask", "🤖", "Ask a question"),
        ("Data", "cleaning", "🧹", "Load and clean data"),
        ("Data", "outliers", "🚩", "Flagged outliers"),
        ("Data", "limits", "🎚️", "Alert limit"),
    ],
    "ADMIN": [
        ("Admin", "users", "👥", "Manage users"),
        ("Admin", "audit", "🛡️", "Audit log"),
    ],
}

VIEW_TITLES = {
    "trends": ("📊", "Country trends"),
    "predictions": ("📈", "Next-year predictions"),
    "alerts": ("🚨", "Spike alerts"),
    "ask": ("🤖", "Ask a question"),
    "cleaning": ("🧹", "Load and clean data"),
    "outliers": ("🚩", "Flagged outliers"),
    "limits": ("🎚️", "Alert limit"),
    "users": ("👥", "Manage users"),
    "audit": ("🛡️", "Audit log"),
}

DEMO_PASSWORD = os.getenv("APP_DEMO_PASSWORD", "demo")

# ---------------------------------------------------------
# Sidebar: Branding, Theme Toggle, Role Menu, User Card, & DB Settings
# ---------------------------------------------------------
st.sidebar.markdown(
    '<div class="cw-side-logo"><span class="cw-side-dot">🌍</span>CarbonWatch</div>',
    unsafe_allow_html=True,
)

st.sidebar.radio(
    "🎨 Theme",
    options=["White", "Dark"],
    format_func=lambda m: "☀️ White mode" if m == "White" else "🌙 Dark mode",
    horizontal=True,
    key="theme_mode",
)

with st.sidebar.expander("⚙️ Database & Ollama Settings", expanded=False):
    cfg_host = st.text_input("Oracle Host", value=db.get_db_config()["host"])
    cfg_port = st.number_input("Oracle Port", value=db.get_db_config()["port"], step=1)
    cfg_service = st.text_input("Service Name", value=db.get_db_config()["service"])
    cfg_user = st.text_input("Oracle Schema User", value=db.get_db_config()["user"])
    cfg_pass = st.text_input("Oracle Password", value=db.get_db_config()["password"], type="password")
    cfg_ollama_url = st.text_input("Ollama URL", value=ai_assistant.get_ollama_config()[0])
    cfg_ollama_model = st.text_input("Ollama Model", value=ai_assistant.get_ollama_config()[1])

db_overrides = {
    "host": cfg_host,
    "port": int(cfg_port),
    "service": cfg_service,
    "user": cfg_user,
    "password": cfg_pass,
}

ok_conn, conn_msg = db.test_connection(db_overrides)
if ok_conn:
    st.sidebar.success(conn_msg)
else:
    st.sidebar.warning(f"Oracle offline: {conn_msg}")

user = st.session_state.logged_in_user
if user:
    # Re-validate active status & role on every refresh so Admin changes take effect immediately
    prof_vals, prof_err = db.call_proc_with_out(
        "pkg_carbonwatch.get_user_profile",
        in_args=[user["username"]],
        out_types=[oracledb.NUMBER, oracledb.STRING, oracledb.STRING, oracledb.STRING],
        overrides=db_overrides,
    )
    if prof_err:
        st.session_state.logged_in_user = None
        st.session_state.page = "login"
        st.session_state.login_error = prof_err
        st.rerun()
    else:
        user["user_id"] = prof_vals[0]
        user["full_name"] = prof_vals[1]
        user["role"] = prof_vals[2]
        user["status"] = prof_vals[3]

    allowed_items = ROLE_MENUS.get(user["role"], ROLE_MENUS["CITIZEN"])
    allowed_keys = [k for _, k, _, _ in allowed_items]
    if st.session_state.active_view not in allowed_keys:
        st.session_state.active_view = allowed_keys[0]

    current_grp = None
    for grp, key, icon, label in allowed_items:
        if grp != current_grp:
            current_grp = grp
            st.sidebar.markdown(f'<div class="cw-side-grp">{grp}</div>', unsafe_allow_html=True)
        is_active = st.session_state.page == "app" and st.session_state.active_view == key
        if st.sidebar.button(
            f"{icon} {label}",
            key=f"side_nav_{key}",
            use_container_width=True,
            type="primary" if is_active else "secondary",
        ):
            st.session_state.page = "app"
            st.session_state.active_view = key
            st.rerun()

    st.sidebar.markdown('<div class="cw-side-grp">Portal</div>', unsafe_allow_html=True)
    if st.sidebar.button("🏠 Public Home", key="side_public_home", use_container_width=True):
        st.session_state.page = "home"
        st.session_state.home_section = "overview"
        st.rerun()

    initials = html.escape(user["full_name"][:1].upper() if user["full_name"] else "U")
    st.sidebar.markdown(
        f"""
        <div class="cw-me-card">
            <div class="cw-av">{initials}</div>
            <div>
                <strong>{html.escape(user['full_name'])}</strong>
                <small>{html.escape(user['role'].title())} · {html.escape(user['username'])}</small>
            </div>
        </div>
        """,
        unsafe_allow_html=True,
    )
    if st.sidebar.button("Log out", key="side_logout", use_container_width=True):
        st.session_state.logged_in_user = None
        st.session_state.active_view = None
        st.session_state.page = "home"
        st.rerun()
else:
    st.sidebar.markdown('<div class="cw-side-grp">Explore</div>', unsafe_allow_html=True)
    if st.sidebar.button(
        "🏠 Home",
        key="side_home",
        use_container_width=True,
        type="primary" if st.session_state.page == "home" and st.session_state.home_section == "overview" else "secondary",
    ):
        st.session_state.page = "home"
        st.session_state.home_section = "overview"
        st.rerun()
    if st.sidebar.button(
        "📘 About",
        key="side_about",
        use_container_width=True,
        type="primary" if st.session_state.page == "home" and st.session_state.home_section == "about" else "secondary",
    ):
        st.session_state.page = "home"
        st.session_state.home_section = "about"
        st.rerun()
    if st.sidebar.button(
        "👥 Who uses it",
        key="side_roles",
        use_container_width=True,
        type="primary" if st.session_state.page == "home" and st.session_state.home_section == "roles" else "secondary",
    ):
        st.session_state.page = "home"
        st.session_state.home_section = "roles"
        st.rerun()
    if st.sidebar.button(
        "🔑 Log in",
        key="side_login",
        use_container_width=True,
        type="primary" if st.session_state.page == "login" else "secondary",
    ):
        st.session_state.page = "login"
        st.session_state.login_error = ""
        st.rerun()


# ---------------------------------------------------------
# Ask AI Reusable Renderer & Pop-up Dialog
# ---------------------------------------------------------
def render_ask_ai_panel(compact: bool = False):
    ollama_ok, ollama_models = ai_assistant.check_ollama_health(cfg_ollama_url)
    if ollama_ok:
        st.caption(
            f"Ollama connected ({cfg_ollama_url} · models: {', '.join(ollama_models) or cfg_ollama_model}). "
            "Answers come strictly from CarbonWatch RW read-only Oracle views."
        )
    else:
        st.warning(
            f"Ollama is not reachable at `{cfg_ollama_url}`. Start it with `ollama serve` "
            f"and ensure `{cfg_ollama_model}` is pulled (`ollama pull {cfg_ollama_model}`)."
        )

    if not ok_conn:
        st.info("Connect to Oracle Database (`XEPDB1`) so AI questions can query live data.")

    st.markdown("**Quick questions:**")
    q_cols = st.columns(3)
    preset_q = None
    if q_cols[0].button("Highest EA CO₂/capita?", key=f"q1_{compact}", use_container_width=True):
        preset_q = "Which East African country had the highest CO2 per capita in 2025?"
    if q_cols[1].button("Rwanda CO₂ 2015–2025?", key=f"q2_{compact}", use_container_width=True):
        preset_q = "Show Rwanda CO2 emissions and CO2 per capita from 2015 to 2025."
    if q_cols[2].button("2026 EA predictions?", key=f"q3_{compact}", use_container_width=True):
        preset_q = "What are the 2026 predicted CO2 per capita values and chosen methods in V_PREDICTIONS_SUMMARY?"

    input_key = f"ai_input_{compact}"
    if input_key not in st.session_state:
        st.session_state[input_key] = st.session_state.ai_last_question

    if preset_q:
        st.session_state.ai_last_question = preset_q
        st.session_state[input_key] = preset_q

    user_q = st.text_input(
        "Ask a question in plain English:",
        placeholder="e.g. Which countries had CO2 spike alerts above 20%?",
        key=input_key,
    )

    if st.button("Ask", type="primary", key=f"ai_submit_{compact}"):
        if not user_q.strip():
            st.warning("Please type a question first.")
        elif not ok_conn:
            st.error("Oracle Database is currently disconnected.")
        else:
            st.session_state.ai_last_question = user_q.strip()
            with st.spinner("Thinking and reading verified Oracle views..."):
                st.session_state.ai_last_result = ai_assistant.ask_system(
                    user_q.strip(),
                    ollama_url=cfg_ollama_url,
                    model=cfg_ollama_model,
                    db_overrides=db_overrides,
                )

    result = st.session_state.ai_last_result
    if result:
        if result.get("error"):
            st.error(result["error"])
        if result.get("answer"):
            safe_ans = html.escape(result["answer"]).replace("\n", "<br>")
            st.markdown(
                f"<div class='cw-answer-box'><strong>Answer:</strong><br>{safe_ans}</div>",
                unsafe_allow_html=True,
            )
        if result.get("df") is not None and not result["df"].empty:
            with st.expander("View supporting records from Oracle", expanded=False):
                st.dataframe(result["df"], use_container_width=True)


@st.dialog("🤖 Ask CarbonWatch AI", width="large")
def open_ask_ai_popup():
    render_ask_ai_panel(compact=True)


# ---------------------------------------------------------
# Topbar & Footer Helpers (matching INTERFACE.html)
# ---------------------------------------------------------
def render_topbar():
    active_user = st.session_state.logged_in_user
    if st.session_state.page == "home":
        icon, title, subtitle = "🌍", "CarbonWatch RW", "Rwanda & East Africa CO₂ and Energy Monitor · Oracle PL/SQL"
        right_pill = (
            f"<span class='cw-role-pill'>{html.escape(active_user['role'].title())} signed in</span>"
            if active_user
            else "<span class='cw-role-pill'>Public Portal</span>"
        )
    elif st.session_state.page == "login":
        icon, title, subtitle = "🌍", "Log in", "Sign in with your APP_USERS account"
        right_pill = "<span class='cw-role-pill'>Oracle RBAC</span>"
    else:
        view = st.session_state.active_view
        view_icon, view_title = VIEW_TITLES.get(view, ("📊", "Workspace"))
        icon = "🌍"
        title = f"{view_icon} {view_title}"
        role_label = active_user["role"].title() if active_user else "User"
        subtitle = f"Signed in as {active_user['full_name']} ({active_user['username']})"
        right_pill = f"<span class='cw-role-pill'>{html.escape(role_label)} view</span>"

    c_bar, c_act = st.columns([5, 1.4])
    with c_bar:
        st.markdown(
            f"""
            <div class="cw-topbar">
                <div class="cw-brand">
                    <div class="cw-ico">{icon}</div>
                    <div>
                        <div class="cw-brand-title">{html.escape(title)}</div>
                        <div class="cw-brand-sub">{html.escape(subtitle)}</div>
                    </div>
                </div>
                <div>{right_pill}</div>
            </div>
            """,
            unsafe_allow_html=True,
        )
    with c_act:
        if st.session_state.page == "home":
            if active_user:
                if st.button("📂 My Workspace", key="top_ws_btn", type="primary", use_container_width=True):
                    st.session_state.page = "app"
                    st.rerun()
            else:
                if st.button("🔑 Log in", key="top_login_btn", type="primary", use_container_width=True):
                    st.session_state.page = "login"
                    st.session_state.login_error = ""
                    st.rerun()
        elif st.session_state.page == "login":
            if st.button("← Back", key="top_back_btn", use_container_width=True):
                st.session_state.page = "home"
                st.rerun()
        else:
            if st.button("💬 Ask AI", key="top_ai_btn", use_container_width=True):
                open_ask_ai_popup()


def render_footer():
    st.markdown(
        """
        <div class="cw-footer">
            <span><strong>🌍 CarbonWatch RW</strong> · INSY 8311 Database Development with PL/SQL (AUCA)</span>
            <span>Data: Our World in Data (CC BY) · Read-Only Views + Ollama AI</span>
        </div>
        """,
        unsafe_allow_html=True,
    )


# ---------------------------------------------------------
# Chart Builders matching INTERFACE.html visuals
# ---------------------------------------------------------
def plot_chart(fig):
    """Apply White or Dark theme styling to any Plotly chart and render it."""
    bg = "#1a1d26" if is_dark else "#ffffff"
    ink = "#f3f4f6" if is_dark else "#292d34"
    grid = "#2e3345" if is_dark else "#eeeff2"
    fig.update_layout(
        template="plotly_dark" if is_dark else "plotly_white",
        paper_bgcolor=bg,
        plot_bgcolor=bg,
        font=dict(color=ink),
    )
    fig.update_xaxes(gridcolor=grid, color=ink)
    fig.update_yaxes(gridcolor=grid, color=ink)
    st.plotly_chart(fig, use_container_width=True)


def build_rwanda_forecast_figure(hist_df=None, pred_df=None):
    """Build Rwanda next-year chart: solid purple line + yellow dashed linear + blue dotted avg growth."""
    valid_hist = pd.DataFrame()
    if hist_df is not None and not hist_df.empty:
        valid_hist = hist_df.dropna(subset=["data_year", "co2_per_capita"]).sort_values("data_year").tail(6)

    if not valid_hist.empty:
        years = valid_hist["data_year"].astype(int).tolist()
        vals = valid_hist["co2_per_capita"].astype(float).tolist()
    else:
        years = [2020, 2021, 2022, 2023, 2024, 2025]
        vals = [0.09, 0.10, 0.11, 0.11, 0.12, 0.12]

    last_yr = years[-1]
    last_val = vals[-1]
    target_yr = last_yr + 1
    lin_val = 0.135
    avg_val = 0.126

    if pred_df is not None and not pred_df.empty:
        rwa_p = pred_df[pred_df["iso_code"] == "RWA"]
        if not rwa_p.empty:
            target_yr = int(rwa_p["target_year"].iloc[0])
            lin_rows = rwa_p[rwa_p["method_name"] == "LINEAR_TREND"]
            avg_rows = rwa_p[rwa_p["method_name"] == "AVG_GROWTH"]
            if not lin_rows.empty:
                lin_val = float(lin_rows["predicted_value"].iloc[0])
            if not avg_rows.empty:
                avg_val = float(avg_rows["predicted_value"].iloc[0])

    fig = go.Figure()
    fig.add_trace(
        go.Scatter(
            x=years,
            y=vals,
            mode="lines+markers",
            name="Historical",
            line=dict(color="#7c69e2", width=3),
            marker=dict(size=6, color="#7c69e2"),
        )
    )
    fig.add_trace(
        go.Scatter(
            x=[last_yr, target_yr],
            y=[last_val, lin_val],
            mode="lines+markers",
            name="Linear trend",
            line=dict(color="#f6cb0e", width=3, dash="dash"),
            marker=dict(size=8, color="#f6cb0e"),
        )
    )
    fig.add_trace(
        go.Scatter(
            x=[last_yr, target_yr],
            y=[last_val, avg_val],
            mode="lines+markers",
            name="Avg growth",
            line=dict(color="#4293eb", width=3, dash="dot"),
            marker=dict(size=8, color="#4293eb"),
        )
    )
    fig.update_layout(
        height=265,
        margin=dict(l=10, r=10, t=12, b=10),
        plot_bgcolor="#ffffff",
        paper_bgcolor="#ffffff",
        legend=dict(orientation="h", yanchor="bottom", y=1.02, xanchor="left", x=0),
        xaxis=dict(dtick=1, showgrid=False),
        yaxis=dict(title="t / person", gridcolor="#eeeff2"),
    )
    return fig


def build_horizontal_bar(df, x_col, y_col, unit_suffix=""):
    colors = ["#7c69e2", "#4293eb", "#4fd3a9", "#f6cb0e", "#fc625b"]
    clean_df = df.dropna(subset=[x_col, y_col]).copy()
    clean_df[x_col] = pd.to_numeric(clean_df[x_col], errors="coerce")
    clean_df = clean_df.dropna(subset=[x_col])
    plot_df = clean_df.iloc[::-1].reset_index(drop=True)
    bar_colors = [colors[i % len(colors)] for i in range(len(clean_df))][::-1]
    fig = go.Figure(
        go.Bar(
            x=plot_df[x_col],
            y=plot_df[y_col],
            orientation="h",
            marker=dict(color=bar_colors, cornerradius=6),
            text=[f"{v:.3g}{unit_suffix}" for v in plot_df[x_col]],
            textposition="outside",
        )
    )
    max_x = float(plot_df[x_col].max()) if not plot_df.empty else 1.0
    fig.update_layout(
        height=265,
        margin=dict(l=10, r=42, t=10, b=10),
        plot_bgcolor="#ffffff",
        paper_bgcolor="#ffffff",
        xaxis=dict(range=[0, max_x * 1.22], showgrid=True, gridcolor="#eeeff2"),
        yaxis=dict(showgrid=False),
    )
    return fig


EA_COUNTRY_CENTROIDS = {
    "KEN": {"name": "Kenya", "lat": 0.4, "lon": 37.9, "pos": "middle center"},
    "TZA": {"name": "Tanzania", "lat": -6.3, "lon": 34.9, "pos": "middle center"},
    "UGA": {"name": "Uganda", "lat": 1.4, "lon": 32.4, "pos": "middle center"},
    "RWA": {"name": "Rwanda", "lat": -1.94, "lon": 29.87, "pos": "top left"},
    "BDI": {"name": "Burundi", "lat": -3.37, "lon": 29.92, "pos": "bottom left"},
    "COD": {"name": "DR Congo", "lat": -2.8, "lon": 26.5, "pos": "middle center"},
    "SSD": {"name": "South Sudan", "lat": 6.5, "lon": 31.3, "pos": "middle center"},
}

FALLBACK_EA_PREDICTIONS = pd.DataFrame(
    [
        {"iso_code": "KEN", "country_name": "Kenya", "target_year": 2026, "method_name": "LINEAR_TREND", "predicted_value": 0.4050, "test_error": 0.0120, "is_chosen": "Y"},
        {"iso_code": "KEN", "country_name": "Kenya", "target_year": 2026, "method_name": "AVG_GROWTH", "predicted_value": 0.3980, "test_error": 0.0180, "is_chosen": "N"},
        {"iso_code": "TZA", "country_name": "Tanzania", "target_year": 2026, "method_name": "LINEAR_TREND", "predicted_value": 0.2280, "test_error": 0.0085, "is_chosen": "Y"},
        {"iso_code": "TZA", "country_name": "Tanzania", "target_year": 2026, "method_name": "AVG_GROWTH", "predicted_value": 0.2210, "test_error": 0.0110, "is_chosen": "N"},
        {"iso_code": "UGA", "country_name": "Uganda", "target_year": 2026, "method_name": "LINEAR_TREND", "predicted_value": 0.1420, "test_error": 0.0062, "is_chosen": "Y"},
        {"iso_code": "UGA", "country_name": "Uganda", "target_year": 2026, "method_name": "AVG_GROWTH", "predicted_value": 0.1390, "test_error": 0.0091, "is_chosen": "N"},
        {"iso_code": "RWA", "country_name": "Rwanda", "target_year": 2026, "method_name": "LINEAR_TREND", "predicted_value": 0.1350, "test_error": 0.0048, "is_chosen": "Y"},
        {"iso_code": "RWA", "country_name": "Rwanda", "target_year": 2026, "method_name": "AVG_GROWTH", "predicted_value": 0.1260, "test_error": 0.0074, "is_chosen": "N"},
        {"iso_code": "BDI", "country_name": "Burundi", "target_year": 2026, "method_name": "AVG_GROWTH", "predicted_value": 0.0520, "test_error": 0.0031, "is_chosen": "Y"},
        {"iso_code": "BDI", "country_name": "Burundi", "target_year": 2026, "method_name": "LINEAR_TREND", "predicted_value": 0.0550, "test_error": 0.0044, "is_chosen": "N"},
    ]
)


def _prepare_ea_prediction_map_df(pred_df: pd.DataFrame, method_choice: str = "CHOSEN") -> pd.DataFrame:
    """Filter East Africa predictions to one row per country and rank from greater to lower."""
    if pred_df is None or pred_df.empty:
        return pd.DataFrame()

    df = pred_df.copy()
    df.columns = [str(c).lower() for c in df.columns]
    if "iso_code" not in df.columns or "predicted_value" not in df.columns:
        return pd.DataFrame()

    df["iso_code"] = df["iso_code"].astype(str).str.upper().str.strip()
    df = df[df["iso_code"].isin(EA_COUNTRY_CENTROIDS.keys())].copy()
    if df.empty:
        return pd.DataFrame()

    df["predicted_value"] = pd.to_numeric(df["predicted_value"], errors="coerce")
    df = df.dropna(subset=["predicted_value"])
    if df.empty:
        return pd.DataFrame()

    if "test_error" in df.columns:
        df["test_error"] = pd.to_numeric(df["test_error"], errors="coerce").fillna(0.0)
    else:
        df["test_error"] = 0.0

    if "country_name" not in df.columns:
        df["country_name"] = df["iso_code"].map(lambda c: EA_COUNTRY_CENTROIDS[c]["name"])

    if "target_year" in df.columns:
        df["target_year"] = pd.to_numeric(df["target_year"], errors="coerce").fillna(2026).astype(int)
        latest_target = int(df["target_year"].max())
        df = df[df["target_year"] == latest_target].copy()
    else:
        df["target_year"] = 2026

    if method_choice in ("LINEAR_TREND", "AVG_GROWTH") and "method_name" in df.columns:
        filtered = df[df["method_name"] == method_choice].copy()
        if not filtered.empty:
            df = filtered
    elif "is_chosen" in df.columns:
        chosen = df[df["is_chosen"].astype(str).str.upper() == "Y"].copy()
        if not chosen.empty:
            df = chosen

    # Keep one row per country (lowest test_error if multiple remain)
    df = (
        df.sort_values(["iso_code", "test_error", "predicted_value"])
        .drop_duplicates(subset=["iso_code"], keep="first")
        .sort_values("predicted_value", ascending=False)
        .reset_index(drop=True)
    )
    df["rank"] = range(1, len(df) + 1)
    return df


def build_ea_prediction_map_figure(map_df: pd.DataFrame) -> go.Figure:
    """Build an East Africa choropleth map colored from lower (green) to greater (red) predicted CO2."""
    bg = "#1a1d26" if is_dark else "#ffffff"
    land_col = "#232736" if is_dark else "#f1f5f9"
    ocean_col = "#131926" if is_dark else "#e6f4fe"
    lake_col = "#17253a" if is_dark else "#cfeafe"
    border_col = "#374151" if is_dark else "#cbd5e1"
    poly_line = "#111827" if is_dark else "#ffffff"
    txt_col = "#f9fafb" if is_dark else "#111827"

    fig = go.Figure()

    z_min = float(map_df["predicted_value"].min())
    z_max = float(map_df["predicted_value"].max())
    if z_max <= z_min:
        z_max = z_min + 0.01

    custom_data = list(
        zip(
            map_df["country_name"],
            map_df["target_year"],
            map_df.get("method_name", pd.Series(["CHOSEN"] * len(map_df))),
            map_df["test_error"],
            map_df["rank"],
        )
    )

    fig.add_trace(
        go.Choropleth(
            locations=map_df["iso_code"],
            locationmode="ISO-3",
            z=map_df["predicted_value"],
            zmin=z_min,
            zmax=z_max,
            colorscale=[
                [0.0, "#16a34a"],
                [0.35, "#4fd3a9"],
                [0.68, "#f6cb0e"],
                [1.0, "#dc2626"],
            ],
            marker_line_color=poly_line,
            marker_line_width=1.8,
            colorbar=dict(
                title=dict(text="Predicted<br>t CO₂/person", font=dict(size=11)),
                thickness=14,
                len=0.78,
                x=1.01,
            ),
            customdata=custom_data,
            hovertemplate=(
                "<b>%{customdata[0]} (%{location})</b><br>"
                "Rank: #%{customdata[4]}<br>"
                "Target Year: %{customdata[1]}<br>"
                "Method: %{customdata[2]}<br>"
                "Predicted CO₂/Capita: <b>%{z:.4f} t</b><br>"
                "5-Yr MAE Error: %{customdata[3]:.5f}<extra></extra>"
            ),
            showscale=True,
        )
    )

    lats, lons, labels, pos_list = [], [], [], []
    for _, row in map_df.iterrows():
        iso = row["iso_code"]
        meta = EA_COUNTRY_CENTROIDS.get(iso)
        if meta:
            lats.append(meta["lat"])
            lons.append(meta["lon"])
            labels.append(f"{iso}<br>{row['predicted_value']:.3f}t")
            pos_list.append(meta["pos"])

    fig.add_trace(
        go.Scattergeo(
            lat=lats,
            lon=lons,
            mode="markers+text",
            text=labels,
            textposition=pos_list,
            textfont=dict(size=10.5, color=txt_col, family="Figtree, Segoe UI, sans-serif"),
            marker=dict(size=7, color="#111827" if not is_dark else "#ffffff", line=dict(width=1.5, color="#ffffff" if not is_dark else "#111827")),
            hoverinfo="skip",
            showlegend=False,
        )
    )

    fig.update_geos(
        scope="africa",
        projection_type="natural earth",
        lataxis_range=[-12.5, 5.6],
        lonaxis_range=[27.2, 42.6],
        showcountries=True,
        countrycolor=border_col,
        countrywidth=1.0,
        showland=True,
        landcolor=land_col,
        showocean=True,
        oceancolor=ocean_col,
        showlakes=True,
        lakecolor=lake_col,
        showcoastlines=True,
        coastlinecolor=border_col,
        bgcolor=bg,
    )
    fig.update_layout(
        height=430,
        margin=dict(l=4, r=4, t=8, b=4),
        paper_bgcolor=bg,
        plot_bgcolor=bg,
    )
    return fig


def render_east_africa_prediction_map(pred_df: pd.DataFrame, key_prefix: str, is_preview: bool = False):
    """Render the color-coded East Africa carbon prediction map + greater/lower ranking."""
    st.markdown(
        '<div class="cw-card cw-top-acc">'
        '<h3>East Africa Carbon Prediction Map (Greater vs. Lower)</h3>'
        '<p style="color:var(--cw-mute);margin-bottom:0;">'
        'Countries are shaded by next-year predicted CO₂ per capita: '
        '<strong style="color:#dc2626;">Red = Greater</strong>, '
        '<strong style="color:#d97706;">Yellow = Moderate</strong>, '
        '<strong style="color:#16a34a;">Green = Lower</strong>.'
        '</p></div>',
        unsafe_allow_html=True,
    )

    source_df = pred_df if (pred_df is not None and not pred_df.empty) else FALLBACK_EA_PREDICTIONS
    using_fallback = pred_df is None or pred_df.empty

    method_options = {
        "CHOSEN": "Chosen Best Method (Lowest MAE)",
        "LINEAR_TREND": "LINEAR_TREND",
        "AVG_GROWTH": "AVG_GROWTH",
    }
    selected_method = st.radio(
        "Prediction method shown on map:",
        options=list(method_options.keys()),
        format_func=lambda k: method_options[k],
        horizontal=True,
        key=f"{key_prefix}_ea_pred_map_method",
    )

    map_df = _prepare_ea_prediction_map_df(source_df, method_choice=selected_method)
    if map_df.empty:
        st.info("No East Africa predictions available yet. Run PL/SQL predictions to populate the map.")
        return

    if is_preview or using_fallback:
        st.caption("Showing sample preview predictions until Oracle `PREDICTIONS` data is loaded.")

    top_row = map_df.iloc[0]
    low_row = map_df.iloc[-1]
    rwa_rows = map_df[map_df["iso_code"] == "RWA"]
    target_yr = int(top_row["target_year"])

    m1, m2, m3 = st.columns(3)
    m1.metric(
        f"🔴 Greater Predicted ({target_yr})",
        f"{top_row['country_name']}",
        f"{top_row['predicted_value']:.4f} t/person",
        delta_color="inverse",
    )
    m2.metric(
        f"🟢 Lower Predicted ({target_yr})",
        f"{low_row['country_name']}",
        f"{low_row['predicted_value']:.4f} t/person",
        delta_color="normal",
    )
    if not rwa_rows.empty:
        rwa_row = rwa_rows.iloc[0]
        m3.metric(
            f"🟣 Rwanda Rank (#{int(rwa_row['rank'])} of {len(map_df)})",
            f"{rwa_row['predicted_value']:.4f} t/person",
            f"{rwa_row.get('method_name', 'CHOSEN')}",
            delta_color="off",
        )

    col_map, col_rank = st.columns([1.65, 1])
    with col_map:
        plot_chart(build_ea_prediction_map_figure(map_df))

    with col_rank:
        st.markdown(f"**Ranking ({target_yr} Predicted CO₂ / Capita)**")
        n_rows = len(map_df)
        for idx, row in map_df.iterrows():
            rank_num = int(row["rank"])
            if idx == 0:
                badge_cls, badge_txt = "cw-tag-r", "Greater"
            elif idx == n_rows - 1:
                badge_cls, badge_txt = "cw-tag-a", "Lower"
            else:
                badge_cls, badge_txt = "cw-tag-p", "Moderate"
            cname = html.escape(str(row["country_name"]))
            iso = html.escape(str(row["iso_code"]))
            meth = html.escape(str(row.get("method_name", "")))
            val = float(row["predicted_value"])
            err = float(row["test_error"])
            st.markdown(
                f"""
                <div class="cw-tk" style="margin-bottom:8px;padding:10px 12px;">
                    <div style="display:flex;justify-content:space-between;align-items:center;">
                        <b>#{rank_num} {cname} ({iso})</b>
                        <span class="cw-tag {badge_cls}">{badge_txt}</span>
                    </div>
                    <small>Predicted: <strong>{val:.4f} t/person</strong> · {meth} (MAE {err:.5f})</small>
                </div>
                """,
                unsafe_allow_html=True,
            )


# ---------------------------------------------------------
# Workspace View Renderers (Role-Filtered)
# ---------------------------------------------------------
def view_country_trends(viewer_username: str):
    ea_df, ea_err = db.call_refcursor_proc(
        "pkg_carbonwatch.get_east_africa_summary",
        leading_args=[viewer_username],
        overrides=db_overrides,
    )
    if ea_err:
        st.error(ea_err)
        return
    if ea_df.empty:
        st.info("No validated East Africa data found yet. An Analyst or Admin must run cleaning first.")
        return

    latest_yr = int(ea_df["data_year"].max())
    ea_latest = ea_df[ea_df["data_year"] == latest_yr].sort_values("co2_per_capita", ascending=False)
    rwa_df = ea_df[ea_df["iso_code"] == "RWA"].sort_values("data_year")

    pred_df, _ = db.call_refcursor_proc(
        "pkg_carbonwatch.get_predictions",
        leading_args=[viewer_username],
        overrides=db_overrides,
    )

    c1, c2, c3, c4 = st.columns(4)
    if not rwa_df.empty:
        rwa_last = rwa_df.iloc[-1]
        c1.metric(f"Rwanda CO₂ ({int(rwa_last['data_year'])})", f"{rwa_last['co2']:.2f} Mt")
        c2.metric("Rwanda Per Capita", f"{rwa_last['co2_per_capita']:.4f} t/person")
    if not ea_latest.empty:
        top_pc = ea_latest.iloc[0]
        c3.metric(f"Highest EA Per Capita ({latest_yr})", f"{top_pc['country_name']}", f"{top_pc['co2_per_capita']:.4f} t")
    c4.metric("East African Rows Loaded", f"{len(ea_df):,}")

    col_top1, col_top2 = st.columns(2)
    with col_top1:
        st.markdown(f'<div class="cw-card cw-top-blue"><h3>CO₂ per person, latest year ({latest_yr})</h3></div>', unsafe_allow_html=True)
        ea_bar = ea_latest.head(5)[["country_name", "co2_per_capita"]].dropna()
        plot_chart(build_horizontal_bar(ea_bar, "co2_per_capita", "country_name"))

    with col_top2:
        st.markdown('<div class="cw-card cw-top-acc"><h3>Rwanda forecast (historical + next year)</h3></div>', unsafe_allow_html=True)
        plot_chart(build_rwanda_forecast_figure(rwa_df, pred_df))

    render_east_africa_prediction_map(pred_df, key_prefix="trends", is_preview=(pred_df is None or pred_df.empty))

    if st.session_state.logged_in_user and st.session_state.logged_in_user["role"] == "CITIZEN":
        with st.expander("Rule check: Can a Citizen load or modify data?"):
            st.caption("Citizens have read-only access. Running a data load triggers Oracle RBAC exception `-20002`.")
            if st.button("Test Citizen RBAC Block", key="test_citizen_rbac"):
                _, test_err = db.call_proc_with_out(
                    "pkg_carbonwatch.run_cleaning_load",
                    in_args=[viewer_username],
                    out_types=[oracledb.NUMBER] * 5,
                    overrides=db_overrides,
                )
                if test_err:
                    st.error(test_err)

    col_q2, col_q3 = st.columns(2)
    with col_q2:
        st.markdown('<div class="cw-card cw-top-teal"><h3>Rwanda annual CO₂ emissions (1950–2025)</h3></div>', unsafe_allow_html=True)
        fig_q2 = px.area(
            rwa_df, x="data_year", y="co2",
            labels={"data_year": "Year", "co2": "CO₂ (Million Tonnes)"},
        )
        fig_q2.update_traces(line_color="#7c69e2")
        plot_chart(fig_q2)

    with col_q3:
        st.markdown(f'<div class="cw-card cw-top-yel"><h3>Oil vs. Gas vs. Cement CO₂ ({latest_yr})</h3></div>', unsafe_allow_html=True)
        fuel_latest = ea_latest[["country_name", "oil_co2", "gas_co2", "cement_co2"]].fillna(0)
        fuel_melted = fuel_latest.melt(
            id_vars="country_name", value_vars=["oil_co2", "gas_co2", "cement_co2"],
            var_name="Source", value_name="CO2_Mt",
        )
        fig_q3 = px.bar(
            fuel_melted, x="country_name", y="CO2_Mt", color="Source", barmode="group",
            labels={"country_name": "Country", "CO2_Mt": "CO₂ (Million Tonnes)"},
        )
        plot_chart(fig_q3)

    al_df, al_err = db.call_refcursor_proc(
        "pkg_carbonwatch.get_alerts",
        leading_args=[viewer_username, "Y"],
        overrides=db_overrides,
    )
    if not al_err and not al_df.empty:
        st.markdown('<div class="cw-card cw-top-pink"><h3>East Africa CO₂ per-capita spike alerts over time</h3></div>', unsafe_allow_html=True)
        fig_q5 = px.scatter(
            al_df, x="data_year", y="change_percent", color="country_name",
            size="change_percent", hover_data=["previous_value", "current_value", "limit_used"],
            labels={"data_year": "Year", "change_percent": "YoY Change (%)"},
        )
        plot_chart(fig_q5)


def view_predictions(viewer_username: str, can_run: bool):
    st.markdown(
        """
        <div class="cw-card cw-top-acc">
            <h3>Next-Year CO₂ Per-Capita Prediction (2 Methods Compared)</h3>
            <p>Compares <strong>LINEAR_TREND</strong> (OLS regression) against <strong>AVG_GROWTH</strong>
            over the last 5 historical years. The method with the lowest <code>test_error</code> (MAE) is chosen (<code>is_chosen = 'Y'</code>).</p>
        </div>
        """,
        unsafe_allow_html=True,
    )

    if can_run:
        col_btn, col_yr = st.columns([2, 1])
        target_yr_input = col_yr.number_input("Target Year (0 = auto latest+1)", min_value=0, max_value=2100, value=0)
        if col_btn.button("Run / Refresh PL/SQL Predictions", type="primary"):
            yr_arg = None if target_yr_input == 0 else int(target_yr_input)
            ok_p, err_p = db.call_proc("pkg_carbonwatch.run_predictions", [viewer_username, yr_arg], db_overrides)
            if ok_p:
                st.success("Predictions recalculated in Oracle PL/SQL!")
            else:
                st.error(err_p)

    pred_df, pred_err = db.call_refcursor_proc(
        "pkg_carbonwatch.get_predictions",
        leading_args=[viewer_username],
        overrides=db_overrides,
    )
    if pred_err:
        st.error(pred_err)
    elif pred_df.empty:
        st.info("No predictions generated yet.")
    else:
        render_east_africa_prediction_map(pred_df, key_prefix="pred_tab")
        st.dataframe(pred_df, use_container_width=True)
        c_left, c_right = st.columns(2)
        with c_left:
            fig_pred = px.bar(
                pred_df, x="country_name", y="predicted_value", color="method_name",
                barmode="group", text_auto=".4f", title="Predicted Next-Year CO₂ per Capita",
                labels={"country_name": "Country", "predicted_value": "Predicted CO₂ / Capita (t)"},
            )
            plot_chart(fig_pred)
        with c_right:
            fig_err = px.bar(
                pred_df, x="country_name", y="test_error", color="method_name",
                barmode="group", text_auto=".5f", title="5-Year Backtest Error (MAE — Lower is Better)",
                labels={"country_name": "Country", "test_error": "Mean Absolute Error"},
            )
            plot_chart(fig_err)


def view_alerts_readonly(viewer_username: str):
    limit_val = 20.0
    try:
        lim_df = db.fetch_df(
            "SELECT setting_value FROM settings WHERE setting_name = 'ALERT_LIMIT_PERCENT'",
            overrides=db_overrides,
        )
        if not lim_df.empty:
            limit_val = float(lim_df["setting_value"].iloc[0])
    except Exception:
        pass

    st.caption(f"Raised automatically when CO₂ per person rises more than {limit_val:g}% in one year.")
    ea_only = st.checkbox("Show East Africa alerts only", value=True)
    alerts_df, alerts_err = db.call_refcursor_proc(
        "pkg_carbonwatch.get_alerts",
        leading_args=[viewer_username, "Y" if ea_only else "N"],
        overrides=db_overrides,
    )
    if alerts_err:
        st.error(alerts_err)
    else:
        st.markdown(f"**Alerts Recorded ({len(alerts_df)}):**")
        st.dataframe(alerts_df.head(100), use_container_width=True)


def view_outliers_kanban(viewer_username: str, is_analyst: bool):
    """3-column Kanban board (Pending / Approved / Rejected) matching INTERFACE.html."""
    st.caption("Outliers above OUTLIER_LIMIT_PER_CAPITA are held as PENDING until reviewed. Each decision is audited in AUDIT_LOG.")
    decision_note = st.text_input(
        "Review note (saved to AUDIT_LOG on Approve / Reject):",
        value="Verified against historical energy data.",
        key="kanban_decision_note",
    )

    try:
        out_df = db.fetch_df(
            """
            SELECT f.flag_id, c.country_name, d.iso_code, d.data_year,
                   ROUND(f.co2_per_capita, 2) AS co2_per_capita,
                   f.limit_used, f.review_status, f.decision_note, f.flagged_at
            FROM outlier_flags f
            JOIN country_yearly_data d ON d.data_id = f.data_id
            JOIN countries c ON c.iso_code = d.iso_code
            ORDER BY CASE f.review_status WHEN 'PENDING' THEN 0 ELSE 1 END, f.flag_id DESC
            """,
            overrides=db_overrides,
        )
    except Exception as exc:
        out_df = pd.DataFrame()
        st.error(db.format_oracle_error(exc))

    cols_meta = [
        ("PENDING", "Pending", "#f6cb0e"),
        ("APPROVED", "Approved", "#4fd3a9"),
        ("REJECTED", "Rejected", "#fc625b"),
    ]
    k1, k2, k3 = st.columns(3)
    for col_widget, (status_key, status_label, accent) in zip([k1, k2, k3], cols_meta):
        with col_widget:
            subset = out_df[out_df["review_status"] == status_key] if not out_df.empty else pd.DataFrame()
            st.markdown(
                f'<div class="cw-colh" style="border-top:4px solid {accent};">{status_label}'
                f'<span class="cw-cnt">{len(subset)}</span></div>',
                unsafe_allow_html=True,
            )
            if subset.empty:
                st.caption("Nothing here.")
            else:
                for _, row in subset.head(12).iterrows():
                    fid = int(row["flag_id"])
                    cname = html.escape(str(row["country_name"]))
                    yr = int(row["data_year"])
                    val = row["co2_per_capita"]
                    lim = row["limit_used"]
                    note = html.escape(str(row["decision_note"] or ""))
                    st.markdown(
                        f"""
                        <div class="cw-tk">
                            <small>Flag #{fid} · Limit &gt; {lim} · Year {yr}</small>
                            <b><span class="cw-flag"></span>{cname}</b>
                            <small>{val} t CO₂ per person</small>
                            {f'<small>Note: {note}</small>' if note and status_key != 'PENDING' else ''}
                        </div>
                        """,
                        unsafe_allow_html=True,
                    )
                    if status_key == "PENDING":
                        b_app, b_rej = st.columns(2)
                        if b_app.button("Approve", key=f"app_{fid}", type="primary", use_container_width=True):
                            ok_r, err_r = db.call_proc(
                                "pkg_carbonwatch.review_outlier",
                                [viewer_username, fid, "APPROVED", decision_note],
                                db_overrides,
                            )
                            if ok_r:
                                st.success(f"Flag #{fid} approved.")
                                st.rerun()
                            else:
                                st.error(err_r)
                        if b_rej.button("Reject", key=f"rej_{fid}", use_container_width=True):
                            ok_r, err_r = db.call_proc(
                                "pkg_carbonwatch.review_outlier",
                                [viewer_username, fid, "REJECTED", decision_note],
                                db_overrides,
                            )
                            if ok_r:
                                st.success(f"Flag #{fid} rejected.")
                                st.rerun()
                            else:
                                st.error(err_r)
                if len(subset) > 12:
                    st.caption(f"Showing top 12 of {len(subset)} {status_label.lower()} records.")

    if is_analyst:
        st.divider()
        st.markdown("#### Add Emission Record (Triggers Check Outlier & Spike Alert Rules)")
        with st.form("add_emission_form"):
            r1, r2, r3, r4, r5 = st.columns(5)
            in_iso = r1.text_input("ISO Code", value="RWA").upper()
            in_yr = r2.number_input("Year", value=2026, step=1)
            in_co2 = r3.number_input("Total CO2 (Mt)", value=2.8, step=0.1, format="%.4f")
            in_pc = r4.number_input("CO2/Capita (0=auto)", value=0.0, step=0.01, format="%.4f")
            in_pop = r5.number_input("Population", value=14600000.0, step=10000.0)
            if st.form_submit_button("Insert via PL/SQL", type="primary"):
                pc_arg = None if in_pc == 0.0 else float(in_pc)
                pop_arg = None if in_pop <= 0 else float(in_pop)
                ok_a, err_a = db.call_proc(
                    "pkg_carbonwatch.add_emission",
                    [viewer_username, in_iso, int(in_yr), float(in_co2), pc_arg, pop_arg],
                    db_overrides,
                )
                if ok_a:
                    st.success(f"Inserted {in_iso} ({int(in_yr)}) — triggers checked outlier & spike alert rules!")
                    st.rerun()
                else:
                    st.error(err_a)


def view_alert_limit(viewer_username: str, can_edit: bool):
    """Alert limit card matching INTERFACE.html 'Alert limit' view."""
    try:
        cur_settings = db.fetch_df(
            "SELECT setting_name, setting_value, description, updated_at FROM settings",
            overrides=db_overrides,
        )
    except Exception as exc:
        cur_settings = pd.DataFrame()
        st.error(db.format_oracle_error(exc))

    cur_alert = 20.0
    if not cur_settings.empty:
        match = cur_settings[cur_settings["setting_name"] == "ALERT_LIMIT_PERCENT"]
        if not match.empty:
            cur_alert = float(match["setting_value"].iloc[0])

    st.markdown(
        f"""
        <div class="cw-card cw-top-yel">
            <h3>Alert when yearly rise is above (%)</h3>
            <p>Current threshold in Oracle <code>SETTINGS</code>: <strong>{cur_alert:g}%</strong>.
            Any year-over-year CO₂ per-capita jump above this percentage triggers an automatic alert.</p>
        </div>
        """,
        unsafe_allow_html=True,
    )

    if can_edit:
        with st.form("analyst_limit_note"):
            set_name = st.selectbox("Setting", ["ALERT_LIMIT_PERCENT", "OUTLIER_LIMIT_PER_CAPITA"])
            set_val = st.number_input("New Value (> 0)", value=cur_alert, step=5.0)
            if st.form_submit_button("Save limit", type="primary"):
                ok_s, err_s = db.call_proc(
                    "pkg_carbonwatch.update_setting",
                    [viewer_username, set_name, float(set_val)],
                    db_overrides,
                )
                if ok_s:
                    st.success("Limit saved and logged in AUDIT_LOG.")
                    st.rerun()
                else:
                    st.error(err_s)
    else:
        st.info("Per `pkg_security` PL/SQL rules, only an `ADMIN` user can modify `SETTINGS` thresholds. Sign in as `LECTURER` (Admin) to change limits.")

    if not cur_settings.empty:
        st.dataframe(cur_settings, use_container_width=True)


def view_cleaning_and_quality(viewer_username: str):
    st.markdown('<div class="cw-card cw-top-teal"><h3>Load and Clean Data (PL/SQL Bulk Pipeline)</h3><p>Loads rows from <code>STG_OWID_CO2</code> into <code>COUNTRIES</code>, <code>REGIONS</code>, and yearly emission tables while preserving every rejected row with its reason.</p></div>', unsafe_allow_html=True)

    if st.button("Run load", type="primary"):
        res, err_c = db.call_proc_with_out(
            "pkg_carbonwatch.run_cleaning_load",
            in_args=[viewer_username],
            out_types=[oracledb.NUMBER, oracledb.NUMBER, oracledb.NUMBER, oracledb.NUMBER, oracledb.NUMBER],
            overrides=db_overrides,
        )
        if err_c:
            st.error(err_c)
        else:
            st.success(
                f"Load finished. +{int(res[0]):,} country rows, +{int(res[1]):,} region rows, "
                f"+{int(res[2]):,} rejected saved with reasons, +{int(res[3]):,} outliers, +{int(res[4]):,} alerts."
            )

    try:
        dq_df = db.fetch_df("SELECT * FROM v_data_quality_summary", overrides=db_overrides)
        staging_cnt = int(dq_df.loc[dq_df["category"] == "STAGING_RAW", "row_count"].sum())
        region_cnt = int(dq_df.loc[dq_df["category"] == "CLEAN_REGIONS", "row_count"].sum())
        rej_cnt = int(dq_df.loc[dq_df["category"] == "REJECTED_ROWS", "row_count"].sum())
        out_cnt = int(dq_df.loc[dq_df["category"] == "OUTLIER_FLAGS", "row_count"].sum())

        st.markdown(
            f"""
            <div class="cw-chips" style="margin:12px 0 18px 0;">
                <div class="cw-stat"><b>{staging_cnt:,}</b><span>in staging</span></div>
                <div class="cw-stat"><b>{region_cnt:,}</b><span>regions</span></div>
                <div class="cw-stat"><b>{rej_cnt:,}</b><span>rejected</span></div>
                <div class="cw-stat"><b>{out_cnt:,}</b><span>outliers</span></div>
            </div>
            """,
            unsafe_allow_html=True,
        )

        rej_sample = db.fetch_df(
            """
            SELECT reject_id, source_country, source_iso_code, source_year,
                   source_co2, reason_code, reject_reason, rejected_at
            FROM rejected_rows
            ORDER BY reject_id DESC
            FETCH FIRST 50 ROWS ONLY
            """,
            overrides=db_overrides,
        )
        col_dq1, col_dq2 = st.columns(2)
        with col_dq1:
            st.markdown("**Database Row Summary (`V_DATA_QUALITY_SUMMARY`)**")
            st.dataframe(dq_df, use_container_width=True)
        with col_dq2:
            rej_only = dq_df[dq_df["category"] == "REJECTED_ROWS"]
            if not rej_only.empty:
                fig_rej = px.pie(
                    rej_only, names="reason_or_status", values="row_count",
                    title="Rejected Rows by Reason Code",
                )
                plot_chart(fig_rej)
        st.markdown("**Sample Rejected Rows (Preserved with Reason)**")
        st.dataframe(rej_sample, use_container_width=True)
    except Exception as exc:
        st.error(db.format_oracle_error(exc))


def view_admin_users(viewer_username: str):
    """Manage users with create card + inline Switch on/off buttons matching INTERFACE.html."""
    try:
        users_df = db.fetch_df(
            """
            SELECT u.user_id, u.db_username, u.full_name, r.role_name, u.account_status, u.created_at
            FROM app_users u
            JOIN roles r ON r.role_id = u.role_id
            ORDER BY u.user_id
            """,
            overrides=db_overrides,
        )
        user_choices = users_df["db_username"].tolist() if not users_df.empty else ["CITIZEN_ALINE"]
    except Exception as exc:
        users_df = pd.DataFrame()
        user_choices = ["CITIZEN_ALINE", "ANALYST_RWA", "LECTURER", "INACTIVE_TEST"]
        st.error(db.format_oracle_error(exc))

    c_new, c_role = st.columns([1.4, 1])
    with c_new:
        with st.form("create_user_form"):
            st.markdown("**Create User**")
            f1, f2, f3 = st.columns(3)
            nu_name = f1.text_input("User name", value="CITIZEN_NEW")
            nu_full = f2.text_input("Full name", value="New Citizen User")
            nu_role = f3.selectbox("Role", ["CITIZEN", "ANALYST", "ADMIN"])
            if st.form_submit_button("Create user", type="primary"):
                ok_u, err_u = db.call_proc(
                    "pkg_carbonwatch.create_app_user",
                    [viewer_username, nu_name, nu_full, nu_role],
                    db_overrides,
                )
                if ok_u:
                    st.success(f"User {nu_name} created!")
                    st.rerun()
                else:
                    st.error(err_u)

    with c_role:
        with st.form("role_form"):
            st.markdown("**Change Role**")
            r1, r2 = st.columns(2)
            tgt_user = r1.selectbox("User", options=user_choices)
            new_role = r2.selectbox("New Role", ["CITIZEN", "ANALYST", "ADMIN"])
            if st.form_submit_button("Update role", type="primary"):
                ok_rc, err_rc = db.call_proc(
                    "pkg_carbonwatch.change_user_role",
                    [viewer_username, tgt_user, new_role],
                    db_overrides,
                )
                if ok_rc:
                    st.success(f"Updated {tgt_user} to {new_role} (logged in AUDIT_LOG).")
                    st.rerun()
                else:
                    st.error(err_rc)

    st.markdown("**Registered Users (`APP_USERS`)**")
    if not users_df.empty:
        h1, h2, h3, h4, h5 = st.columns([1.5, 2, 1.1, 1.1, 1.3])
        h1.markdown("**User**")
        h2.markdown("**Name**")
        h3.markdown("**Role**")
        h4.markdown("**Active**")
        h5.markdown("**Action**")
        for _, urow in users_df.iterrows():
            uname = str(urow["db_username"])
            is_active = str(urow["account_status"]).upper() == "ACTIVE"
            c1, c2, c3, c4, c5 = st.columns([1.5, 2, 1.1, 1.1, 1.3])
            c1.write(f"`{uname}`")
            c2.write(str(urow["full_name"]))
            c3.write(str(urow["role_name"]).title())
            c4.markdown(
                f'<span class="cw-tag {"cw-tag-a" if is_active else "cw-tag-r"}">{"Yes" if is_active else "No"}</span>',
                unsafe_allow_html=True,
            )
            btn_label = "Switch off" if is_active else "Switch on"
            next_status = "INACTIVE" if is_active else "ACTIVE"
            if c5.button(btn_label, key=f"toggle_user_{uname}", use_container_width=True):
                ok_st, err_st = db.call_proc(
                    "pkg_carbonwatch.set_user_status",
                    [viewer_username, uname, next_status],
                    db_overrides,
                )
                if ok_st:
                    st.success(f"Set {uname} to {next_status}.")
                    st.rerun()
                else:
                    st.error(err_st)


def view_admin_audit_and_settings(viewer_username: str):
    st.markdown(
        '<div class="cw-card cw-top-acc"><h3>Audit Log (Who, What, When — Read Only)</h3>'
        '<p>Tracks every user creation, status switch, role change, setting update, and blocked deletion.</p></div>',
        unsafe_allow_html=True,
    )
    audit_df, audit_err = db.call_refcursor_proc(
        "pkg_carbonwatch.get_audit_log",
        leading_args=[viewer_username, 100],
        overrides=db_overrides,
    )
    if audit_err:
        st.error(audit_err)
    else:
        st.dataframe(audit_df, use_container_width=True)


# ---------------------------------------------------------
# Page 1: Public Index / Home Page (matches INTERFACE.html)
# ---------------------------------------------------------
def render_home_page():
    stats = {"raw": "56,269", "empty_pct": "46%", "regions": "7,963"}
    rwa_hist_df = None
    pred_df = None
    ea_preview = pd.DataFrame(
        {
            "country_name": ["Kenya", "Tanzania", "Uganda", "Rwanda", "Burundi"],
            "co2_per_capita": [0.35, 0.20, 0.13, 0.12, 0.05],
        }
    )
    world_preview = pd.DataFrame(
        {
            "country_name": ["China", "United States", "India", "Russia", "Japan"],
            "co2_gt": [12.3, 4.9, 3.0, 1.7, 1.0],
        }
    )

    if ok_conn:
        try:
            dq = db.fetch_df("SELECT * FROM v_data_quality_summary", overrides=db_overrides)
            raw_r = dq.loc[dq["category"] == "STAGING_RAW", "row_count"].sum()
            reg_r = dq.loc[dq["category"] == "CLEAN_REGIONS", "row_count"].sum()
            if raw_r > 0:
                stats["raw"] = f"{int(raw_r):,}"
            if reg_r > 0:
                stats["regions"] = f"{int(reg_r):,}"

            ea_live = db.fetch_df(
                """
                SELECT country_name, ROUND(co2_per_capita, 4) AS co2_per_capita
                FROM v_countries_latest
                WHERE is_east_africa = 'Y' AND co2_per_capita IS NOT NULL
                ORDER BY co2_per_capita DESC
                FETCH FIRST 5 ROWS ONLY
                """,
                overrides=db_overrides,
            )
            if not ea_live.empty:
                ea_preview = ea_live

            world_live = db.fetch_df(
                """
                SELECT country_name, ROUND(co2 / 1000, 2) AS co2_gt
                FROM v_countries_latest
                WHERE co2 IS NOT NULL
                ORDER BY co2 DESC
                FETCH FIRST 5 ROWS ONLY
                """,
                overrides=db_overrides,
            )
            if not world_live.empty:
                world_preview = world_live

            rwa_hist_df = db.fetch_df(
                "SELECT data_year, co2_per_capita FROM v_rwanda_trend ORDER BY data_year",
                overrides=db_overrides,
            )
            pred_df = db.fetch_df(
                """
                SELECT iso_code, country_name, target_year, method_name,
                       predicted_value, test_error, is_chosen
                FROM v_predictions_summary
                """,
                overrides=db_overrides,
            )
        except Exception:
            pass

    section = st.session_state.home_section

    if section == "overview":
        st.markdown(
            f"""
            <div class="cw-hero">
                <h1>Rwanda’s CO₂ story, clean and compared.</h1>
                <p>
                    CarbonWatch RW loads a messy global emissions file, cleans it in Oracle PL/SQL,
                    keeps every rejected row with its reason, and answers questions about Rwanda and its neighbours.
                </p>
                <div class="cw-chips">
                    <div class="cw-stat"><b>{stats['raw']}</b><span>rows in the file</span></div>
                    <div class="cw-stat"><b>{stats['empty_pct']}</b><span>CO₂ values empty</span></div>
                    <div class="cw-stat"><b>{stats['regions']}</b><span>region rows kept apart</span></div>
                </div>
            </div>
            """,
            unsafe_allow_html=True,
        )

        # Row 1: Rwanda next year + Biggest CO2 emitters (from INTERFACE.html)
        col_r1_l, col_r1_r = st.columns(2)
        with col_r1_l:
            st.markdown('<div class="cw-card cw-top-acc"><h3>Rwanda next year</h3></div>', unsafe_allow_html=True)
            plot_chart(build_rwanda_forecast_figure(rwa_hist_df, pred_df))
            st.caption("Solid purple: known data. Yellow dashes: straight-line trend. Blue dots: average growth. The method with the smaller 5-year error is kept.")

        with col_r1_r:
            st.markdown('<div class="cw-card cw-top-blue"><h3>Biggest CO₂ emitters</h3></div>', unsafe_allow_html=True)
            plot_chart(build_horizontal_bar(world_preview, "co2_gt", "country_name", " Gt"))
            st.caption("Total CO₂ in billion tonnes (Gt).")

        # Row 2: East Africa CO2 per person + About (from INTERFACE.html)
        col_r2_l, col_r2_r = st.columns(2)
        with col_r2_l:
            st.markdown('<div class="cw-card cw-top-yel"><h3>East Africa, CO₂ per person</h3></div>', unsafe_allow_html=True)
            plot_chart(build_horizontal_bar(ea_preview, "co2_per_capita", "country_name"))
            st.caption("Tonnes per person (latest valid year).")

        with col_r2_r:
            st.markdown(
                """
                <div class="cw-card cw-top-pink">
                    <h3>About</h3>
                    <p>
                        The public file has 79 columns, blank values and whole regions mixed with countries.
                        A PL/SQL package cleans it into 12 normalized tables, triggers guard it,
                        and a local Ollama model answers questions strictly from 8 read-only views.
                    </p>
                    <p style="color:var(--cw-mute);font-size:0.88rem;margin-top:10px;">
                        Data: Our World in Data, CC BY.
                    </p>
                </div>
                """,
                unsafe_allow_html=True,
            )

        render_east_africa_prediction_map(pred_df, key_prefix="home", is_preview=(not ok_conn or pred_df is None or pred_df.empty))

    if section == "about":
        st.markdown("### About the System & Enforced Business Rules")
        a1, a2 = st.columns(2)
        with a1:
            st.markdown(
                """
                <div class="cw-card cw-top-pink">
                    <h3>Architecture (Oracle PL/SQL + Ollama)</h3>
                    <ul>
                        <li><strong>External &amp; Staging Load:</strong> Reads <code>owid_co2.csv</code> into 12 normalized tables via <code>BULK COLLECT</code> &amp; <code>FORALL</code>.</li>
                        <li><strong>Triggers &amp; Security:</strong> Auto-audit log, spike alert creation, delete blocking (<code>ORA-20008</code>), and outlier flagging.</li>
                        <li><strong>Read-Only AI:</strong> Local Ollama queries strictly 8 <code>WITH READ ONLY</code> views (<code>V_*</code>) and answers in plain English.</li>
                    </ul>
                </div>
                """,
                unsafe_allow_html=True,
            )
        with a2:
            st.markdown(
                """
                <div class="cw-card cw-top-teal">
                    <h3>6 Enforced Business Rules</h3>
                    <ol>
                        <li>Regions (no 3-letter ISO) stored separately from countries.</li>
                        <li>Missing, negative, or duplicate CO₂ rows rejected with reason.</li>
                        <li>CO₂/person above limit held as <code>PENDING</code> until Analyst approves.</li>
                        <li>Only <code>ACTIVE</code> users can act; every procedure checks role first.</li>
                        <li>YoY CO₂/person rise above limit (%) triggers automatic alerts.</li>
                        <li>Loaded data cannot be deleted; every change is logged in <code>AUDIT_LOG</code>.</li>
                    </ol>
                </div>
                """,
                unsafe_allow_html=True,
            )

    if section in ("overview", "roles"):
        st.markdown("### Who uses it")
        r1, r2, r3 = st.columns(3)
        with r1:
            st.markdown(
                """
                <div class="cw-colh" style="border-top:4px solid #7c69e2;">Citizen</div>
                <div class="cw-tk">
                    <b>Look, don’t touch</b>
                    <small>Can look at country trends, alerts and answers. Cannot change anything.</small>
                </div>
                """,
                unsafe_allow_html=True,
            )
        with r2:
            st.markdown(
                """
                <div class="cw-colh" style="border-top:4px solid #4293eb;">Analyst</div>
                <div class="cw-tk">
                    <b>Clean and decide</b>
                    <small>Loads and cleans the data, approves or rejects flagged rows, sets the alert limit and runs reports.</small>
                </div>
                """,
                unsafe_allow_html=True,
            )
        with r3:
            st.markdown(
                """
                <div class="cw-colh" style="border-top:4px solid #f6cb0e;">Admin</div>
                <div class="cw-tk">
                    <b>Keep it safe</b>
                    <small>Creates users, switches them on or off, gives them roles and reads the audit log.</small>
                </div>
                """,
                unsafe_allow_html=True,
            )

    # Floating pop-up Ask AI icon fixed on the bottom-right of the Home page
    if st.button("💬 Ask AI", key="fab_ask_ai", help="Open Ask CarbonWatch AI"):
        open_ask_ai_popup()


# ---------------------------------------------------------
# Page 2: Login Page (matches INTERFACE.html)
# ---------------------------------------------------------
def render_login_page():
    _, mid, _ = st.columns([1, 1.5, 1])
    with mid:
        st.markdown(
            '<div class="cw-card cw-top-acc"><h3>Log in</h3>'
            '<p style="color:var(--cw-mute);">Your menu shows only what your role can do.</p></div>',
            unsafe_allow_html=True,
        )

        if st.session_state.login_error:
            st.error(st.session_state.login_error)

        st.markdown("**Prototype shortcuts** *(password: `demo`)*:")
        qb1, qb2, qb3, qb4 = st.columns(4)
        if qb1.button("Citizen", use_container_width=True):
            st.session_state.login_prefill_user = "CITIZEN_ALINE"
            st.session_state.login_prefill_pass = DEMO_PASSWORD
            st.session_state.login_error = ""
            st.rerun()
        if qb2.button("Analyst", use_container_width=True):
            st.session_state.login_prefill_user = "ANALYST_RWA"
            st.session_state.login_prefill_pass = DEMO_PASSWORD
            st.session_state.login_error = ""
            st.rerun()
        if qb3.button("Admin", use_container_width=True):
            st.session_state.login_prefill_user = "LECTURER"
            st.session_state.login_prefill_pass = DEMO_PASSWORD
            st.session_state.login_error = ""
            st.rerun()
        if qb4.button("Inactive", use_container_width=True):
            st.session_state.login_prefill_user = "INACTIVE_TEST"
            st.session_state.login_prefill_pass = DEMO_PASSWORD
            st.session_state.login_error = ""
            st.rerun()

        with st.form("login_form"):
            in_user = st.text_input(
                "User name",
                value=st.session_state.login_prefill_user,
                placeholder="e.g. CITIZEN_ALINE, ANALYST_RWA, LECTURER",
            )
            in_pass = st.text_input(
                "Password",
                value=st.session_state.login_prefill_pass,
                type="password",
                placeholder="demo",
            )
            c_sub, c_back = st.columns(2)
            submitted = c_sub.form_submit_button("Log in", type="primary", use_container_width=True)
            cancelled = c_back.form_submit_button("Back", use_container_width=True)

        if cancelled:
            st.session_state.page = "home"
            st.session_state.login_error = ""
            st.rerun()

        if submitted:
            uname = in_user.strip().upper()
            if not uname or not in_pass:
                st.session_state.login_error = "Please enter both username and password."
                st.rerun()
            elif in_pass != DEMO_PASSWORD:
                st.session_state.login_error = "Wrong user name or password. Check both and try again."
                st.rerun()
            elif not ok_conn:
                st.session_state.login_error = (
                    f"Cannot connect to Oracle Database ({conn_msg}). "
                    "Check Database Settings in the left sidebar."
                )
                st.rerun()
            else:
                prof_vals, prof_err = db.call_proc_with_out(
                    "pkg_carbonwatch.get_user_profile",
                    in_args=[uname],
                    out_types=[oracledb.NUMBER, oracledb.STRING, oracledb.STRING, oracledb.STRING],
                    overrides=db_overrides,
                )
                if prof_err:
                    st.session_state.login_error = prof_err
                    st.rerun()
                else:
                    role = prof_vals[2]
                    st.session_state.logged_in_user = {
                        "user_id": prof_vals[0],
                        "username": uname,
                        "full_name": prof_vals[1],
                        "role": role,
                        "status": prof_vals[3],
                    }
                    first_view = ROLE_MENUS.get(role, ROLE_MENUS["CITIZEN"])[0][1]
                    st.session_state.active_view = first_view
                    st.session_state.login_error = ""
                    st.session_state.page = "app"
                    st.rerun()


# ---------------------------------------------------------
# Page 3: Role-Filtered Workspace
# ---------------------------------------------------------
def render_app_workspace():
    active_user = st.session_state.logged_in_user
    if not active_user:
        st.session_state.page = "login"
        st.rerun()
        return

    if not ok_conn:
        st.error(
            "Cannot connect to Oracle Database. Make sure Oracle XE (`XEPDB1`) is running "
            "and your settings in the sidebar are correct."
        )
        return

    uname = active_user["username"]
    role = active_user["role"]
    view = st.session_state.active_view

    if view == "trends":
        view_country_trends(uname)
    elif view == "predictions":
        view_predictions(uname, can_run=(role in ("ANALYST", "ADMIN")))
    elif view == "alerts":
        view_alerts_readonly(uname)
    elif view == "outliers":
        view_outliers_kanban(uname, is_analyst=(role == "ANALYST"))
    elif view == "limits":
        view_alert_limit(uname, can_edit=(role in ("ANALYST", "ADMIN")))
    elif view == "cleaning":
        view_cleaning_and_quality(uname)
    elif view == "users":
        view_admin_users(uname)
    elif view == "audit":
        view_admin_audit_and_settings(uname)
    elif view == "ask":
        st.markdown('<div class="cw-card cw-top-acc"><h3>Ask Your System (Ollama AI — Read-Only Views)</h3></div>', unsafe_allow_html=True)
        render_ask_ai_panel(compact=False)


# ---------------------------------------------------------
# Main Router
# ---------------------------------------------------------
render_topbar()

if st.session_state.page == "home":
    render_home_page()
elif st.session_state.page == "login":
    render_login_page()
else:
    render_app_workspace()

render_footer()

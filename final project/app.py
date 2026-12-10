"""
EV Charge Watch - web application

    .\\.venv\\Scripts\\python.exe -m pip install streamlit pandas duckdb oracledb
    .\\.venv\\Scripts\\python.exe -m streamlit run app.py

Started from the project folder, next to exports/, charts/ and ask_data.py.

Pages
  Overview          headline numbers, charts, billing results   (reads exports/)
  Ask the data      chat over the three AI views only            (ask_data.py)
  Record a session  OPERATOR        -> pkg_operator.create_session
  My sessions       DRIVER          -> pkg_driver.raise_dispute
Users sign in with an APP_USERS username and the schema's database password;
the sidebar can switch to another user without signing out.
  Review disputes   BILLING_OFFICER -> pkg_billing.approve_refund / resolve_dispute

Every change goes through a PL/SQL package, which checks the user's role and the
business rules. The app has no rules of its own: it shows the package's message.
"""
import os
import time
from datetime import datetime, timedelta

import pandas as pd
import streamlit as st

import ask_data

EXPORT_DIR = "exports"
CHART_DIR = "charts"
DB_USER = os.environ.get("EV_DB_USER", "RENA")
DB_DSN = os.environ.get("EV_DB_DSN", "localhost:1521/XEPDB1")

QUICK_USERS = [   # shown in "Switch user"; any username in APP_USERS can also be typed
    "admin_main",       # ADMIN
    "operator_one",     # OPERATOR
    "billing_one",      # BILLING_OFFICER
    "billing_two",      # BILLING_OFFICER (used for the inactive-account test)
    "driver_demo",      # DRIVER (test driver)
    "driver_283441",    # DRIVER with real sessions from the data
]

st.set_page_config(page_title="EV Charge Watch", page_icon="⚡", layout="wide")


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def read_export(name):
    path = os.path.join(EXPORT_DIR, f"{name}.csv")
    if not os.path.exists(path):
        return None
    df = pd.read_csv(path)
    df.columns = [c.strip().lower() for c in df.columns]
    return df


@st.cache_resource(show_spinner=False)
def get_conn(password):
    import oracledb
    conn = oracledb.connect(user=DB_USER, password=password, dsn=DB_DSN, tcp_connect_timeout=10)
    conn.call_timeout = 30_000          # never hang the page for more than 30 s
    return conn


def db():
    """Open connection, or None (the page then explains how to connect)."""
    pwd = st.session_state.get("db_password")
    if not pwd:
        return None
    try:
        return get_conn(pwd)
    except Exception as e:
        st.error(f"Could not connect to Oracle: {first_line(e)}")
        get_conn.clear()
        return None


def first_line(err):
    """'ORA-20011: Energy 95 kWh ...' without the ORA-06512 stack lines."""
    msg = getattr(err.args[0], "message", None) if err.args else None
    return (msg or str(err)).strip().splitlines()[0]


def query(conn, sql, params=None, arraysize=None):
    with conn.cursor() as cur:
        if arraysize:
            cur.arraysize = cur.prefetchrows = arraysize
        cur.execute(sql, params or {})
        cols = [d[0].lower() for d in cur.description]
        return pd.DataFrame(cur.fetchall(), columns=cols)


def need_db():
    conn = db()
    if conn is None:
        st.info("The database connection was lost. Sign out and sign in again.")
    return conn


def lookup_user(conn, username):
    """The APP_USERS row for a username (case-insensitive), or None."""
    df = query(conn, """SELECT u.user_id, u.username, u.full_name, u.status, r.role_name
                        FROM   app_users u JOIN roles r ON r.role_id = u.role_id
                        WHERE  LOWER(u.username) = LOWER(:u)""", {"u": username.strip()})
    return None if df.empty else df.iloc[0].to_dict()


def show_result(ok, text):
    (st.success if ok else st.error)(text)


# ---------------------------------------------------------------------------
# Sign-in page (shown until a user is signed in)
# ---------------------------------------------------------------------------
def sign_in_page():
    _, mid, _ = st.columns([1, 1.4, 1])
    with mid:
        st.title("⚡ EV Charge Watch")
        st.caption("Reliable chargers and fair charging bills. Sign in with an application username "
                   f"and the database password of the {DB_USER} schema.")
        with st.form("sign_in"):
            username = st.text_input("Username", placeholder="e.g. operator_one or driver_283441")
            password = st.text_input("Database password", type="password")
            submitted = st.form_submit_button("Sign in", type="primary", width="stretch")
        if submitted:
            if not username or not password:
                st.error("Enter a username and the password.")
                return
            try:
                conn = get_conn(password)
                user = lookup_user(conn, username)
            except Exception as e:
                get_conn.clear()
                st.error(f"Could not connect to Oracle: {first_line(e)}")
                return
            if user is None:
                st.error(f"No user called '{username}' in APP_USERS.")
                return
            st.session_state.db_password = password
            st.session_state.user = user
            st.rerun()
        with st.expander("Test accounts"):
            st.markdown("admin_main (ADMIN) · operator_one (OPERATOR) · billing_one (BILLING_OFFICER) · "
                        "billing_two (BILLING_OFFICER, inactive test) · driver_demo (DRIVER) · "
                        "driver_283441 (DRIVER with real sessions)")


if "user" not in st.session_state:
    sign_in_page()
    st.stop()


def switch_user(username):
    conn = db()
    if conn is None:
        return
    user = lookup_user(conn, username)
    if user is None:
        st.sidebar.error(f"No user called '{username}'.")
        return
    st.session_state.user = user
    st.session_state.pop("chat", None)          # never show one user's answers to another
    st.rerun()


# ---------------------------------------------------------------------------
# Sidebar (after sign-in)
# ---------------------------------------------------------------------------
USER = st.session_state.user
user_id = int(USER["user_id"])
user_name = USER["username"]

st.sidebar.title("⚡ EV Charge Watch")
page = st.sidebar.radio("Page", ["Overview", "Ask the data", "Record a session",
                                 "My sessions", "Review disputes"])
st.sidebar.divider()
st.sidebar.markdown(f"Signed in as **{user_name}**  \n{USER['role_name']}")
if USER["status"] != "ACTIVE":
    st.sidebar.warning("This account is INACTIVE: every action will be refused by pkg_security.")
st.sidebar.caption("The packages check this user's role and status on every action.")

with st.sidebar.expander("Switch user"):
    others = [u for u in QUICK_USERS if u.lower() != user_name.lower()]
    pick = st.selectbox("Choose a user", others, index=None, placeholder="Test accounts")
    typed = st.text_input("or type a username")
    if st.button("Switch", width="stretch"):
        target = typed.strip() or pick
        if target:
            switch_user(target)
if st.sidebar.button("Sign out", width="stretch"):
    for k in ("user", "db_password", "chat"):
        st.session_state.pop(k, None)
    st.rerun()


# ---------------------------------------------------------------------------
# Overview
# ---------------------------------------------------------------------------
def page_overview():
    st.title("Overview")
    st.caption("City of Palo Alto EV charging sessions, Jul 2011 - Dec 2020. "
               "Numbers from the Oracle views.")
    k = read_export("v_kpi_overview")
    if k is None:
        st.warning("No exports found. Run 09b_export_views.sql in SQL Developer first.")
        return
    k = k.iloc[0]
    def num(col):
        v = k.get(col)
        return float(v) if v is not None and pd.notna(v) else 0.0
    c = st.columns(4)
    c[0].metric("Sessions", f"{num('sessions'):,.0f}")
    c[1].metric("Energy delivered", f"{num('total_kwh') / 1000:,.0f} MWh")
    c[2].metric("Revenue", f"${num('revenue_usd'):,.0f}")
    c[3].metric("Paid sessions", f"{num('paid_sessions'):,.0f}")
    c = st.columns(4)
    paid = num("paid_sessions") or 1
    c[0].metric("Billing errors", f"{num('error_sessions'):,.0f}",
                f"{100 * num('error_sessions') / paid:.1f}% of paid", delta_color="off")
    c[1].metric("Overstay fee not charged", f"{num('overstay_not_charged'):,.0f}")
    c[2].metric("Missed overstay fees", f"${num('missed_overstay_usd'):,.0f}")
    c[3].metric("Open alerts / disputes", f"{num('open_alerts'):,.0f} / {num('open_disputes'):,.0f}")

    st.subheader("Charts")
    charts = [("Q1 Error rate by site", "q1_mismatch_by_site"), ("Q2 Billing gap", "q2_billing_gap_monthly"),
              ("Q3 Faulty chargers", "q3_faulty_chargers"), ("Q4 Peak hours", "q4_peak_hours"),
              ("Q5 Before / after fees", "q5_before_after_fees")]
    tabs = st.tabs([t for t, _ in charts])
    for tab, (_, f) in zip(tabs, charts):
        path = os.path.join(CHART_DIR, f"{f}.png")
        with tab:
            if os.path.exists(path):
                st.image(path, width="stretch")
            else:
                st.info("Run analysis.ipynb to create this chart.")

    q1 = read_export("v_q1_mismatch_rate")
    if q1 is not None:
        st.subheader("Billing results by site (paid period)")
        cols = [c for c in ["paid_sessions", "error_sessions", "overstay_not_charged",
                            "overbilled", "underbilled"] if c in q1.columns]
        t = (q1.groupby("site")[cols].sum()
               .assign(error_pct=lambda d: (100 * d.error_sessions / d.paid_sessions).round(1))
               .sort_values("error_pct", ascending=False))
        st.dataframe(t, width="stretch")


# ---------------------------------------------------------------------------
# Ask the data
# ---------------------------------------------------------------------------
@st.cache_resource(show_spinner=False)
def ai_views():
    return ask_data.Views()


@st.cache_resource(show_spinner=False)
def ai_model():
    return ask_data.pick_model()


PERSONAL_SQL = "SELECT * FROM v_ai_driver_sessions"


@st.cache_data(ttl=3600, show_spinner="Loading every driver's sessions (admin access)...")
def all_driver_sessions(_conn):
    return query(_conn, PERSONAL_SQL, arraysize=20_000)


@st.cache_data(ttl=600, show_spinner=False)
def own_sessions(_conn, uid):
    """One driver's sessions, loaded once and kept for 10 minutes (not on every page refresh)."""
    return query(_conn, PERSONAL_SQL + " WHERE user_id = :u", {"u": uid})


def personal_scope():
    """(rows, rule, label) the signed-in user's role allows the assistant to see."""
    role = USER["role_name"]
    if role not in ("DRIVER", "ADMIN"):
        return None, None, "totals only"
    conn = db()
    if conn is None:
        return None, None, "totals only (no database connection)"
    try:
        if role == "DRIVER":
            rows = own_sessions(conn, user_id)
            rule = (f"it contains ONLY the sessions of the signed-in driver {user_name} (user_id {user_id}). "
                    "Words like I, me, my refer to this driver. It holds no other driver's data, so any "
                    "question about another driver must get no_data.")
            return rows, rule, f"totals + your own {len(rows):,} sessions"
        rows = all_driver_sessions(conn)
        rule = ("it contains every driver's sessions (admin access). A driver may be named by username "
                "(e.g. driver_283441) or by user_id; a bare number such as 9261 may be either, so match "
                "user_id = 9261 OR username = 'driver_9261'.")
        return rows, rule, f"totals + all drivers' sessions ({len(rows):,} rows, admin)"
    except Exception as e:
        return None, None, f"totals only (could not load sessions: {first_line(e)})"


def page_ask():
    st.title("Ask the data")
    try:
        views = ai_views()
    except FileNotFoundError:
        st.warning("The AI view exports are missing. Run 11b_ai_views.sql in SQL Developer first.")
        return
    llm, why = ai_model()
    personal, rule, access = personal_scope()

    c1, c2 = st.columns([5, 1])
    if llm:
        c1.caption(f"Any question in plain language. Model: **{llm.label}**. It writes one read-only SELECT on "
                   "the AI views; the app checks it, runs it, and the answer uses only the rows returned.")
    else:
        c1.warning("No language model is available, so answers come from the limited offline rules. "
                   "To ask anything: start Ollama (free, local) or set ANTHROPIC_API_KEY, then press Recheck.")
        c1.caption(f"Why: {why}")
    c1.caption(f"What {user_name} ({USER['role_name']}) can ask about: **{access}**.")
    if c2.button("Recheck model"):
        ai_model.clear()
        st.rerun()

        # Users see only the question and the answer. The admin can switch on the
    # query and model details behind each answer (for checking or a demo).
       # Users see only the question and the answer; the query behind it stays hidden.
    history = st.session_state.setdefault("chat", [])
    for msg in history:
        with st.chat_message(msg["role"]):
            st.markdown(msg["text"])

    question = st.chat_input("Ask anything about sessions, energy, revenue, billing or chargers")
    if question:
        history.append({"role": "user", "text": question})
        with st.chat_message("user"):
            st.markdown(question)
        with st.chat_message("assistant"):
            started = time.perf_counter()
            with st.spinner("Looking that up for you..."):
                text, sql, note, mode = ask_data.ask(question, views, llm, personal, rule)
        took = f"answered in {time.perf_counter() - started:.1f} s"
        history.append({"role": "assistant", "text": text, "sql": sql,
                        "note": " | ".join(x for x in [note, f"model: {mode}", took] if x)})
        st.rerun()
    if history and st.button("Clear chat"):
        st.session_state.chat = []
        st.rerun()


# ---------------------------------------------------------------------------
# Record a session (operator)
# ---------------------------------------------------------------------------
def page_record():
    st.title("Record a charging session")
    st.caption("Calls pkg_operator.create_session. Rules R1 (energy), R2 (times), R3 (out of service) "
               "and R5 (overlap) are checked in PL/SQL; the trigger then runs the billing check (R4).")
    conn = need_db()
    if conn is None:
        return
    try:
        chargers = query(conn, """SELECT charger_id,
                                         REPLACE(station_name, 'PALO ALTO CA / ', '') || ' port '
                                         || port_number || ' (' || status || ')' AS label
                                  FROM chargers ORDER BY station_name, port_number""")
    except Exception as e:
        st.error(first_line(e))
        return

    with st.form("session"):
        c1, c2 = st.columns(2)
        charger = c1.selectbox("Charger", chargers.charger_id,
                               format_func=dict(zip(chargers.charger_id, chargers.label)).get)
        driver_name = c2.text_input("Driver username (optional)", placeholder="e.g. driver_283441")
        now = datetime.now().replace(second=0, microsecond=0)
        c1, c2, c3 = st.columns(3)
        start_d = c1.date_input("Start date", (now - timedelta(hours=3)).date())
        start_t = c1.time_input("Start time", (now - timedelta(hours=3)).time())
        end_d = c2.date_input("End date", (now - timedelta(hours=1)).date())
        end_t = c2.time_input("End time", (now - timedelta(hours=1)).time())
        charging = c3.number_input("Charging minutes (0 = whole session)", min_value=0, value=0, step=5)
        c1, c2 = st.columns(2)
        kwh = c1.number_input("Energy (kWh)", min_value=0.0, value=10.0, step=0.5)
        fee = c2.number_input("Fee billed (USD)", min_value=0.0, value=2.30, step=0.01, format="%.2f")
        submit = st.form_submit_button("Save session", type="primary")

    if submit:
        driver_id = None
        if driver_name.strip():
            try:
                driver = lookup_user(conn, driver_name)
            except Exception as e:
                show_result(False, first_line(e))
                return
            if driver is None:
                show_result(False, f"No user called '{driver_name.strip()}' in APP_USERS.")
                return
            driver_id = int(driver["user_id"])            # pkg_operator checks the role is DRIVER
        try:
            with conn.cursor() as cur:
                sid = cur.callfunc("pkg_operator.create_session", int, keyword_parameters={
                    "p_user_id": user_id, "p_charger_id": int(charger),
                    "p_start": datetime.combine(start_d, start_t), "p_end": datetime.combine(end_d, end_t),
                    "p_kwh": kwh, "p_fee": fee,
                    "p_charging_minutes": charging or None, "p_driver_id": driver_id})
            r = query(conn, """SELECT cs.status, b.result, b.expected_fee, b.difference,
                                      (SELECT MAX(dispute_id) FROM billing_disputes d
                                       WHERE d.session_id = cs.session_id) AS dispute_id
                               FROM charging_sessions cs LEFT JOIN billing_checks b ON b.session_id = cs.session_id
                               WHERE cs.session_id = :id""", {"id": sid}).iloc[0]
            msg = (f"Saved session {sid}. Status **{r.status}**. Billing check **{r.result}** "
                   f"(expected {r.expected_fee:.2f}, billed {fee:.2f}).")
            if pd.notna(r.dispute_id):
                msg += f" Dispute {int(r.dispute_id)} opened automatically."
            show_result(r.status == "VALID", msg)
        except Exception as e:
            show_result(False, first_line(e))


# ---------------------------------------------------------------------------
# My sessions (driver)
# ---------------------------------------------------------------------------
def page_driver():
    st.title(f"Sessions of {user_name}")
    st.caption(f"The 20 most recent charging sessions recorded for {user_name}. A dispute is raised with "
               "pkg_driver.raise_dispute, which checks that the session belongs to this driver and the amount.")
    conn = need_db()
    if conn is None:
        return
    try:
        df = query(conn, """SELECT cs.session_id, cs.start_time, cs.energy_kwh, cs.fee_billed, cs.status,
                                   b.result AS billing_check
                            FROM charging_sessions cs LEFT JOIN billing_checks b ON b.session_id = cs.session_id
                            WHERE cs.user_id = :u ORDER BY cs.start_time DESC FETCH FIRST 20 ROWS ONLY""",
                   {"u": user_id})
    except Exception as e:
        st.error(first_line(e))
        return
    if df.empty:
        st.info(f"No sessions recorded for {user_name}. Switch to a driver, for example driver_283441.")
        return
    st.dataframe(df, width="stretch", hide_index=True)

    st.subheader("Raise a dispute")
    with st.form("dispute"):
        sid = st.selectbox("Session", df.session_id)
        amount = st.number_input("Amount you claim back (USD)", min_value=0.01, value=1.00, step=0.01)
        reason = st.text_input("Why?", "Charger stopped early but I paid for the full session")
        if st.form_submit_button("Raise dispute", type="primary"):
            try:
                with conn.cursor() as cur:
                    cur.callproc("pkg_driver.raise_dispute", keyword_parameters={
                        "p_user_id": user_id, "p_session_id": int(sid),
                        "p_claimed_amount": amount, "p_reason": reason})
                show_result(True, f"Dispute opened for session {sid}.")
            except Exception as e:
                show_result(False, first_line(e))


# ---------------------------------------------------------------------------
# Review disputes (billing officer)
# ---------------------------------------------------------------------------
def page_disputes():
    st.title("Review disputes")
    st.caption("Approving a refund calls pkg_billing.approve_refund (rule R8: only a Billing Officer, "
               "and never more than the billed fee). Rejecting calls pkg_billing.resolve_dispute.")
    conn = need_db()
    if conn is None:
        return
    only_drivers = st.toggle("Only disputes raised by drivers", value=True)
    try:
        df = query(conn, f"""SELECT d.dispute_id, d.session_id, d.opened_reason, d.claimed_amount,
                                    cs.fee_billed, d.claim_reason, d.opened_at
                             FROM billing_disputes d JOIN charging_sessions cs ON cs.session_id = d.session_id
                             WHERE d.status = 'OPEN'
                             {"AND d.opened_reason = 'DRIVER_CLAIM'" if only_drivers else ""}
                             ORDER BY d.opened_at DESC FETCH FIRST 50 ROWS ONLY""")
    except Exception as e:
        st.error(first_line(e))
        return
    if df.empty:
        st.info("No open disputes here. Raise one on 'My sessions' as driver_demo first.")
        return
    st.dataframe(df, width="stretch", hide_index=True)

    with st.form("decide"):
        did = st.selectbox("Dispute", df.dispute_id)
        c1, c2 = st.columns(2)
        amount = c1.number_input("Refund (USD)", min_value=0.01, value=1.00, step=0.01)
        note = c2.text_input("Note", "Partial refund: session cut short")
        approve = c1.form_submit_button("Approve refund", type="primary")
        reject = c2.form_submit_button("Reject dispute")
    if approve or reject:
        try:
            with conn.cursor() as cur:
                if approve:
                    cur.callproc("pkg_billing.approve_refund", keyword_parameters={
                        "p_user_id": user_id, "p_dispute_id": int(did), "p_amount": amount, "p_note": note})
                    show_result(True, f"Dispute {did} approved, refund {amount:.2f} USD.")
                else:
                    cur.callproc("pkg_billing.resolve_dispute", keyword_parameters={
                        "p_user_id": user_id, "p_dispute_id": int(did), "p_decision": "REJECT",
                        "p_resolution": note})
                    show_result(True, f"Dispute {did} rejected.")
        except Exception as e:
            show_result(False, first_line(e))


{"Overview": page_overview, "Ask the data": page_ask, "Record a session": page_record,
 "My sessions": page_driver, "Review disputes": page_disputes}[page]()
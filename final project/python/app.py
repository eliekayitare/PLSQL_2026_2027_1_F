import os
import oracledb, pandas as pd, streamlit as st
import ask_core

st.set_page_config(page_title="Rwanda Wildlife Records", page_icon="🦍", layout="wide")
DSN = "localhost:1521/xepdb1"
CHARTS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "docs", "charts")


def connect():
    pw = os.environ.get("WL_PW", "")
    if not pw:
        st.error("The database password is not set. Set WL_PW before starting the app.")
        st.stop()
    return oracledb.connect(user="WILDLIFE", password=pw, dsn=DSN)


def oracle_message(e):
    err = e.args[0] if e.args else e
    return str(getattr(err, "message", err)).split("\n")[0]


def table(func, *args):
    with connect() as conn:
        cur = conn.cursor()
        rc = cur.callfunc(func, oracledb.DB_TYPE_CURSOR, list(args))
        cols = [d[0].lower() for d in rc.description]
        return pd.DataFrame(rc.fetchall(), columns=cols)


def act(proc, *args):
    with connect() as conn:
        cur = conn.cursor()
        cur.callproc("dbms_output.enable", [1000000])
        cur.callproc(proc, list(args))
        lines, line, status = [], cur.var(str), cur.var(int)
        while True:
            cur.callproc("dbms_output.get_line", (line, status))
            if status.getvalue() != 0:
                break
            lines.append(line.getvalue())
        return lines


def attempt(fn, *args, show_table=False):
    try:
        result = fn(*args)
    except oracledb.DatabaseError as e:
        st.error(oracle_message(e))
        return None
    if isinstance(result, pd.DataFrame):
        st.dataframe(result, width="stretch", hide_index=True)
    elif result:
        st.success("\n\n".join(result))
    return result


st.title("Rwanda Wildlife Records")

if "user" not in st.session_state:
    users = table("pkg_app.list_users")
    labels = {r.username: f"{r.username} ({r.role_name}{', inactive' if r.is_active == 'N' else ''})"
              for r in users.itertuples()}
    choice = st.selectbox("Sign in as", list(labels), format_func=labels.get)
    if st.button("Sign in"):
        try:
            with connect() as conn:
                role = conn.cursor().callfunc("pkg_app.login", str, [choice])
            st.session_state.user, st.session_state.role = choice, role
            st.rerun()
        except oracledb.DatabaseError as e:
            st.error(oracle_message(e))
    st.stop()

user, role = st.session_state.user, st.session_state.role
top = st.columns([6, 1])
top[0].write(f"Signed in as **{user}** ({role})")
if top[1].button("Sign out"):
    del st.session_state["user"], st.session_state["role"]
    st.rerun()

tab_alerts, tab_reports, tab_forecast, tab_ask, tab_admin = st.tabs(
    ["Alerts", "Reports", "Forecast", "Ask", "Admin"])

with tab_alerts:
    st.subheader("Open alerts")
    limit = st.slider("Rows to show", 5, 100, 20)
    attempt(lambda: table("pkg_app.open_alerts", user, limit))
    with st.form("resolve"):
        alert_id = st.number_input("Alert number", min_value=1, step=1)
        note = st.text_input("Note (optional)")
        c1, c2, c3 = st.columns(3)
        confirm = c1.form_submit_button("Confirm")
        dismiss = c2.form_submit_button("Dismiss")
        follow = c3.form_submit_button("Add follow-up")
    if confirm:
        attempt(act, "pkg_alerts.confirm_alert", user, int(alert_id), note or None)
    if dismiss:
        attempt(act, "pkg_alerts.dismiss_alert", user, int(alert_id), note or None)
    if follow:
        attempt(act, "pkg_alerts.add_followup", user, int(alert_id), note)
    with st.expander("My notifications"):
        attempt(lambda: table("pkg_app.notifications", user, 10))

with tab_reports:
    names = {"Q1": "Most sighted protected species (last year)", "Q2": "Alerts by province",
             "Q3": "Rejected records and reasons", "Q4": "Sightings per month",
             "Q5": "Unresolved alerts"}
    code = st.selectbox("Report", list(names), format_func=names.get)
    attempt(lambda: table("pkg_app.report", user, code))
    img = os.path.join(CHARTS, code.lower() + ".png")
    if os.path.exists(img):
        st.image(img)

with tab_forecast:
    st.subheader("Monthly sightings forecast")
    if st.button("Show forecast"):
        attempt(lambda: ["\n".join(act("pkg_forecast.show_forecast", user))])
    img = os.path.join(CHARTS, "forecast.png")
    if os.path.exists(img):
        st.image(img)

with tab_ask:
    st.subheader("Ask about the records")
    with st.form("ask"):
        question = st.text_input("What would you like to know?",
                                 placeholder="Example: How many alerts are still open?")
        go = st.form_submit_button("Search")
    if go and question.strip():
        with st.spinner("Searching the records..."):
            res = ask_core.ask(question)
        kind = res["kind"]
        if kind == "no_password":
            st.error("The ASK_PW variable is not set.")
        elif kind == "service":
            st.error("The answer service is not running. Start Ollama and try again.")
        elif kind == "refused":
            st.warning("This page can only look things up. It cannot change data "
                       "or answer questions outside the wildlife records.")
        elif kind == "dberror":
            st.warning("I could not work that out. Please ask in a different way.")
        elif kind == "empty":
            st.info("There are no records for that question.")
        elif kind == "one":
            df = res["df"]
            st.write(f"{df.columns[0].replace('_', ' ').title()}: **{df.iat[0, 0]}**")
        else:
            st.write(res["answer"])
        if kind in ("one", "many"):
            with st.expander("Show the records behind this answer"):
                if kind == "many":
                    st.dataframe(res["df"], width="stretch")
                st.code(res["sql"], language="sql")

with tab_admin:
    st.subheader("Users")
    attempt(lambda: table("pkg_app.users_list", user))
    with st.form("adduser"):
        st.write("Add a user")
        a, b, c = st.columns(3)
        new_name = a.text_input("Username")
        new_full = b.text_input("Full name")
        new_role = c.selectbox("Role", ["DATA_ADMIN", "RANGER_OFFICER", "RESEARCHER"])
        add = st.form_submit_button("Add user")
    if add:
        attempt(act, "pkg_app.add_user", user, new_name, new_full, new_role)
    with st.form("active"):
        st.write("Activate or deactivate a user")
        d, e = st.columns(2)
        target = d.selectbox("Username", list(table("pkg_app.list_users").username))
        flag = e.radio("Set to", ["Y", "N"], format_func=lambda x: "Active" if x == "Y" else "Inactive",
                       horizontal=True)
        setf = st.form_submit_button("Apply")
    if setf:
        attempt(act, "pkg_app.set_user_active", user, target, flag)
    if st.button("Run area mapping"):
        attempt(act, "pkg_app.run_area_mapping", user)
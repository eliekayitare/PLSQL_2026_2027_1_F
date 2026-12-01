# VaxGap web page: login, a menu for each role and the chat "ask your system"
# start it with: streamlit run app.py
import datetime
import importlib.util
import pathlib
import re
import threading

import oracledb
import pandas as pd
import streamlit as st

from db import connect

# the ask your system engine is in 03_ask_system.py
@st.cache_resource
def load_engine():
    # loaded once, so the read-only connection of the chatbot is kept between the clicks
    spec = importlib.util.spec_from_file_location("ask_engine", pathlib.Path(__file__).parent / "03_ask_system.py")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


ask_engine = load_engine()

st.set_page_config(page_title="VaxGap", page_icon=":material/vaccines:", layout="centered")

# a little air at the top and a calmer look for the boxes
st.markdown("""
<style>
.block-container {padding-top: 3rem; max-width: 760px;}
div[data-testid="stMetric"] {background: #f4f6f8; border-radius: 10px; padding: 14px 16px;}
.center {text-align: center;}
</style>
""", unsafe_allow_html=True)

ROLE_TEXT = {
    "NURSE": ["Register the children of your health centre", "Record each dose that is given", "See the doses that are due or overdue"],
    "PARENT": ["See the vaccines of your own children", "Read your reminders before a dose is due", "Read the message when a dose is overdue"],
    "OFFICER": ["Follow the vaccination coverage of the countries", "Read the alerts and the predictions", "Ask the VaxGap AI chatbot a question in your own words"],
    "ADMIN": ["Create and manage the accounts", "Change the thresholds of the rules", "Read the history of who changed what"],
}
EXAMPLES = [
    "Which 5 countries have the lowest DTP3 coverage in the latest year?",
    "What was the DTP3 coverage of Rwanda over the years?",
    "Which countries are predicted to have the lowest coverage in 2026?",
    "What is the predicted DTP3 coverage of Rwanda in 2026?",
]


def clean_error(e):
    # the message of a PL/SQL error without the technical lines
    text = str(e).split("\n")[0]
    return re.sub(r"^ORA-\d+:\s*", "", text)


def plsql(call, *args):
    # run a PL/SQL procedure of the logged in session, return the error text or None
    try:
        st.session_state.conn.cursor().callproc(call, list(args))
        return None
    except oracledb.DatabaseError as e:
        return clean_error(e)


def scalar(sql):
    cur = st.session_state.conn.cursor()
    cur.execute(sql)
    return cur.fetchone()[0]


def fetch(call, *args):
    # a PL/SQL function that returns a cursor, the answer is a table, or None with the error shown
    try:
        cur = st.session_state.conn.cursor()
        rc = cur.callfunc(call, oracledb.DB_TYPE_CURSOR, list(args))
        cols = [c[0].lower() for c in rc.description]
        return pd.DataFrame(rc.fetchall(), columns=cols)
    except oracledb.DatabaseError as e:
        st.error(clean_error(e))
        return None


def act(work):
    # an action that changes data: it is saved only when the PL/SQL package accepts it
    conn = st.session_state.conn
    try:
        result = work(conn.cursor())
        conn.commit()
        return True, result
    except oracledb.DatabaseError as e:
        conn.rollback()
        return False, clean_error(e)


def flash(kind, text):
    # a message that stays after the page is refreshed
    st.session_state.flash = (kind, text)


def show_flash():
    if "flash" in st.session_state:
        kind, text = st.session_state.pop("flash")
        getattr(st, kind)(text)


def day(value):
    return pd.to_datetime(value).strftime("%Y-%m-%d") if pd.notna(value) else ""


STATUS_WORD = {"GIVEN": "Given", "PENDING": "Waiting", "OVERDUE": "Overdue"}


def do_login(username, password):
    try:
        conn = connect()
    except Exception:
        return "The database is not reachable. Start Oracle and try again."
    cur = conn.cursor()
    try:
        cur.callproc("security_pkg.login", [username, password])
        role = cur.callfunc("security_pkg.current_role", str)
        cur.execute("select full_name from app_users where username = :u", {"u": username})
        name = cur.fetchone()[0]
    except oracledb.DatabaseError as e:
        conn.close()
        return clean_error(e)
    st.session_state.conn = conn
    st.session_state.user = username
    st.session_state.name = name
    st.session_state.role = role
    st.session_state.messages = []
    if role in ("NURSE", "OFFICER", "ADMIN"):
        # the AI model is loaded in the background while the person looks at the first page
        threading.Thread(target=ask_engine.warm_up, daemon=True).start()
    return None


def do_logout():
    try:
        st.session_state.conn.cursor().callproc("security_pkg.logout")
        st.session_state.conn.close()
    except Exception:
        pass
    for key in ("conn", "user", "name", "role", "messages"):
        st.session_state.pop(key, None)


def login_page():
    # no sidebar before the login
    st.markdown("<style>[data-testid='stSidebar'], [data-testid='stSidebarCollapsedControl'] {display: none;}</style>", unsafe_allow_html=True)
    st.markdown("<div class='center'><h1>VaxGap</h1><p style='color:#6b7280'>Childhood immunization gap tracker</p></div>", unsafe_allow_html=True)
    _, middle, _ = st.columns([1, 2, 1])
    with middle:
        with st.form("login", border=True):
            username = st.text_input("Username")
            password = st.text_input("Password", type="password")
            go = st.form_submit_button("Log in", type="primary", width="stretch")
        if go:
            if not username or not password:
                st.error("Please write your username and your password.")
            else:
                error = do_login(username.strip(), password)
                if error:
                    st.error(error)
                else:
                    st.rerun()


def home_page():
    role = st.session_state.role
    st.title("Welcome, " + st.session_state.name)
    st.caption(role.capitalize() + " account")
    st.write("VaxGap shows where children are missing their vaccines, so that health workers and parents can act before a gap grows.")
    st.subheader("What you can do here")
    for line in ROLE_TEXT[role]:
        st.markdown("- " + line)
    if role == "NURSE":
        st.subheader("Your centre today")
        df = fetch("ui_pkg.due_doses", 7)
        if df is not None:
            c1, c2 = st.columns(2)
            c1.metric("Doses overdue", int((df.status == "OVERDUE").sum()))
            c2.metric("Due in the next 7 days", int((df.status == "PENDING").sum()))
        st.info("Open **Doses** to record a dose, or **Register a child** for a new baby.")
    elif role == "PARENT":
        kids = fetch("ui_pkg.my_children")
        if kids is not None:
            st.subheader("Your children today")
            c1, c2 = st.columns(2)
            c1.metric("Children", len(kids))
            c2.metric("Doses overdue", int(kids.overdue.sum()) if len(kids) else 0)
            st.info("Open **My children** for the vaccination calendar, or **My messages** for your reminders.")
    else:
        st.subheader("The situation today")
        c1, c2, c3 = st.columns(3)
        c1.metric("Countries followed", scalar("select count(*) from v_latest_gap"))
        c2.metric("Under 80% DTP3", scalar("select count(*) from v_latest_gap where dtp3_coverage < 80"))
        c3.metric("Open alerts", scalar("select count(*) from v_open_alerts"))
        st.caption("Coverage is the latest year available for each country.")
        st.info("Open **VaxGap AI chatbot** in the menu and ask a question in your own words.")


def ask_page():
    st.title("VaxGap AI chatbot")
    st.caption("Ask in your own words. The answer comes only from the data of the system, and nothing is changed.")
    try:
        st.caption("Connected to the database as " + ask_engine.ai_user() + ": read only, it can select from six views and nothing else.")
    except Exception:
        st.caption("The read-only database connection of the chatbot is not available.")
    if "messages" not in st.session_state:
        st.session_state.messages = []

    typed = st.chat_input("Ask VaxGap AI a question about vaccination coverage")

    # the examples are shown only for an empty chat, and they disappear at once when a question comes
    examples = st.empty()
    picked = None
    if not st.session_state.messages and not typed:
        with examples.container():
            st.write("Try asking:")
            for i, example in enumerate(EXAMPLES):
                if st.button(example, key="ex" + str(i), width="stretch"):
                    picked = example
    question = typed or picked
    if question:
        examples.empty()

    # the old messages
    for m in st.session_state.messages:
        show_message(m)

    # the new question and its answer appear in place, below the old messages
    if question:
        user_message = {"role": "user", "text": question}
        st.session_state.messages.append(user_message)
        show_message(user_message)
        # the role is checked in PL/SQL before the question is answered
        error = plsql("security_pkg.require_role", "NURSE,OFFICER,ADMIN")
        if error:
            message = {"role": "assistant", "text": error, "error": True}
            show_message(message)
        else:
            with st.chat_message("assistant"):
                holder = st.empty()
                with holder.container():
                    with st.status("Understanding your question...", expanded=False) as status:
                        try:
                            out = ask_engine.ask(st.session_state.conn, question, progress=lambda t: status.update(label=t))
                        except Exception:
                            out = {"text": "The AI is not available. Please check that Ollama is running.", "sql": None, "cols": None, "rows": None, "notes": []}
                holder.empty()
                message = {"role": "assistant", "text": out["text"], "sql": out["sql"], "cols": out["cols"], "rows": out["rows"]}
                render_content(message)
        st.session_state.messages.append(message)


def render_content(m):
    # the inside of an answer: the text, then the data and the query in closed boxes
    if m.get("error"):
        st.error(m["text"])
    else:
        st.write(m["text"])
    if m.get("rows"):
        with st.expander("Show the data"):
            st.dataframe(pd.DataFrame(m["rows"], columns=m["cols"]), width="stretch", hide_index=True)
    if m.get("sql"):
        with st.expander("How this answer was found"):
            st.code(m["sql"], language="sql")


def show_message(m):
    with st.chat_message(m["role"]):
        render_content(m)


def register_page():
    st.title("Register a child")
    st.caption("The vaccination calendar of 20 doses is made automatically from the birth date.")
    show_flash()
    parents = fetch("ui_pkg.parent_list")
    if parents is None:
        return
    labels = {r.full_name + " (" + r.username + ")": r.username for r in parents.itertuples()}
    with st.form("register", border=True):
        name = st.text_input("Full name of the child")
        birth = st.date_input("Date of birth", value=datetime.date.today())
        sex = st.radio("Sex", ["F", "M"], horizontal=True, format_func=lambda x: "Girl" if x == "F" else "Boy")
        parent = st.selectbox("Parent account", list(labels))
        go = st.form_submit_button("Register the child", type="primary")
    if go:
        if not name.strip():
            st.error("Please write the full name of the child.")
        else:
            born = datetime.datetime.combine(birth, datetime.time())
            ok, result = act(lambda cur: cur.callfunc("child_pkg.register_child", int, [name.strip(), born, sex, labels[parent]]))
            if ok:
                flash("success", name.strip() + " is registered (number " + str(result) + "). The 20 doses are planned and the parent will get the reminders.")
                st.rerun()
            else:
                st.error(result)


def doses_page():
    st.title("Doses")
    show_flash()
    days = st.slider("Show the doses overdue or due in the next days", 0, 30, 7)
    df = fetch("ui_pkg.due_doses", days)
    if df is None:
        return
    if df.empty:
        st.info("No dose is overdue or due in the next " + str(days) + " days at your centre.")
        return
    table = pd.DataFrame({"Child": df.child, "Vaccine": df.vaccine, "Dose": df.dose_number,
                          "Due date": df.due_date.map(day), "Status": df.status.map(STATUS_WORD)})
    st.dataframe(table, hide_index=True, width="stretch")
    st.subheader("Record a dose")
    options = {r.child + " · " + r.vaccine + " dose " + str(r.dose_number) + " · due " + day(r.due_date) + " · " + STATUS_WORD[r.status].lower() + " (#" + str(r.dose_id) + ")": int(r.dose_id)
               for r in df.itertuples()}
    with st.form("give", border=True):
        choice = st.selectbox("Dose", list(options))
        given = st.date_input("Date given", value=datetime.date.today())
        go = st.form_submit_button("Record this dose", type="primary")
    if go:
        when = datetime.datetime.combine(given, datetime.time())
        ok, result = act(lambda cur: cur.callproc("child_pkg.record_dose", [options[choice], when]))
        if ok:
            flash("success", "Dose recorded as given on " + given.strftime("%Y-%m-%d") + ".")
            st.rerun()
        else:
            st.error(result)


def children_page():
    st.title("My children")
    kids = fetch("ui_pkg.my_children")
    if kids is None:
        return
    if kids.empty:
        st.info("You have no child registered yet. The nurse registers your child at the health centre.")
        return
    doses = fetch("ui_pkg.my_doses")
    for r in kids.itertuples():
        with st.container(border=True):
            st.subheader(r.child)
            st.caption("Born " + day(r.birth_date))
            c1, c2, c3 = st.columns(3)
            c1.metric("Given", int(r.given))
            c2.metric("Waiting", int(r.waiting))
            c3.metric("Overdue", int(r.overdue))
            if int(r.overdue) > 0:
                st.warning("Some doses are overdue. Please go to the health centre.")
            if doses is not None:
                mine = doses[doses.child == r.child]
                with st.expander("Vaccination calendar"):
                    st.dataframe(pd.DataFrame({"Vaccine": mine.vaccine, "Dose": mine.dose_number,
                                               "Due date": mine.due_date.map(day), "Status": mine.status.map(STATUS_WORD),
                                               "Given on": mine.given_date.map(day)}), hide_index=True, width="stretch")


def messages_page():
    st.title("My messages")
    st.caption("Reminders arrive 3 days before a dose is due. An overdue message arrives when a dose is late.")
    try:
        rc = st.session_state.conn.cursor().callfunc("reminder_pkg.my_notifications", oracledb.DB_TYPE_CURSOR, [])
        rows = rc.fetchall()
    except oracledb.DatabaseError as e:
        st.error(clean_error(e))
        return
    if not rows:
        st.info("You have no message yet.")
        return
    for _id, child, kind, message, send_on in rows:
        if kind == "OVERDUE":
            st.warning(message, icon=":material/warning:")
        else:
            st.info(message, icon=":material/notifications:")
        st.caption(day(send_on))


ALERT_WORD = {"LOW_COVERAGE": "Low coverage", "COVERAGE_DROP": "Big drop", "PREDICTED_LOW": "Predicted low", "DOSE_OVERDUE": "Dose overdue"}


def coverage_page():
    st.title("Coverage")
    countries = fetch("ui_pkg.country_list")
    if countries is None:
        return
    names = list(countries.name)
    country = st.selectbox("Country", names, index=names.index("Rwanda") if "Rwanda" in names else 0)
    series = fetch("ui_pkg.coverage_series", country)
    if series is not None:
        if series.empty:
            st.info("No DTP3 data for this country.")
        else:
            last = series.iloc[-1]
            delta = float(last.coverage_pct - series.iloc[-2].coverage_pct) if len(series) > 1 else None
            c1, c2 = st.columns(2)
            c1.metric("DTP3 coverage in " + str(int(last.year)), str(int(last.coverage_pct)) + "%", None if delta is None else str(int(delta)) + " points")
            c2.metric("Years of data", len(series))
            st.line_chart(series.set_index("year")["coverage_pct"], height=260)
    st.subheader("Lowest coverage")
    c1, c2 = st.columns(2)
    year = c1.number_input("Year", min_value=1981, max_value=2100, value=2025, step=1)
    top = c2.slider("How many countries", 5, 50, 10)
    low = fetch("ui_pkg.lowest_coverage", int(year), top)
    if low is not None:
        if low.empty:
            st.info("No data for this year.")
        else:
            st.dataframe(pd.DataFrame({"Country": low.country, "DTP3 coverage (%)": low.coverage_pct}), hide_index=True, width="stretch")


def alerts_page():
    st.title("Alerts")
    show_flash()
    st.caption("Alerts are created by the rules of the system. You can also run the checks yourself.")
    c1, c2 = st.columns(2)
    with c1.container(border=True):
        year = st.number_input("Year to check", min_value=1982, max_value=2100, value=2025, step=1)
        if st.button("Check coverage drops", width="stretch"):
            ok, result = act(lambda cur: cur.callfunc("coverage_pkg.check_drops", int, [int(year)]))
            if ok:
                flash("success", str(result) + " new alert(s) created for a big drop of coverage in " + str(int(year)) + ".")
                st.rerun()
            else:
                st.error(result)
    with c2.container(border=True):
        target = st.number_input("Predicted year", min_value=1982, max_value=2100, value=2026, step=1)
        if st.button("Alert on predicted low coverage", width="stretch"):
            ok, result = act(lambda cur: cur.callfunc("prediction_pkg.create_predicted_alerts", int, [int(target)]))
            if ok:
                flash("success", str(result) + " new alert(s) created from the predictions of " + str(int(target)) + ".")
                st.rerun()
            else:
                st.error(result)
    df = fetch("ui_pkg.alert_list", 200)
    if df is None:
        return
    if df.empty:
        st.info("No open alert.")
        return
    df["kind"] = df.alert_type.map(lambda t: ALERT_WORD.get(t, t))
    kinds = ["All"] + sorted(df.kind.unique())
    chosen = st.selectbox("Show", kinds)
    if chosen != "All":
        df = df[df.kind == chosen]
    st.dataframe(pd.DataFrame({"Type": df.kind, "Message": df.message, "Created": df.created_at.map(day)}), hide_index=True, width="stretch")


def predictions_page():
    st.title("Predictions")
    st.caption("Two methods predict the next year from the last 5 years. The one with the smaller error in a test on past years is used.")
    top = st.slider("How many countries", 5, 100, 15)
    df = fetch("ui_pkg.prediction_list", top)
    if df is None:
        return
    if df.empty:
        st.info("No prediction yet.")
        return
    st.bar_chart(df.set_index("country")["predicted_pct"], height=260)
    st.dataframe(pd.DataFrame({"Country": df.country, "Vaccine": df.vaccine, "Year": df.target_year,
                               "Method": df.method.str.capitalize(), "Predicted coverage (%)": df.predicted_pct}), hide_index=True, width="stretch")


def accounts_page():
    st.title("Accounts")
    show_flash()
    users = fetch("ui_pkg.user_list")
    if users is None:
        return
    st.dataframe(pd.DataFrame({"Username": users.username, "Name": users.full_name, "Role": users.role.str.capitalize(),
                               "Active": users.is_active.map({"Y": "Yes", "N": "No"}), "Centre": users.centre.fillna("")}), hide_index=True, width="stretch")
    st.subheader("Create an account")
    centres = fetch("ui_pkg.centre_list")
    centre_map = {r.name: int(r.centre_id) for r in centres.itertuples()} if centres is not None else {}
    with st.form("newuser", border=True):
        username = st.text_input("Username")
        full_name = st.text_input("Full name")
        password = st.text_input("Password", type="password")
        role = st.selectbox("Role", ["NURSE", "PARENT", "OFFICER", "ADMIN"], format_func=str.capitalize)
        centre = st.selectbox("Health centre (for a nurse)", list(centre_map) or ["-"])
        go = st.form_submit_button("Create the account", type="primary")
    if go:
        if not (username.strip() and full_name.strip() and password):
            st.error("Please fill the username, the full name and the password.")
        else:
            centre_id = centre_map.get(centre) if role == "NURSE" else None
            ok, result = act(lambda cur: cur.callfunc("admin_pkg.create_user", int, [username.strip(), full_name.strip(), password, role, centre_id]))
            if ok:
                flash("success", "Account " + username.strip() + " is created.")
                st.rerun()
            else:
                st.error(result)
    st.subheader("Activate or deactivate an account")
    with st.form("active", border=True):
        target = st.selectbox("Account", list(users.username))
        state = st.radio("State", ["Active", "Inactive"], horizontal=True)
        go2 = st.form_submit_button("Save")
    if go2:
        ok, result = act(lambda cur: cur.callproc("admin_pkg.set_user_active", [target, "Y" if state == "Active" else "N"]))
        if ok:
            flash("success", "Account " + target + " is now " + state.lower() + ".")
            st.rerun()
        else:
            st.error(result)


def thresholds_page():
    st.title("Thresholds")
    st.caption("These numbers drive the rules of the system. A change is saved in the history with your name.")
    show_flash()
    df = fetch("ui_pkg.threshold_list")
    if df is None:
        return
    st.dataframe(pd.DataFrame({"Code": df.code, "Value": df.value, "What it does": df.description, "Last change": df.updated_at.map(day)}), hide_index=True, width="stretch")
    with st.form("threshold", border=True):
        code = st.selectbox("Threshold", list(df.code))
        value = st.number_input("New value", value=0.0, step=1.0)
        go = st.form_submit_button("Change the threshold", type="primary")
    if go:
        ok, result = act(lambda cur: cur.callproc("admin_pkg.set_threshold", [code, float(value)]))
        if ok:
            flash("success", code + " is now " + str(value) + ".")
            st.rerun()
        else:
            st.error(result)


def history_page():
    st.title("History")
    st.caption("Who changed what, and when.")
    top = st.slider("How many changes", 10, 200, 50)
    df = fetch("ui_pkg.history_list", top)
    if df is None:
        return
    if df.empty:
        st.info("The history is empty.")
        return
    st.dataframe(pd.DataFrame({"When": pd.to_datetime(df.changed_at).dt.strftime("%Y-%m-%d %H:%M"), "Who": df.changed_by, "Table": df.table_name,
                               "Record": df.record_id, "Before": df.old_value.fillna(""), "After": df.new_value.fillna("")}), hide_index=True, width="stretch")


def main():
    if "conn" not in st.session_state:
        # a hidden menu replaces the menu of the person who just left
        st.navigation([st.Page(login_page, title="Log in")], position="hidden").run()
        return
    role = st.session_state.role
    pages = [st.Page(home_page, title="Home", icon=":material/home:", default=True)]
    if role == "NURSE":
        pages.append(st.Page(register_page, title="Register a child", icon=":material/child_care:"))
        pages.append(st.Page(doses_page, title="Doses", icon=":material/vaccines:"))
    if role == "PARENT":
        pages.append(st.Page(children_page, title="My children", icon=":material/family_restroom:"))
        pages.append(st.Page(messages_page, title="My messages", icon=":material/notifications:"))
    if role == "OFFICER":
        pages.append(st.Page(coverage_page, title="Coverage", icon=":material/monitoring:"))
        pages.append(st.Page(alerts_page, title="Alerts", icon=":material/notifications_active:"))
        pages.append(st.Page(predictions_page, title="Predictions", icon=":material/trending_up:"))
    if role == "ADMIN":
        pages.append(st.Page(accounts_page, title="Accounts", icon=":material/manage_accounts:"))
        pages.append(st.Page(thresholds_page, title="Thresholds", icon=":material/tune:"))
        pages.append(st.Page(history_page, title="History", icon=":material/history:"))
    if role in ("NURSE", "OFFICER", "ADMIN"):
        pages.append(st.Page(ask_page, title="VaxGap AI chatbot", icon=":material/smart_toy:"))
    page = st.navigation(pages)
    with st.sidebar:
        st.divider()
        st.markdown("**" + st.session_state.name + "**")
        st.caption(role.capitalize() + " · " + st.session_state.user)
        if st.button("Log out", icon=":material/logout:", width="stretch"):
            do_logout()
            st.rerun()
    page.run()


main()

# VaxGap web page: login, a menu for each role and the chat "ask your system"
# start it with: streamlit run app.py
import importlib.util
import pathlib
import re
import threading

import oracledb
import pandas as pd
import streamlit as st

from db import connect

# the ask your system engine is in 03_ask_system.py
_spec = importlib.util.spec_from_file_location("ask_engine", pathlib.Path(__file__).parent / "03_ask_system.py")
ask_engine = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(ask_engine)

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
    if role != "PARENT":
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


def main():
    if "conn" not in st.session_state:
        login_page()
        return
    role = st.session_state.role
    pages = [st.Page(home_page, title="Home", icon=":material/home:", default=True)]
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

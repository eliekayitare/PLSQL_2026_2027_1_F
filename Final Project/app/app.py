"""The Streamlit entry point: login, the role-based menu, and page routing.

This is the top of the website. It shows the login/register screen, keeps the user
signed in across reloads, draws the header and sidebar menu for the user's role, and
sends each menu choice to the matching page. No business logic lives here; pages call
the owner packages through db.
"""
import importlib
import streamlit as st
import config
import db
import ai
import insights
import pages_common as common
import pages_resident as resident
import pages_officer as officer
import pages_admin as admin

# dev convenience: reload the local modules each run so code edits show without a
# streamlit restart. set to False for the demo (see README / the notes in this file).
DEV_AUTORELOAD = True
if DEV_AUTORELOAD:
    for _m in (config, db, ai, insights, common, resident, officer, admin):
        importlib.reload(_m)

_role = st.session_state.get("role")
st.set_page_config(
    page_title="India Air Quality" + (" · " + _role.title() if _role else ""),
    page_icon=":material/air:", layout="wide")
common.inject_css()

if "warmed" not in st.session_state:
    ai.warm_up()
    st.session_state["warmed"] = True


# the signed-out screen: a Login tab and a Register tab (new residents only).
def login_view():
    st.title("India Air Quality Monitoring and Alert System")
    tab_login, tab_register = st.tabs(["Login", "Register"])
    with tab_login:
        email = st.text_input("Email", key="login_email")
        password = st.text_input("Password", type="password", key="login_password")
        if st.button("Login"):
            try:
                user_id = db.login(email, password)
                name, role = db.whoami(user_id)
                st.session_state["user_id"] = user_id
                st.session_state["full_name"] = name
                st.session_state["role"] = role
                st.query_params["uid"] = str(user_id)
                st.rerun()
            except Exception as exc:
                st.error(db.clean_error(exc))
    with tab_register:
        name = st.text_input("Full name", key="reg_name")
        email = st.text_input("Email", key="reg_email")
        password = st.text_input("Password", type="password", key="reg_password")
        if st.button("Register"):
            try:
                db.call_procedure("pkg_auth.register_resident", [name, email, password])
                st.success("Account created. You can log in now.")
            except Exception as exc:
                st.error(db.clean_error(exc))


# the menu each role sees. Insights and Ask the data are shared by everyone.
MENUS = {
    "RESIDENT": ["Stations", "My alerts", "Station history", "Insights", "Ask the data"],
    "OFFICER": ["Add reading", "Readings", "Alerts", "Stations", "Load report",
                "Insights", "Ask the data"],
    "ADMIN": ["Users", "Thresholds", "Audit log", "Forecast", "Insights", "Ask the data"],
}

ICONS = {
    "Stations": "location_on", "My alerts": "notifications", "Station history": "show_chart",
    "Insights": "insights", "Ask the data": "smart_toy", "Add reading": "add_circle",
    "Readings": "table_rows", "Alerts": "warning", "Load report": "receipt_long",
    "Users": "group", "Thresholds": "tune", "Audit log": "history", "Forecast": "trending_up",
}


def _menu_label(choice):
    return ":material/{icon}: {label}".format(icon=ICONS.get(choice, "circle"), label=choice)


# sends the chosen menu item to the function that draws that page.
def route(role, choice, user_id):
    if choice == "Insights":
        common.insights_page()
    elif choice == "Ask the data":
        common.ask_page()
    elif role == "RESIDENT":
        if choice == "Stations":
            resident.stations_page(user_id)
        elif choice == "My alerts":
            resident.my_alerts_page(user_id)
        elif choice == "Station history":
            resident.station_history_page(user_id)
    elif role == "OFFICER":
        if choice == "Add reading":
            officer.add_reading_page(user_id)
        elif choice == "Readings":
            officer.readings_page(user_id)
        elif choice == "Alerts":
            officer.alerts_page(user_id)
        elif choice == "Stations":
            officer.stations_page(user_id)
        elif choice == "Load report":
            officer.load_report_page(user_id)
    elif role == "ADMIN":
        if choice == "Users":
            admin.users_page(user_id)
        elif choice == "Thresholds":
            admin.thresholds_page(user_id)
        elif choice == "Audit log":
            admin.audit_log_page(user_id)
        elif choice == "Forecast":
            admin.forecast_page(user_id)


def _restore_session():
    """Keep the user logged in across a full page reload via a uid in the URL."""
    if "user_id" in st.session_state:
        return
    uid = st.query_params.get("uid")
    if not uid:
        return
    try:
        name, role = db.whoami(int(uid))
        st.session_state["user_id"] = int(uid)
        st.session_state["full_name"] = name
        st.session_state["role"] = role
    except Exception:
        st.query_params.clear()


# draws the whole page: restore the session, then either the login screen or the
# header, menu and selected page.
def main():
    _restore_session()
    if "user_id" not in st.session_state:
        login_view()
        return
    role = st.session_state["role"]
    name = str(st.session_state["full_name"])
    common.app_header(role, name)
    st.sidebar.markdown("### Menu")
    choice = st.sidebar.radio("Menu", MENUS[role], format_func=_menu_label,
                              label_visibility="collapsed")
    common.glossary_sidebar()
    if st.sidebar.button("Log out", icon=":material/logout:"):
        for key in ["user_id", "full_name", "role"]:
            st.session_state.pop(key, None)
        st.query_params.clear()
        st.rerun()
    route(role, choice, st.session_state["user_id"])


main()
import streamlit as st
import db
import ai
import pages_common as common
import pages_resident as resident
import pages_officer as officer
import pages_admin as admin

st.set_page_config(page_title="India Air Quality", layout="wide")

if "warmed" not in st.session_state:
    ai.warm_up()
    st.session_state["warmed"] = True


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


MENUS = {
    "RESIDENT": ["Stations", "My alerts", "Station history", "Insights", "Ask the data"],
    "OFFICER": ["Add reading", "Readings", "Alerts", "Stations", "Load report",
                "Insights", "Ask the data"],
    "ADMIN": ["Users", "Thresholds", "Audit log", "Forecast", "Insights", "Ask the data"],
}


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


def main():
    if "user_id" not in st.session_state:
        login_view()
        return
    role = st.session_state["role"]
    st.sidebar.write("Name: " + str(st.session_state["full_name"]))
    st.sidebar.write("Role: " + role)
    if st.sidebar.button("Logout"):
        for key in ["user_id", "full_name", "role"]:
            st.session_state.pop(key, None)
        st.rerun()
    choice = st.sidebar.radio("Menu", MENUS[role])
    common.glossary_sidebar()
    route(role, choice, st.session_state["user_id"])


main()
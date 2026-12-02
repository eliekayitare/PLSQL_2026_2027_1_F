"""Sign-in page: the only page a signed-out visitor can open."""

import streamlit as st

from database.auth import LoginError
from webapp.session import sign_in

st.title("Tactical Intelligence System", icon=":material/sports_soccer:")
st.caption("Football decision support: match data, squad management, predictions and a read-only AI assistant.")

notice = st.session_state.pop("tis_notice", None)
if notice:
    st.info(notice)

with st.form("login", enter_to_submit=True, width=420):
    username = st.text_input("Username", key="login_username", autocomplete="username")
    password = st.text_input("Password", type="password", key="login_password", autocomplete="current-password")
    submitted = st.form_submit_button("Sign in", type="primary", icon=":material/login:", width="stretch")

if submitted:
    if not username.strip() or not password:
        st.warning("Enter your username and password.")
    else:
        try:
            with st.spinner("Checking your credentials..."):
                sign_in(username, password)
        except LoginError as exc:
            # Oracle decided (ORA-20005 / 20006 / 20001); the message never says
            # whether the username exists
            st.error(str(exc), icon=":material/error:")
        else:
            st.rerun()

st.caption("Accounts are created by an administrator. Repeated failed attempts lock an account for a while "
           "(the limits are business rules an administrator can change).")

import streamlit as st
from dsms_app.db import get_packages


def render_auth():
    _, mid, _ = st.columns([1, 1.3, 1])
    with mid:
        if not st.session_state.register_mode:
            st.title("DSMS")
            st.caption("Driving School Management System")

            role_choice = st.radio("Sign in as", ["Student", "Teacher"], horizontal=True)
            with st.form("signin_form"):
                name_in = st.text_input("Full Name", placeholder="John Doe")
                pw_in = st.text_input("Password", type="password", placeholder="Enter password")
                submitted = st.form_submit_button("Sign In", type="primary", use_container_width=True)

            if submitted:
                if not name_in.strip():
                    st.error("Please enter your Full Name.")
                elif not pw_in:
                    st.error("Please enter your Password.")
                else:
                    st.session_state.role = role_choice
                    st.session_state.user_name = name_in.strip().title()
                    st.rerun()

            if st.button("Create an account", use_container_width=True):
                st.session_state.register_mode = True
                st.rerun()
        else:
            st.title("Create an account")
            reg_role = st.radio("Register as", ["Student", "Teacher"], horizontal=True)

            with st.form("register_form"):
                full_name = st.text_input("Full Name", placeholder="John Doe")
                national_id = st.text_input("National ID", placeholder="1199880012345678")

                c1, c2 = st.columns(2)
                c1.selectbox("Country", ["Rwanda", "Uganda", "Kenya", "Tanzania", "Other"])
                age = c2.number_input("Age", min_value=1, max_value=100, value=18)

                p1, p2 = st.columns(2)
                phone = p1.text_input("Phone Number", placeholder="+250 788 000 000")
                email = p2.text_input("Email", placeholder="john.doe@example.com")

                if reg_role == "Student":
                    st.selectbox("Training Package & Price", get_packages())
                else:
                    license_no = st.text_input("Instructor License No.", placeholder="RW-INST-2020-0012")

                pw1 = st.text_input("Password", type="password")
                pw2 = st.text_input("Confirm Password", type="password")
                reg_submitted = st.form_submit_button("Register", type="primary", use_container_width=True)

            if reg_submitted:
                if age < 18:
                    st.error("You must be above 18 years old to register.")
                elif not full_name.strip():
                    st.error("Please enter your Full Name.")
                elif not national_id.strip():
                    st.error("Please enter your National ID.")
                elif not phone.strip():
                    st.error("Please enter your Phone Number.")
                elif not email.strip():
                    st.error("Please enter your Email.")
                elif not pw1:
                    st.error("Please enter a Password.")
                elif pw1 != pw2:
                    st.error("Passwords do not match.")
                else:
                    st.session_state.role = reg_role
                    st.session_state.user_name = full_name.strip().title()
                    st.session_state.register_mode = False
                    st.rerun()

            if st.button("Back to Sign In", use_container_width=True):
                st.session_state.register_mode = False
                st.rerun()
"""Log-in and self-registration."""
import re

import streamlit as st

import ui
from dashboards.shared import districts
from db import act, call, query


def _hero():
    st.html(f"""<div class="sk-hero tall">{ui.icon("verified_user")}<div><h1>Shop confidently.<br>Sell responsibly.</h1>
      <p>SokoTrust is Rwanda's trusted marketplace and consumer protection platform.</p>
      <div class="points"><span>{ui.icon("verified")}Only sellers with a verified RDB licence can sell</span>
      <span>{ui.icon("speed")}Every seller has a public Trust Score</span>
      <span>{ui.icon("support_agent")}Complaints have deadlines: 72 hours and 15 days</span>
      <span>{ui.icon("smartphone")}Pay with MTN Mobile Money or Airtel Money</span></div></div></div>""")


def _login():
    with st.form("login"):
        u = st.text_input("Username")
        p = st.text_input("Password", type="password")
        if st.form_submit_button("Log in", type="primary", width="stretch"):
            ok, value = call("func", "SECURITY_PKG.LOGIN", u, p)
            if ok:
                info = query("SELECT full_name, roles FROM v_user_accounts WHERE user_id = :1", [value])
                st.session_state.update(user_id=int(value), full_name=info.full_name[0],
                                        roles=(info.roles[0] or "").split(","))
                st.rerun()
            st.error(value, icon=":material/error:")
    with st.expander("Demo accounts", icon=":material/key:"):
        st.markdown("Password for all: `Demo#2026`\n\n"
                    "- **Consumers:** `consumer1`, `consumer2`\n- **Sellers:** `kigali_crafts`, `nyamirambo_mart`\n"
                    "- **Officers:** `rdb_officer`, `compliance`, `rica_inspector`\n- **Administrator:** `admin`")


def _register():
    with st.form("register"):
        role = st.radio("I want to", ["CONSUMER", "SELLER"], horizontal=True,
                        format_func={"CONSUMER": "Shop", "SELLER": "Sell"}.get)
        c1, c2 = st.columns(2)
        full_name = c1.text_input("Full name")
        username = c2.text_input("Username")
        email = c1.text_input("E-mail")
        phone = c2.text_input("Phone (optional)", placeholder="+250788123456")
        d = districts()
        dist = c1.selectbox("District", d.district_id.tolist(), format_func=d.set_index("district_id").district_name.get)
        pwd = c2.text_input("Password", type="password", help="At least 8 characters, with letters and digits")
        if st.form_submit_button("Create account", type="primary", width="stretch"):
            if not all(v.strip() for v in (full_name, username, email, pwd)):
                st.error("Please fill in your name, username, e-mail and password.")
            elif not re.fullmatch(r"[^@\s]+@[^@\s]+\.[^@\s]+", email.strip()):
                st.error("Please enter a valid e-mail address.")
            elif phone.strip() and not re.fullmatch(r"\+?[0-9]{9,15}", phone.strip()):
                st.error("Please enter the phone number with digits only, for example +250788123456.")
            else:
                act("func", "SECURITY_PKG.REGISTER_USER", username, pwd, full_name, email, phone.strip() or None, role,
                    int(dist), success="Your account is ready. You can log in now.")


def page():
    flash = st.session_state.pop("flash", None)
    if flash:
        ui.banner("good", flash)
    left, right = st.columns([1.1, 1], gap="large")
    with left:
        _hero()
    with right:
        ui.title("Welcome to SokoTrust", "Log in or create an account to continue")
        tab_login, tab_reg = st.tabs(["Log in", "Create an account"])
        with tab_login:
            _login()
        with tab_reg:
            _register()

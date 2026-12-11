"""
SokoTrust - E-Commerce Consumer Protection & Compliance Monitoring System
Streamlit web application.   Run:  streamlit run app/app.py

The app is a thin client: it reads Oracle views and calls PL/SQL packages.
All business rules, role checks and account-status checks run in Oracle,
so a page shown here can never do more than the database allows.

  app.py        start, log-in check, choice of page
  layout.py     sidebar, top bar, notifications
  ui.py         reusable components (style.css has the styling)
  charts.py     charts
  db.py         Oracle access
  dashboards/   one file per role, plus shared screens
"""
import streamlit as st

import layout
import ui
from dashboards import administrator, auth, compliance_officer, consumer, rdb_officer, rica_inspector, seller
from db import conn

st.set_page_config(page_title="SokoTrust", page_icon=":material/verified_user:", layout="wide")

# Each module has PAGES (name, icon, subtitle, function) and notifications().
# A user only gets the pages of the roles Oracle returned at log-in.
DASHBOARDS = {"CONSUMER": consumer, "SELLER": seller, "RDB_OFFICER": rdb_officer,
              "COMPLIANCE_OFFICER": compliance_officer, "RICA_INSPECTOR": rica_inspector, "ADMIN": administrator}


def main():
    ui.style()
    try:
        conn()
    except Exception as e:
        ui.banner("bad", "SokoTrust cannot reach the Oracle database",
                  f"Check that Oracle is running and that SOKO_DB_DSN and SOKO_APP_PASSWORD are correct. Details: {e}")
        return
    if not st.session_state.get("user_id"):
        auth.page()
        return
    roles = [r for r in st.session_state.roles if r in DASHBOARDS]
    if not roles:
        ui.banner("warn", "Your account has no role", "Ask an administrator to give you access.")
        st.button("Log out", on_click=layout.log_out)
        return
    role, page = layout.sidebar(roles, lambda r: DASHBOARDS[r].PAGES)
    layout.topbar(role, page, DASHBOARDS[role].notifications())
    page[3]()


main()

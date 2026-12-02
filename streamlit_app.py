"""Tactical Intelligence System - Streamlit web app (Phase 11).

Run from the project root (venv active):
    streamlit run streamlit_app.py

Signed out: only the sign-in page exists. Signed in: the pages of the
user's role (webapp/navigation.py). Every write a page makes goes through
the user's own signed-in Oracle connection, where PL/SQL checks the role.
"""

import streamlit as st

from webapp.navigation import pages_for_role
from webapp.session import current_user, sign_out

st.set_page_config(page_title="Tactical Intelligence System", page_icon=":material/sports_soccer:",
                   layout="wide")

user = current_user()

if user is None:
    page = st.navigation([st.Page("app_pages/login.py", title="Sign in", icon=":material/login:",
                                  help="Sign in with your Tactical Intelligence System account.")],
                         position="hidden")
else:
    page = st.navigation({
        section: [st.Page(p.path, title=p.title, icon=p.icon, help=p.help) for p in pages]
        for section, pages in pages_for_role(user.role).items()
    })
    with st.sidebar:
        st.markdown(f"**{user.full_name}**")
        st.caption(user.username)
        st.badge(user.role, icon=":material/badge:",
                 color={"ADMIN": "violet", "COACH": "blue", "SCOUT": "green"}.get(user.role, "gray"))
        st.button("Sign out", icon=":material/logout:", on_click=sign_out, width="stretch")
    st.title(page.title, icon=page.icon)

page.run()

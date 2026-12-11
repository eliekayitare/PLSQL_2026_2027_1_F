"""Page frame shared by all six roles: sidebar menu, top bar, notifications and user menu."""
import streamlit as st

import ui
from db import cached

ROLE_LABEL = {"CONSUMER": "Consumer", "SELLER": "Seller", "RDB_OFFICER": "RDB Officer",
              "COMPLIANCE_OFFICER": "Compliance Officer", "RICA_INSPECTOR": "RICA Inspector", "ADMIN": "Administrator"}


def log_out():
    for k in list(st.session_state):      # cart, wishlist and the Oracle connections end with the session
        del st.session_state[k]


def sidebar(roles, pages_of):
    """Draw the menu. pages_of(role) lists (name, icon, subtitle, function). Returns (role, chosen page)."""
    with st.sidebar:
        ui.brand()
        role = roles[0]
        if len(roles) > 1:
            role = st.selectbox("Acting as", roles, format_func=ROLE_LABEL.get, key="acting_role")
        st.html(f'<div class="sk-role">{ROLE_LABEL[role]}</div>')
        pages = pages_of(role)
        current = next((p for p in pages if p[0] == st.session_state.get("page")), pages[0])
        with st.container(key="nav"):
            for page in pages:
                st.button(page[0], key=f"nav_{page[0]}", icon=f":material/{page[1]}:", width="stretch",
                          type="primary" if page is current else "secondary", on_click=ui.go, args=[page[0]])
            st.divider()
            st.button("Log out", key="side_logout", icon=":material/logout:", width="stretch", on_click=log_out)
    return role, current


def topbar(role, page, notes):
    """Page title, notifications and user menu. notes: list of (text, icon, page to open)."""
    with st.container(key="topbar"):
        left, *right = st.columns([7, 1.35, 1.1, 2.2] if role == "CONSUMER" else [7, 1.1, 2.2], vertical_alignment="center")
    with left:
        ui.title(page[0], page[2])
    if role == "CONSUMER":
        count = sum(st.session_state.get("cart", {}).values())
        right[0].button(f"Cart ({count})", icon=":material/shopping_cart:", on_click=ui.go, args=["My Cart"],
                        key="top_cart", width="stretch")
    with right[-2].popover(str(len(notes)), icon=":material/notifications:", width="stretch",
                           help="Notifications"):
        if not notes:
            st.write("You're all caught up.")
        for i, (text, icon, target) in enumerate(notes):
            st.button(text, key=f"note_{i}", icon=f":material/{icon}:", width="stretch", on_click=ui.go, args=[target])
    with right[-1].popover(st.session_state.full_name, icon=":material/account_circle:", width="stretch"):
        st.caption(f"Signed in as {st.session_state.full_name} ({ROLE_LABEL[role]})")
        if role in ("CONSUMER", "SELLER"):
            st.button("My Profile", key="menu_profile", icon=":material/person:", width="stretch",
                      on_click=ui.go, args=["My Profile"])
        st.button("Refresh data", key="menu_refresh", icon=":material/refresh:", width="stretch",
                  on_click=cached.clear, help="Lists are remembered for up to one minute")
        st.button("Log out", key="menu_logout", icon=":material/logout:", width="stretch", on_click=log_out)
    flash = st.session_state.pop("flash", None)
    if flash:
        ui.banner("good", flash)

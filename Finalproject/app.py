import streamlit as st
from dsms_app.ai_bubble import render_ai_bubble
from dsms_app.auth import render_auth
from dsms_app.portal import render_portal

st.set_page_config(page_title="DSMS Portal", layout="wide")

if "role" not in st.session_state:
    st.session_state.role = None
if "user_name" not in st.session_state:
    st.session_state.user_name = ""
if "register_mode" not in st.session_state:
    st.session_state.register_mode = False

if st.session_state.role is None:
    render_auth()
else:
    render_portal()

render_ai_bubble()
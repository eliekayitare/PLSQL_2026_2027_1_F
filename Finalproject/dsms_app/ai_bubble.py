import streamlit as st
from dsms_app.db import ask_ai


def render_ai_bubble():
    st.markdown(
        """
        <style>
            div[data-testid="stPopover"] { position: fixed; bottom: 20px; right: 24px; width: auto; z-index: 9999; }
            div[data-testid="stPopover"] > button { width: auto; border-radius: 999px; }
        </style>
        """,
        unsafe_allow_html=True,
    )
    with st.popover("DSMS AI"):
        st.markdown("**Ask DSMS AI**")
        q = st.text_input("Question", placeholder="e.g., Which students are high-risk?")
        if st.button("Ask", type="primary") and q.strip():
            st.code(ask_ai(q.strip()), language="text")
# FILE: app.py
# PROJECT: Verified Property and Broker Registry (INSY 8311)
# AUTHOR: Ineza Ange Promise (ID: 29803)
# PURPOSE: Lightweight UI with ZERO business logic in Python — delegates 100% of
#          validation, security, triggers, and auditing to Oracle PL/SQL packages.

import os
import oracledb
import pandas as pd
import streamlit as st
from ask_system_ai import ask_registry

DB_USER = os.getenv("ORACLE_USER", "lecturer")
DB_PASS = os.getenv("ORACLE_PASS", "AUCA2025")
DB_DSN  = os.getenv("ORACLE_DSN", "localhost:1521/XEPDB1")

def get_conn():
    return oracledb.connect(user=DB_USER, password=DB_PASS, dsn=DB_DSN)

st.set_page_config(page_title="Verified Property & Broker Registry", layout="wide")
st.title("Verified Property & Broker Registry (PL/SQL Backend)")

# Sidebar: Select active user directly from APP_USERS so you can test role/status security live
conn = get_conn()
users_df = pd.read_sql("""
    SELECT u.user_id, u.full_name || ' (' || r.role_name || ' - ' || u.status || ')' AS label
      FROM APP_USERS u
      JOIN ROLES r ON u.role_id = r.role_id
     ORDER BY u.user_id
""", conn)
conn.close()

selected_label = st.sidebar.selectbox("Active Session User", users_df["LABEL"])
active_user_id = int(users_df.loc[users_df["LABEL"] == selected_label, "USER_ID"].iloc[0])
st.sidebar.info(f"Session User ID: **{active_user_id}**\n\nAll role & rule checks run inside Oracle PL/SQL.")

tab1, tab2, tab3, tab4, tab5 = st.tabs([
    "Client: Verified Listings",
    "Broker: Create Listing",
    "Officer: Verify & Complaints",
    "Audit Log & Forecasts",
    "Ask Your System (AI)"
])

with tab1:
    st.subheader("Public Verified Listings (Only Officer-Approved Docs Visible)")
    conn = get_conn()
    df_listings = pd.read_sql("SELECT * FROM VW_PUBLIC_VERIFIED_LISTINGS", conn)
    conn.close()
    st.dataframe(df_listings, use_container_width=True)

with tab2:
    st.subheader("Create Property Listing (Calls pkg_property_registry.create_listing)")
    prop_id = st.number_input("Official Property ID", min_value=1, value=1, step=1)
    ask_price = st.number_input("Asking Price (GBP)", min_value=1000.0, value=250000.0, step=5000.0)
    if st.button("Submit New Listing"):
        try:
            conn = get_conn()
            cur = conn.cursor()
            out_lst = cur.var(oracledb.NUMBER)
            cur.callproc("pkg_property_registry.create_listing", [active_user_id, prop_id, ask_price, out_lst])
            st.success(f"Listing #{int(out_lst.getvalue())} created in PENDING_DOC status (hidden until document verified).")
        except oracledb.DatabaseError as e:
            st.error(f"Oracle PL/SQL Blocked Action:\n{e}")
        finally:
            cur.close()
            conn.close()

with tab3:
    st.subheader("Government Officer Governance (Calls pkg_property_registry)")
    col1, col2 = st.columns(2)

    with col1:
        st.markdown("**1. Verify / Reject Broker License**")
        b_id = st.number_input("Broker ID", min_value=1, value=1, step=1)
        b_dec = st.selectbox("Decision", ["VERIFIED", "REJECTED"])
        if st.button("Update Broker Status"):
            try:
                conn = get_conn()
                cur = conn.cursor()
                cur.callproc("pkg_property_registry.verify_broker", [b_id, active_user_id, b_dec])
                st.success(f"Broker #{b_id} updated to {b_dec} and logged to AUDIT_LOG.")
            except oracledb.DatabaseError as e:
                st.error(f"Oracle PL/SQL Blocked Action:\n{e}")
            finally:
                cur.close()
                conn.close()

    with col2:
        st.markdown("**2. Resolve Broker Complaint (3-Strike Trigger)**")
        c_id = st.number_input("Complaint ID", min_value=1, value=1, step=1)
        c_dec = st.selectbox("Resolution", ["UPHELD", "DISMISSED"])
        c_notes = st.text_input("Officer Notes", value="Verified complaint evidence.")
        if st.button("Resolve Complaint"):
            try:
                conn = get_conn()
                cur = conn.cursor()
                cur.callproc("pkg_property_registry.resolve_complaint", [c_id, active_user_id, c_dec, c_notes])
                st.success(f"Complaint #{c_id} marked {c_dec}. (3rd upheld complaint auto-suspends broker!)")
            except oracledb.DatabaseError as e:
                st.error(f"Oracle PL/SQL Blocked Action:\n{e}")
            finally:
                cur.close()
                conn.close()

with tab4:
    st.subheader("Audit Log (WHO, WHAT, WHEN)")
    conn = get_conn()
    df_audit = pd.read_sql("SELECT * FROM AUDIT_LOG ORDER BY audit_id DESC FETCH FIRST 25 ROWS ONLY", conn)
    df_fc = pd.read_sql("SELECT * FROM PRICE_FORECASTS FETCH FIRST 20 ROWS ONLY", conn)
    conn.close()
    st.dataframe(df_audit, use_container_width=True)

    st.subheader("ML Price Forecasts (Populated by forecast_and_charts.py)")
    st.dataframe(df_fc, use_container_width=True)

with tab5:
    st.subheader("Ask Your System (Read-Only AI Assistant)")
    question = st.text_input(
        "Ask about towns, average prices, property types, or broker risks:",
        value="Which towns have the highest average sale price and which brokers have complaints?"
    )
    if st.button("Ask Registry AI") and question:
        with st.spinner("Querying read-only Oracle views..."):
            st.write(ask_registry(question))
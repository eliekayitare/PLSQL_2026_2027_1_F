import streamlit as st
from db import (
    fetch_df,
    format_oracle_error,
    call_create_consultation,
    call_dispense_medicine,
    call_approve_requisition,
    ask_system_readonly,
)

st.set_page_config(
    page_title="RHF-MSTS | Rwanda National Health & Supply System",
    page_icon="🏥",
    layout="wide",
)

st.title("🏥 Rwanda National Health Facility & Medical Supply Tracking System (RHF-MSTS)")
st.caption("INSY 8311 Database Development with PL/SQL • Carmel Niyokwizigirwa (ID: 29559)")

with st.sidebar:
    st.header("🔐 Active Session & RBAC")
    users_df = fetch_df(
        """
        SELECT u.username, u.full_name, r.role_code, r.role_title, u.account_status
          FROM system_users u
          JOIN system_roles r ON u.role_id = r.role_id
         ORDER BY u.user_id
        """
    )
    user_options = users_df["USERNAME"].tolist()
    selected_user = st.selectbox("Select Application User", user_options, index=0)
    user_row = users_df[users_df["USERNAME"] == selected_user].iloc[0]

    st.info(
        f"**Name:** {user_row['FULL_NAME']}\n\n"
        f"**Role:** `{user_row['ROLE_CODE']}` ({user_row['ROLE_TITLE']})\n\n"
        f"**Status:** `{user_row['ACCOUNT_STATUS']}`"
    )
    st.markdown("---")
    st.markdown(
        "**Live Demo Tip:** Switch to `officer_suspended` (`INACTIVE`) or test cross-role actions "
        "to see PL/SQL `RAISE_APPLICATION_ERROR` rules and `AUDIT_LOG` entries fire live."
    )

kpi_fac = int(fetch_df("SELECT COUNT(*) AS cnt FROM health_facilities")["CNT"].iloc[0])
kpi_cons = int(fetch_df("SELECT COUNT(*) AS cnt FROM consultations")["CNT"].iloc[0])
kpi_low = int(fetch_df("SELECT COUNT(*) AS cnt FROM vw_pharmacy_stock_health WHERE stock_status <> 'ADEQUATE'")["CNT"].iloc[0])
kpi_alerts = int(fetch_df("SELECT COUNT(*) AS cnt FROM system_alerts WHERE is_resolved = 'N'")["CNT"].iloc[0])

c1, c2, c3, c4 = st.columns(4)
c1.metric("Clean Health Facilities", f"{kpi_fac:,}")
c2.metric("Total Consultations", f"{kpi_cons:,}")
c3.metric("Low / Out-of-Stock Lines", f"{kpi_low:,}")
c4.metric("Active Unresolved Alerts", f"{kpi_alerts:,}")

tab1, tab2, tab3, tab4, tab5 = st.tabs([
    "📊 National Overview & Alerts",
    "🩺 Clinical Consultations (BR-01, 03, 04, 05)",
    "💊 Pharmacy & Requisitions (BR-02, 06)",
    "🤖 Ask Your System (Read-Only AI)",
    "📜 Audit Trail & ETL Log",
])

with tab1:
    col_a, col_b = st.columns(2)
    with col_a:
        st.subheader("Facility Coverage & 60-Min Access by Province")
        df_cov = fetch_df(
            """
            SELECT province_name,
                   SUM(total_facilities) AS facilities,
                   SUM(hospital_count) AS hospitals,
                   SUM(health_center_count) AS health_centers,
                   ROUND(AVG(hospital_access_60m_pct), 1) AS avg_hosp_access_60m_pct
              FROM vw_facility_coverage_by_district
             GROUP BY province_name
             ORDER BY facilities DESC
            """
        )
        st.dataframe(df_cov, use_container_width=True, hide_index=True)

    with col_b:
        st.subheader("🚨 Active System Alerts (Trigger-Generated)")
        df_alerts = fetch_df(
            """
            SELECT alert_id, facility_name, medicine_or_area, alert_type, severity, alert_message, created_at
              FROM vw_system_alerts_summary
             WHERE is_resolved = 'N'
             ORDER BY created_at DESC
             FETCH FIRST 12 ROWS ONLY
            """
        )
        st.dataframe(df_alerts, use_container_width=True, hide_index=True)

    st.subheader("📈 Next-Month Demand Forecast vs. Live Stock (Phase 5 Write-Back)")
    df_fc = fetch_df("SELECT * FROM vw_shortage_forecast_risk ORDER BY projected_net_balance ASC")
    st.dataframe(df_fc, use_container_width=True, hide_index=True)

with tab2:
    st.subheader("Create Consultation via `PKG_CLINICAL.CREATE_CONSULTATION`")
    st.caption("Enforces BR-01 (Active Health Officer), BR-03 (Valid Vitals), BR-04 (Duplicate Visit Block), and Emergency Surge Trigger.")

    patients_df = fetch_df("SELECT patient_id, national_id_code || ' - ' || full_name AS label FROM patients ORDER BY patient_id FETCH FIRST 50 ROWS ONLY")
    facilities_df = fetch_df("SELECT DISTINCT fi.facility_id, hf.facility_name FROM facility_inventory fi JOIN health_facilities hf ON fi.facility_id = hf.facility_id ORDER BY hf.facility_name")

    with st.form("consultation_form"):
        f1, f2, f3 = st.columns(3)
        pat_label = f1.selectbox("Patient", patients_df["LABEL"].tolist())
        fac_label = f2.selectbox("Facility", facilities_df["FACILITY_NAME"].tolist())
        triage = f3.selectbox("Triage Priority", ["ROUTINE", "URGENT", "EMERGENCY"])

        v1, v2, v3, v4, v5 = st.columns(5)
        temp_c = v1.number_input("Temp (°C)", min_value=30.0, max_value=45.0, value=37.2, step=0.1)
        sys_bp = v2.number_input("Systolic BP", min_value=40, max_value=300, value=120)
        dia_bp = v3.number_input("Diastolic BP", min_value=20, max_value=200, value=80)
        hr_bpm = v4.number_input("Heart Rate", min_value=20, max_value=250, value=82)
        wait_m = v5.number_input("Wait (Mins)", min_value=0, max_value=600, value=25)

        d1, d2, d3 = st.columns(3)
        diag_code = d1.text_input("ICD-10 Diagnosis Code", value="B54")
        clin_notes = d2.text_input("Clinical Notes", value="Uncomplicated malaria screening and vitals check")
        presc_plan = d3.text_input("Prescribed Plan", value="Artemether-Lumefantrine 3-day course")

        finalize_chk = st.checkbox("Finalize consultation immediately (locks record under BR-05)")
        submitted_cons = st.form_submit_button("Submit Consultation to PL/SQL")

        if submitted_cons:
            pat_id = int(patients_df[patients_df["LABEL"] == pat_label]["PATIENT_ID"].iloc[0])
            fac_id = int(facilities_df[facilities_df["FACILITY_NAME"] == fac_label]["FACILITY_ID"].iloc[0])
            try:
                new_cons_id = call_create_consultation(
                    selected_user, pat_id, fac_id, triage, wait_m, temp_c, sys_bp, dia_bp, hr_bpm,
                    diag_code, clin_notes, presc_plan, finalize_chk
                )
                st.success(f"Consultation #{new_cons_id} created cleanly by `{selected_user}`!")
            except Exception as e:
                st.error(f"PL/SQL Business Rule Rejected Transaction: {format_oracle_error(e)}")

    st.subheader("Recent Consultations")
    df_recent_cons = fetch_df(
        """
        SELECT c.consultation_id, p.full_name AS patient, hf.facility_name,
               c.triage_priority, c.temp_celsius, c.wait_time_minutes, c.diagnosis_code, c.consultation_status, c.visit_timestamp
          FROM consultations c
          JOIN patients p ON c.patient_id = p.patient_id
          JOIN health_facilities hf ON c.facility_id = hf.facility_id
         ORDER BY c.consultation_id DESC
         FETCH FIRST 10 ROWS ONLY
        """
    )
    st.dataframe(df_recent_cons, use_container_width=True, hide_index=True)

with tab3:
    col_disp, col_req = st.columns(2)

    with col_disp:
        st.subheader("Dispense Medicine (`PKG_PHARMACY.DISPENSE_MEDICINE`)")
        st.caption("Enforces BR-02 (Never dispense above stock on hand) & fires Low/Out-of-Stock Alerts.")
        inv_df = fetch_df(
            """
            SELECT inventory_id, facility_id, medicine_id,
                   facility_name || ' | ' || generic_name || ' (' || quantity_on_hand || ' in stock)' AS label
              FROM vw_pharmacy_stock_health
             ORDER BY facility_name, generic_name
            """
        )
        cons_ids = fetch_df("SELECT consultation_id FROM consultations ORDER BY consultation_id DESC FETCH FIRST 25 ROWS ONLY")["CONSULTATION_ID"].tolist()

        with st.form("dispense_form"):
            inv_choice = st.selectbox("Facility & Medicine Stock Line", inv_df["LABEL"].tolist())
            cons_choice = st.selectbox("Consultation ID", cons_ids)
            qty_disp = st.number_input("Quantity to Dispense", min_value=1, max_value=5000, value=10)
            sub_disp = st.form_submit_button("Dispense Stock")

            if sub_disp:
                row = inv_df[inv_df["LABEL"] == inv_choice].iloc[0]
                try:
                    disp_id = call_dispense_medicine(
                        selected_user, int(cons_choice), int(row["FACILITY_ID"]), int(row["MEDICINE_ID"]), int(qty_disp)
                    )
                    st.success(f"Dispensation #{disp_id} recorded! Inventory deducted automatically.")
                except Exception as e:
                    st.error(f"PL/SQL Business Rule Rejected Dispensation: {format_oracle_error(e)}")

    with col_req:
        st.subheader("Approve Stock Requisition (`PKG_PHARMACY.APPROVE_STOCK_REQUISITION`)")
        st.caption("Enforces BR-06 (Only `PHARMACY_MANAGER` / `SYSTEM_ADMIN` can approve restocks).")
        req_df = fetch_df(
            """
            SELECT r.requisition_id, hf.facility_name, m.generic_name, r.quantity_requested, r.requisition_status
              FROM stock_requisitions r
              JOIN health_facilities hf ON r.facility_id = hf.facility_id
              JOIN medicines m ON r.medicine_id = m.medicine_id
             ORDER BY r.requisition_id DESC
            """
        )
        st.dataframe(req_df, use_container_width=True, hide_index=True)

        pending_reqs = req_df[req_df["REQUISITION_STATUS"] == "PENDING"]
        if not pending_reqs.empty:
            with st.form("req_form"):
                req_id = st.selectbox("Pending Requisition ID", pending_reqs["REQUISITION_ID"].tolist())
                remarks = st.text_input("Approval Remarks", value="Verified and approved for immediate facility restock")
                sub_req = st.form_submit_button("Approve Requisition")

                if sub_req:
                    try:
                        call_approve_requisition(selected_user, int(req_id), remarks)
                        st.success(f"Requisition #{req_id} approved by `{selected_user}`!")
                    except Exception as e:
                        st.error(f"PL/SQL RBAC Rule Rejected Approval: {format_oracle_error(e)}")
        else:
            st.info("No PENDING requisitions remaining.")

    st.subheader("Live Facility Inventory Health")
    st.dataframe(fetch_df("SELECT * FROM vw_pharmacy_stock_health ORDER BY quantity_on_hand ASC"), use_container_width=True, hide_index=True)

with tab4:
    st.subheader("🤖 Ask Your System (Connected Strictly as `RHF_AI_READONLY`)")
    st.caption("Queries only the 6 read-only analytical views (`VW_*`). Refuses out-of-scope questions without fabricating data.")

    sample_q = st.selectbox(
        "Quick Sample Questions (or type any custom question below):",
        [
            "What is the average waiting time and total visits by triage priority?",
            "Which facilities have low stock or out-of-stock medicines?",
            "Which medicines have predicted demand shortages next month?",
            "Show health facility coverage and 60-minute hospital access by province.",
            "What active system alerts are currently unresolved?",
            "What was the weather rainfall in Kigali yesterday? (Out-of-scope test)",
        ],
    )
    user_question = st.text_input("Enter your natural-language question:", value=sample_q)

    if st.button("Ask RHF-MSTS AI", type="primary"):
        sql_used, result_df, status_msg = ask_system_readonly(user_question)
        if result_df is None and sql_used is None:
            st.warning(status_msg)
        else:
            st.success(status_msg)
            if sql_used:
                with st.expander("View Generated Read-Only SQL (`RHF_AI_READONLY`)"):
                    st.code(sql_used, language="sql")
            if result_df is not None and not result_df.empty:
                st.dataframe(result_df, use_container_width=True, hide_index=True)

with tab5:
    st.subheader("📜 Application-Level Audit Trail (`AUDIT_LOG`)")
    st.caption("Captures exact application username (`APP_USERNAME`), table name, action, and before/after values.")
    df_audit = fetch_df(
        """
        SELECT *
          FROM audit_log
         ORDER BY 1 DESC
         FETCH FIRST 20 ROWS ONLY
        """
    )
    st.dataframe(df_audit, width="stretch", hide_index=True)

    st.subheader("🧹 ETL Data Cleaning & Rejection Summary (`ETL_REJECTED_ROWS`)")
    df_etl = fetch_df(
        """
        SELECT *
          FROM etl_rejected_rows
         ORDER BY 1 DESC
         FETCH FIRST 20 ROWS ONLY
        """
    )
    st.dataframe(df_etl, width="stretch", hide_index=True)
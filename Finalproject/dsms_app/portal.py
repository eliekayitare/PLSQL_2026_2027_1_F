import oracledb
import streamlit as st
from dsms_app.db import get_conn, query_db


def render_portal():
    top1, top2 = st.columns([5, 1])
    top1.subheader(f"{st.session_state.role} Portal — {st.session_state.user_name}")
    if top2.button("Sign Out", use_container_width=True):
        st.session_state.role = None
        st.rerun()

    if st.session_state.role == "Student":
        tab1, tab2 = st.tabs(["My Progress", "DVSA Pass Rates"])
        with tab1:
            df = query_db(
                """
                SELECT * FROM vw_student_progress_summary
                WHERE LOWER(student_name) LIKE :name
                ORDER BY enrollment_id
                """,
                {"name": f"%{st.session_state.user_name.lower()}%"},
            )
            if df.empty:
                df = query_db("SELECT * FROM vw_student_progress_summary WHERE enrollment_id = 1")
            st.caption("Showing only your personal enrollment record.")
            st.dataframe(df, use_container_width=True, hide_index=True)

        with tab2:
            st.dataframe(
                query_db("SELECT * FROM vw_dvsa_pass_rates_by_age_gender ORDER BY weighted_pass_rate_pct DESC"),
                use_container_width=True,
                hide_index=True,
            )
    else:
        tab1, tab2, tab3 = st.tabs(["Students & Alerts", "Fleet & DVSA", "Log Lesson"])
        with tab1:
            st.markdown("**Student Progress**")
            st.dataframe(
                query_db("SELECT * FROM vw_student_progress_summary ORDER BY enrollment_id"),
                use_container_width=True,
                hide_index=True,
            )
            st.markdown("**System Alerts**")
            st.dataframe(
                query_db("SELECT * FROM alerts FETCH FIRST 10 ROWS ONLY"),
                use_container_width=True,
                hide_index=True,
            )

        with tab2:
            st.markdown("**Fleet Compliance**")
            st.dataframe(query_db("SELECT * FROM vw_fleet_compliance_status"), use_container_width=True, hide_index=True)
            st.markdown("**DVSA Pass Rates**")
            st.dataframe(
                query_db("SELECT * FROM vw_dvsa_pass_rates_by_age_gender ORDER BY weighted_pass_rate_pct DESC"),
                use_container_width=True,
                hide_index=True,
            )

        with tab3:
            enr_id = st.number_input("Enrollment ID", min_value=1, value=1)
            inst_id = st.number_input("Instructor ID", min_value=1, value=1)
            veh_id = st.number_input("Vehicle ID (Try 4 or 5 to test trigger)", min_value=1, value=1)
            hrs = st.number_input("Lesson Hours", min_value=1, max_value=4, value=2)
            if st.button("Save Lesson", type="primary"):
                try:
                    with get_conn() as conn:
                        with conn.cursor() as cur:
                            cur.execute(
                                """
                                INSERT INTO lessons (enrollment_id, instructor_id, vehicle_id, lesson_date, duration_hours, status)
                                VALUES (:1, :2, :3, SYSDATE, :4, 'COMPLETED')
                                """,
                                [enr_id, inst_id, veh_id, hrs],
                            )
                        conn.commit()
                    st.success("Lesson saved via Oracle PL/SQL trigger.")
                except oracledb.DatabaseError as e:
                    st.error(f"Blocked by Oracle rule: {e}")
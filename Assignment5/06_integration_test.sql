-- =============================================================================
-- SCRIPT  : 06_integration_test.sql
-- PURPOSE : Phase 5.1 - End-to-End Package Integration Test Suite (P1-P15)
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- -----------------------------------------------------------------------------
-- TEST P14 (Run separately first to screenshot PLS-00302, then keep commented):
-- BEGIN
--     DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /
-- -----------------------------------------------------------------------------

DECLARE
    v_msg         VARCHAR2(200);
    v_p1_enr_id   ENROLLMENTS.enrollment_id%TYPE;
    v_old_gpa     STUDENTS.gpa%TYPE;
    v_new_gpa     STUDENTS.gpa%TYPE;
    v_enr_cnt     NUMBER;
    v_log_cnt     NUMBER;
BEGIN
    -- Reset session counters before starting test run
    registrar_pkg.reset_session;

    -- Prepare test initial conditions
    UPDATE STUDENTS SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE COURSES  SET max_students = 3     WHERE course_id = 115;

    -- P1: Enroll 1010 in 103 (by ID)
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('[P1]  ' || v_msg);

    -- P2: Enroll 1001 in 'CS101' (by course code -> ALREADY ENROLLED)
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('[P2]  ' || v_msg);

    -- P3: Enroll 1016 in 'CS501' (GPA TOO LOW)
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('[P3]  ' || v_msg);

    -- P4: Enroll 1049 in 104 (STUDENT NOT ACTIVE)
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('[P4]  ' || v_msg);

    -- P5: Enroll 1020 in 'ENG101' (course 115 -> COURSE FULL)
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('[P5]  ' || v_msg);

    -- P6: Enroll 1030 in 'XX999' (COURSE NOT FOUND)
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('[P6]  ' || v_msg);

    -- P7: Overloaded seats_left(103) and seats_left('CS202')
    DBMS_OUTPUT.PUT_LINE('[P7]  seats_left(103)=' || reg_util_pkg.seats_left(103) ||
                         ' | seats_left(''CS202'')=' || reg_util_pkg.seats_left('CS202'));

    -- P8: Find P1 enrollment_id dynamically and record score 87.3
    SELECT enrollment_id
    INTO v_p1_enr_id
    FROM ENROLLMENTS
    WHERE student_id = 1010 AND course_id = 103;

    registrar_pkg.record_score(v_p1_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('[P8]  ' || v_msg);

    -- P9: Invalid score 105 for enrollment 5
    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('[P9]  ' || v_msg);

    -- P10: Recalculate GPA for student 1010
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('[P10] GPA 1010: ' || TO_CHAR(v_old_gpa, '0.00') ||
                         ' -> ' || TO_CHAR(v_new_gpa, '0.00'));

    -- P11: Formatted tuition for 1001 and 1010
    DBMS_OUTPUT.PUT_LINE('[P11] Tuition 1001: ' ||
                         reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) ||
                         ' | Tuition 1010: ' ||
                         reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    -- P12: Print session summary before ROLLBACK
    DBMS_OUTPUT.PUT_LINE('[P12] Session summary before ROLLBACK:');
    registrar_pkg.print_session_summary;

    -- P13: Reset session and print summary
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('[P13] Session summary after reset_session:');
    registrar_pkg.print_session_summary;

    -- P15: Rollback all DML changes and verify database state
    ROLLBACK;

    SELECT COUNT(*) INTO v_enr_cnt FROM ENROLLMENTS;
    SELECT COUNT(*) INTO v_log_cnt FROM REGISTRAR_LOG;

    DBMS_OUTPUT.PUT_LINE('[P15] After ROLLBACK -> ENROLLMENTS: ' || v_enr_cnt ||
                         ' | REGISTRAR_LOG: ' || v_log_cnt);
END;
/
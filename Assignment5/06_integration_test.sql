-- ============================================================
-- SCRIPT: 06_integration_test.sql
-- PROJECT: Registrar Module 2.0 - Packages
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 5 (Task 5.1) - Integration Test Suite (P1 - P15)
-- ============================================================

SET SERVEROUTPUT ON;

-- ------------------------------------------------------------
-- Main Transactional Test Block (P1 - P13 & P15)
-- ------------------------------------------------------------
DECLARE
    v_msg           VARCHAR2(200);
    v_p1_enr_id     enrollments.enrollment_id%TYPE;
    v_seats_id      NUMBER;
    v_seats_code    NUMBER;
    v_old_gpa       students.gpa%TYPE;
    v_new_gpa       students.gpa%TYPE;
    v_tuition_1001  NUMBER;
    v_tuition_1010  NUMBER;
    v_base_log_cnt  NUMBER;
    v_final_enr_cnt NUMBER;
    v_final_log_cnt NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('================================================================================');
    DBMS_OUTPUT.PUT_LINE('          REGISTRAR MODULE 2.0 - INTEGRATION TEST SUITE (P1 - P15)              ');
    DBMS_OUTPUT.PUT_LINE('================================================================================');

    -- Capture baseline log count
    SELECT COUNT(*) INTO v_base_log_cnt FROM registrar_log;

    -- Reset session counters so counts reflect only this integration run
    registrar_pkg.reset_session;

    -- Prepare test conditions
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses SET max_students = 3 WHERE course_id = 115;

    -- P1: Enroll 1010 in 103 (by course_id)
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('[P1]  ' || v_msg);

    -- P2: Enroll 1001 in 'CS101' (by course_code - Already enrolled)
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('[P2]  ' || v_msg);

    -- P3: Enroll 1016 in 'CS501' (500-level GPA check)
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('[P3]  ' || v_msg);

    -- P4: Enroll 1049 in 104 (Suspended student)
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('[P4]  ' || v_msg);

    -- P5: Enroll 1020 in 'ENG101' (Course 115 full at max_students = 3)
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('[P5]  ' || v_msg);

    -- P6: Enroll 1030 in 'XX999' (Non-existent course code)
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('[P6]  ' || v_msg);

    -- P7: Overloaded reg_util_pkg.seats_left(103) vs seats_left('CS202')
    v_seats_id   := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('[P7]  seats_left(103) = ' || v_seats_id || ' | seats_left(''CS202'') = ' || v_seats_code);

    -- P8: Record score 87.3 for P1 enrollment (find ID dynamically via SQL)
    SELECT enrollment_id
    INTO v_p1_enr_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103;

    registrar_pkg.record_score(v_p1_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('[P8]  (Enrollment ID ' || v_p1_enr_id || ') -> ' || v_msg);

    -- P9: Record invalid score 105 for enrollment 5
    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('[P9]  ' || v_msg);

    -- P10: Recalculate GPA of student 1010
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('[P10] GPA of 1010: ' || TO_CHAR(v_old_gpa, 'FM990.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM990.00'));

    -- P11: Tuition calculation for 1001 and 1010
    v_tuition_1001 := report_pkg.tuition_for_student(1001);
    v_tuition_1010 := report_pkg.tuition_for_student(1010);
    DBMS_OUTPUT.PUT_LINE('[P11] Tuition 1001: ' || reg_util_pkg.format_rwf(v_tuition_1001) ||
                         ' | Tuition 1010: ' || reg_util_pkg.format_rwf(v_tuition_1010));

    -- P12: Print session summary before reset
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '[P12] Session Summary (Before Reset):');
    registrar_pkg.print_session_summary;

    -- P13: Reset session and verify counters are 0
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '[P13] Session Summary (After reset_session):');
    registrar_pkg.print_session_summary;

    -- P15: Rollback transaction and verify database state
    ROLLBACK;

    SELECT COUNT(*) INTO v_final_enr_cnt FROM enrollments;
    SELECT COUNT(*) INTO v_final_log_cnt FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || '[P15] After ROLLBACK -> Enrollments: ' || v_final_enr_cnt ||
                         ' | Log Rows: ' || v_final_log_cnt || ' (Baseline: ' || v_base_log_cnt || ')');
    DBMS_OUTPUT.PUT_LINE('================================================================================');
END;
/

-- ------------------------------------------------------------
-- README Question 3 Verification: Session state after ROLLBACK
-- Run a test action, ROLLBACK, then call print_session_summary
-- ------------------------------------------------------------
DECLARE
    v_dummy VARCHAR2(200);
BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.enroll_student(1001, 'CS101', v_dummy); -- increments rejected counter to 1
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE(CHR(10) || '--- README Q3 Check: print_session_summary right after ROLLBACK ---');
    registrar_pkg.print_session_summary;
END;
/

-- ------------------------------------------------------------
-- Test P14: Encapsulation Verification (PLS-00302)
-- Instructions: Uncomment the block below, run it to see the error message
-- the PLS-00302 compilation error, then re-comment it out.
-- ------------------------------------------------------------
/*
DECLARE
    v_res VARCHAR2(50);
BEGIN
    v_res := registrar_pkg.can_enroll(1010, 103);
END;
/
*/
-- ============================================================================
-- FILE: 06_integration_test.sql
-- Purpose: End-to-end integration test suite (P1-P15) in a single transaction
--          followed by ROLLBACK verification and README Q3 session check.
-- Author : Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

SET SERVEROUTPUT ON;

DECLARE
    v_msg         VARCHAR2(400);
    v_old_gpa     NUMBER;
    v_new_gpa     NUMBER;
    v_p1_enr_id   NUMBER;
    v_seats_id    NUMBER;
    v_seats_code  NUMBER;
BEGIN
    -- Reset counters cleanly before starting test cases P1-P15
    registrar_pkg.reset_session;

    -- Prepare test conditions within this transaction
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id = 115;

    -- P1: enroll_student(1010, 103, ...)
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1 : ' || v_msg);

    -- P2: enroll_student(1001, 'CS101', ...)
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2 : ' || v_msg);

    -- P3: enroll_student(1016, 'CS501', ...)
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3 : ' || v_msg);

    -- P4: enroll_student(1049, 104, ...)
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4 : ' || v_msg);

    -- P5: enroll_student(1020, 'ENG101', ...)
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5 : ' || v_msg);

    -- P6: enroll_student(1030, 'XX999', ...)
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6 : ' || v_msg);

    -- P7: reg_util_pkg.seats_left(103) and seats_left('CS202')
    v_seats_id   := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('P7 : seats_left(103)=' || v_seats_id || ', seats_left(''CS202'')=' || v_seats_code);

    -- P8: record_score(P1 enrollment, 87.3, ...) -> dynamically fetch P1 enrollment_id
    SELECT enrollment_id
      INTO v_p1_enr_id
      FROM enrollments
     WHERE student_id = 1010
       AND course_id  = 103;

    registrar_pkg.record_score(v_p1_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8 : ' || v_msg);

    -- P9: record_score(5, 105, ...)
    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('P9 : ' || v_msg);

    -- P10: recalculate_gpa(1010, ...)
    registrar_pkg.recalculate_gpa(1010, v_msg, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10: ' || v_msg);

    -- P11: report_pkg.tuition_for_student(1001) and (1010)
    DBMS_OUTPUT.PUT_LINE('P11: 1001 -> ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
                         || ' | 1010 -> ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    -- P12: print_session_summary
    DBMS_OUTPUT.PUT_LINE('P12:');
    registrar_pkg.print_session_summary;

    -- P13: reset_session, then print_session_summary
    DBMS_OUTPUT.PUT_LINE('P13:');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;

    -- P14: Private routine visibility test (uncomment once to screenshot PLS-00302, then re-comment)
    -- v_msg := registrar_pkg.can_enroll(1010, 103);
END;
/

-- P15: Rollback all test DML and verify database state
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS test_logs_remaining      FROM registrar_log WHERE TRUNC(logged_at) = TRUNC(SYSDATE);

-- README Question 3 verification: check session state after ROLLBACK
BEGIN
    DBMS_OUTPUT.PUT_LINE('Post-ROLLBACK session summary:');
    registrar_pkg.print_session_summary;
END;
/
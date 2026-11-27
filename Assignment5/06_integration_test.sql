-- ============================================================================
-- SCRIPT: 06_integration_test.sql
-- PHASE : Phase 5.1 - Integration test (one transaction, ROLLBACK at the end)
-- Author: Hirwa Elysee | ID: 29058
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
    v_msg            VARCHAR2(400);
    v_enroll_id      NUMBER;
    v_old_gpa        NUMBER;
    v_new_gpa        NUMBER;
    v_seats_id       NUMBER;
    v_seats_code     NUMBER;
    v_score_before   NUMBER;
    v_score_after    NUMBER;
    v_enroll_before  NUMBER;
    v_enroll_after   NUMBER;
    v_last_log_id    NUMBER;
    v_test_log_rows  NUMBER;
BEGIN
    -- remember the state before the test (used for P15)
    SELECT COUNT(*) INTO v_enroll_before FROM enrollments;
    SELECT NVL(MAX(log_id), 0) INTO v_last_log_id FROM registrar_log;

    -- start the test with clean counters (in case the package was already
    -- used earlier in this session)
    registrar_pkg.reset_session;

    DBMS_OUTPUT.PUT_LINE('=============== INTEGRATION TEST ===============');
    DBMS_OUTPUT.PUT_LINE('Enrollments before test: ' || v_enroll_before);

    -- test conditions
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

    -- P1 to P6: enrollments
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1 : ' || v_msg);

    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2 : ' || v_msg);

    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3 : ' || v_msg);

    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4 : ' || v_msg);

    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5 : ' || v_msg);

    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6 : ' || v_msg);

    -- P7: both versions of seats_left
    v_seats_id   := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('P7 : seats_left(103) = ' || v_seats_id
                         || ', seats_left(''CS202'') = ' || v_seats_code);

    -- P8: score on the enrollment created in P1 (found with SQL)
    SELECT enrollment_id
      INTO v_enroll_id
      FROM enrollments
     WHERE student_id = 1010
       AND course_id  = 103;

    registrar_pkg.record_score(v_enroll_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8 : enrollment ' || v_enroll_id || ' -> ' || v_msg);

    -- P9: invalid score, the stored score must not change
    SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
    registrar_pkg.record_score(5, 105, v_msg);
    SELECT score INTO v_score_after FROM enrollments WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('P9 : ' || v_msg || ' (score before ' || v_score_before
                         || ', after ' || v_score_after || ')');

    -- P10: GPA of student 1010
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> '
                         || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- P11: tuition
    DBMS_OUTPUT.PUT_LINE('P11: 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
                         || ', 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    -- P12: session summary
    DBMS_OUTPUT.PUT_LINE('P12: session summary');
    registrar_pkg.print_session_summary;

    -- undo everything the test did
    ROLLBACK;

    -- P15: prove the data is back
    SELECT COUNT(*) INTO v_enroll_after FROM enrollments;
    SELECT COUNT(*) INTO v_test_log_rows FROM registrar_log WHERE log_id > v_last_log_id;
    DBMS_OUTPUT.PUT_LINE('P15: enrollments after ROLLBACK = ' || v_enroll_after
                         || ' (before test: ' || v_enroll_before || ')'
                         || ', test rows in REGISTRAR_LOG = ' || v_test_log_rows);

    -- README question 3: summary again after ROLLBACK, before reset_session
    DBMS_OUTPUT.PUT_LINE('After ROLLBACK, before reset_session:');
    registrar_pkg.print_session_summary;

    -- P13: reset, then summary again
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('P13: after reset_session');
    registrar_pkg.print_session_summary;
END;
/

-- ============================================================================
-- P14: can_enroll is private, so calling it from outside must fail with
-- PLS-00302: component 'CAN_ENROLL' must be declared.
-- (I ran it once for the screenshot, then commented it out.)
-- ============================================================================
-- DECLARE
--     v_result VARCHAR2(50);
-- BEGIN
--     v_result := registrar_pkg.can_enroll(1010, 103);
-- END;
-- /

-- ============================================================================
-- P15 with plain SQL: the test left nothing behind
-- ============================================================================
SELECT COUNT(*) AS enrollment_rows FROM enrollments;

SELECT COUNT(*) AS test_log_rows
  FROM registrar_log
 WHERE logged_at >= TRUNC(SYSDATE);

SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;
SELECT COUNT(*) AS enrollment_1010_103 FROM enrollments WHERE student_id = 1010 AND course_id = 103;

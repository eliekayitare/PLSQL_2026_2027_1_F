-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Author : HABYARIMANA NSHUTI Remy
-- ID     : 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- University: Adventist University of Central Africa (AUCA)
-- Database: Oracle SQL / XEPDB1
-- ============================================================

-- PHASE 5.1: INTEGRATION TEST
-- IMPORTANT: Run this entire file in one SQL Developer worksheet/session.
-- The transaction is rolled back at the end as required by the assignment.

SET SERVEROUTPUT ON;
SET DEFINE OFF;

DECLARE
    v_message VARCHAR2(400);
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
    v_enrollment_id NUMBER;
    v_before NUMBER;
    v_after NUMBER;
    v_log_count NUMBER;
BEGIN
    -- Prepare test conditions inside this transaction.
    UPDATE STUDENTS SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE COURSES SET max_students = 3 WHERE course_id = 115;

    DBMS_OUTPUT.PUT_LINE('P1: enroll_student(1010, 103)');
    registrar_pkg.enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    SELECT MAX(enrollment_id) INTO v_enrollment_id
    FROM ENROLLMENTS
    WHERE student_id = 1010 AND course_id = 103;
    DBMS_OUTPUT.PUT_LINE('P1 enrollment ID: ' || v_enrollment_id);

    DBMS_OUTPUT.PUT_LINE('P2: enroll_student(1001, CS101)');
    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    DBMS_OUTPUT.PUT_LINE('P3: enroll_student(1016, CS501)');
    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    DBMS_OUTPUT.PUT_LINE('P4: enroll_student(1049, 104)');
    registrar_pkg.enroll_student(1049, 104, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    DBMS_OUTPUT.PUT_LINE('P5: enroll_student(1020, ENG101)');
    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    DBMS_OUTPUT.PUT_LINE('P6: enroll_student(1030, XX999)');
    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    DBMS_OUTPUT.PUT_LINE('P7 seats_left by ID/code: ' ||
        reg_util_pkg.seats_left(103) || ' / ' ||
        reg_util_pkg.seats_left('CS202'));

    DBMS_OUTPUT.PUT_LINE('P8: record_score(P1, 87.3)');
    registrar_pkg.record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);

    DBMS_OUTPUT.PUT_LINE('P9: record_score(5, 105)');
    SELECT score INTO v_before FROM ENROLLMENTS WHERE enrollment_id = 5;
    registrar_pkg.record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE(v_message);
    SELECT score INTO v_after FROM ENROLLMENTS WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('Score unchanged: ' ||
        CASE WHEN NVL(v_before, -1) = NVL(v_after, -1) THEN 'YES' ELSE 'NO' END);

    DBMS_OUTPUT.PUT_LINE('P10: recalculate_gpa(1010)');
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('GPA: ' || v_old_gpa || ' -> ' || v_new_gpa);

    DBMS_OUTPUT.PUT_LINE('P11: tuition for 1001 and 1010');
    DBMS_OUTPUT.PUT_LINE('1001: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)));
    DBMS_OUTPUT.PUT_LINE('1010: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

    DBMS_OUTPUT.PUT_LINE('P12: session summary');
    registrar_pkg.print_session_summary;

    DBMS_OUTPUT.PUT_LINE('P13: reset session');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;

    -- P14 is intentionally a commented-out negative compilation test.
    -- Uncomment and execute separately to capture PLS-00302:
    -- BEGIN
    --   DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
    -- END;
    -- /

    -- P15: rollback all table changes and audit/log inserts from this test.
    ROLLBACK;

    SELECT COUNT(*) INTO v_after FROM ENROLLMENTS;
    SELECT COUNT(*) INTO v_log_count
    FROM REGISTRAR_LOG
    WHERE details LIKE 'Enrolled:%'
       OR details LIKE 'Rejected:%'
       OR details LIKE 'Score saved:%'
       OR details LIKE 'GPA changed%';

    DBMS_OUTPUT.PUT_LINE('P15 enrollments after rollback: ' || v_after);
    DBMS_OUTPUT.PUT_LINE('P15 matching log rows after rollback: ' || v_log_count);
END;
/

-- Verify rollback results independently.
SELECT COUNT(*) AS enrollment_rows_after_rollback FROM ENROLLMENTS;
SELECT COUNT(*) AS registrar_log_rows_after_rollback FROM REGISTRAR_LOG;

-- README question 3 guidance:
-- ROLLBACK reverses table changes, but package variables are session memory.
-- Therefore session counters do not automatically return to their old values.
-- The counters remain as they were at the time of rollback unless reset_session
-- was called. In this script P13 resets them before rollback.

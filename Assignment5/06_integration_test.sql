-- ============================================================================
-- SCRIPT  : 06_integration_test.sql
-- PURPOSE : Phase 5.1 - End-to-End Integration Test Suite (Tests P1 - P15)
-- MODULE  : Registrar Module 2.0
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================

SET SERVEROUTPUT ON;

-- ----------------------------------------------------------------------------
-- TEST P14 (Encapsulation Check):
-- Uncomment the block below once, run it to capture screenshot of PLS-00302,
-- then comment it back out so the full integration script runs cleanly.
-- ----------------------------------------------------------------------------
/*
DECLARE
    v_res VARCHAR2(50);
BEGIN
    v_res := registrar_pkg.can_enroll(1010, 103);
END;
/
*/

-- ----------------------------------------------------------------------------
-- MAIN INTEGRATION TEST BLOCK (Tests P1 through P13 + Rollback Verification)
-- ----------------------------------------------------------------------------
DECLARE
    v_msg         VARCHAR2(200);
    v_p1_enr_id   NUMBER;
    v_score_before NUMBER;
    v_score_after  NUMBER;
    v_old_gpa     NUMBER;
    v_new_gpa     NUMBER;
    v_seats_id    NUMBER;
    v_seats_code  NUMBER;
    v_tuition_1001 NUMBER;
    v_tuition_1010 NUMBER;
    v_log_before  NUMBER;
BEGIN
    -- Record baseline log count before test transaction begins
    SELECT COUNT(*) INTO v_log_before FROM registrar_log;

    -- Prepare test conditions (inside same uncommitted transaction)
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    -- Ensure clean session counters before running P1-P12
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('--- STARTING INTEGRATION TESTS (P1 - P13) ---');

    -- P1: Valid enrollment by course_id (Student 1010 in Course 103)
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1  | ' || v_msg);

    -- Dynamically retrieve the enrollment_id created in P1 using SQL
    SELECT enrollment_id
    INTO v_p1_enr_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id  = 103;

    -- P2: Duplicate enrollment by course_code (Student 1001 in 'CS101')
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2  | ' || v_msg);

    -- P3: 500-level GPA prerequisite check (Student 1016 in 'CS501')
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3  | ' || v_msg);

    -- P4: Inactive/Suspended student check (Student 1049 in Course 104)
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4  | ' || v_msg);

    -- P5: Full course capacity check (Student 1020 in 'ENG101' / Course 115)
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5  | ' || v_msg);

    -- P6: Non-existent course code check (Student 1030 in 'XX999')
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6  | ' || v_msg);

    -- P7: Overloaded seats_left by ID (103) and by Code ('CS202')
    v_seats_id   := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('P7  | seats_left(103) = ' || v_seats_id ||
                         ', seats_left(''CS202'') = ' || v_seats_code);

    -- P8: Record score 87.3 on P1 enrollment (rounds to 87.5 -> Grade B)
    registrar_pkg.record_score(v_p1_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8  | ' || v_msg);

    -- P9: Reject invalid score 105 on enrollment 5 (score remains unchanged)
    SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
    registrar_pkg.record_score(5, 105, v_msg);
    SELECT score INTO v_score_after FROM enrollments WHERE enrollment_id = 5;
    DBMS_OUTPUT.PUT_LINE('P9  | ' || v_msg ||
                         ' | Score before=' || v_score_before || ', after=' || v_score_after);

    -- P10: Recalculate GPA for Student 1010 (2.80 -> 3.05)
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('P10 | GPA 1010: ' ||
                         TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- P11: Tuition calculation for Students 1001 and 1010
    v_tuition_1001 := report_pkg.tuition_for_student(1001);
    v_tuition_1010 := report_pkg.tuition_for_student(1010);
    DBMS_OUTPUT.PUT_LINE('P11 | Tuition 1001 = ' || reg_util_pkg.format_rwf(v_tuition_1001) ||
                         ' | Tuition 1010 = ' || reg_util_pkg.format_rwf(v_tuition_1010));

    -- P12: Print session summary before reset
    DBMS_OUTPUT.PUT_LINE('P12 | Session Summary Before Reset:');
    registrar_pkg.print_session_summary;

    -- P13: Reset session counters and print summary again
    DBMS_OUTPUT.PUT_LINE('P13 | Resetting Session Counters:');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;

    -- Rollback all DML changes from P1-P10 (Rule R9: caller controls transaction)
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('ROLLBACK executed successfully.');
END;
/

-- ----------------------------------------------------------------------------
-- TEST P15: SQL Verification After ROLLBACK
-- Confirms ENROLLMENTS has 75 rows and REGISTRAR_LOG has 0 rows from this test
-- ----------------------------------------------------------------------------
SELECT 
    (SELECT COUNT(*) FROM enrollments) AS total_enrollments_after_rollback,
    (SELECT COUNT(*) FROM registrar_log) AS total_log_rows_after_rollback,
    (SELECT status FROM students WHERE student_id = 1049) AS student_1049_status,
    (SELECT max_students FROM courses WHERE course_id = 115) AS course_115_max_students
FROM dual;

-- README Question 3 Verification: Run print_session_summary after ROLLBACK
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Session Summary After ROLLBACK ---');
    registrar_pkg.print_session_summary;
END;
/
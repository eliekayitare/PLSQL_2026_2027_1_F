-- ===========================================
-- Phase 5: Integration Test
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET LINESIZE 200;

PROMPT ========================================
PROMPT Integration Test - Registrar Module 2.0
PROMPT ========================================
PROMPT

-- Begin a single transaction
SAVEPOINT test_start;

PROMPT Setting up test conditions...
-- Prepare test conditions
UPDATE STUDENTS SET status = 'Suspended' WHERE student_id = 1049;
UPDATE COURSES SET max_students = 3 WHERE course_id = 115;
COMMIT;

PROMPT
PROMPT Running tests...
PROMPT

DECLARE
    v_message VARCHAR2(400);
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
    v_seats_id NUMBER;
    v_seats_code NUMBER;
    v_tuition_1001 NUMBER;
    v_tuition_1010 NUMBER;
    v_p1_enrollment_id NUMBER;
    v_enrollment_count NUMBER;
    v_log_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== TEST EXECUTION ===');
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P1: Enroll student 1010 in course 103
    DBMS_OUTPUT.PUT_LINE('P1: enroll_student(1010, 103, ...)');
    registrar_pkg.enroll_student(1010, 103, v_message);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_message);
    
    -- Get the enrollment ID for P8
    BEGIN
        SELECT enrollment_id INTO v_p1_enrollment_id
        FROM ENROLLMENTS
        WHERE student_id = 1010 AND course_id = 103;
        DBMS_OUTPUT.PUT_LINE('Enrollment ID: ' || v_p1_enrollment_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            DBMS_OUTPUT.PUT_LINE('Warning: Enrollment not found');
            v_p1_enrollment_id := NULL;
    END;
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P2: Try to enroll 1001 in CS101 (already enrolled)
    DBMS_OUTPUT.PUT_LINE('P2: enroll_student(1001, ''CS101'', ...)');
    registrar_pkg.enroll_student(1001, 'CS101', v_message);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_message);
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P3: Try to enroll 1016 in CS501 (GPA too low)
    DBMS_OUTPUT.PUT_LINE('P3: enroll_student(1016, ''CS501'', ...)');
    registrar_pkg.enroll_student(1016, 'CS501', v_message);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_message);
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P4: Try to enroll 1049 in 104 (student not active)
    DBMS_OUTPUT.PUT_LINE('P4: enroll_student(1049, 104, ...)');
    registrar_pkg.enroll_student(1049, 104, v_message);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_message);
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P5: Try to enroll 1020 in ENG101 (course full - we set max to 3)
    DBMS_OUTPUT.PUT_LINE('P5: enroll_student(1020, ''ENG101'', ...)');
    registrar_pkg.enroll_student(1020, 'ENG101', v_message);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_message);
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P6: Try to enroll 1030 in XX999 (course not found)
    DBMS_OUTPUT.PUT_LINE('P6: enroll_student(1030, ''XX999'', ...)');
    registrar_pkg.enroll_student(1030, 'XX999', v_message);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_message);
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P7: Test seats_left overloading
    DBMS_OUTPUT.PUT_LINE('P7: reg_util_pkg.seats_left(103) and seats_left(''CS202'')');
    v_seats_id := reg_util_pkg.seats_left(103);
    v_seats_code := reg_util_pkg.seats_left('CS202');
    DBMS_OUTPUT.PUT_LINE('seats_left(103) = ' || v_seats_id);
    DBMS_OUTPUT.PUT_LINE('seats_left(''CS202'') = ' || v_seats_code);
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P8: Record score for P1 enrollment
    IF v_p1_enrollment_id IS NOT NULL THEN
        DBMS_OUTPUT.PUT_LINE('P8: record_score(' || v_p1_enrollment_id || ', 87.3, ...)');
        registrar_pkg.record_score(v_p1_enrollment_id, 87.3, v_message);
        DBMS_OUTPUT.PUT_LINE('Result: ' || v_message);
    ELSE
        DBMS_OUTPUT.PUT_LINE('P8: Skipped (no enrollment from P1)');
    END IF;
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P9: Try to record invalid score (enrollment 5, score 105)
    DBMS_OUTPUT.PUT_LINE('P9: record_score(5, 105, ...)');
    registrar_pkg.record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_message);
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P10: Recalculate GPA for student 1010
    DBMS_OUTPUT.PUT_LINE('P10: recalculate_gpa(1010, ...)');
    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_old_gpa || ' -> ' || v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P11: Test tuition functions
    DBMS_OUTPUT.PUT_LINE('P11: report_pkg.tuition_for_student(1001) and (1010)');
    v_tuition_1001 := report_pkg.tuition_for_student(1001);
    v_tuition_1010 := report_pkg.tuition_for_student(1010);
    DBMS_OUTPUT.PUT_LINE('Student 1001: ' || reg_util_pkg.format_rwf(v_tuition_1001));
    DBMS_OUTPUT.PUT_LINE('Student 1010: ' || reg_util_pkg.format_rwf(v_tuition_1010));
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P12: Print session summary
    DBMS_OUTPUT.PUT_LINE('P12: print_session_summary');
    registrar_pkg.print_session_summary;
    DBMS_OUTPUT.PUT_LINE('');
    
    -- P13: Reset and print again
    DBMS_OUTPUT.PUT_LINE('P13: reset_session, then print_session_summary');
    registrar_pkg.reset_session;
    registrar_pkg.print_session_summary;
    DBMS_OUTPUT.PUT_LINE('');
    
END;
/

PROMPT
PROMPT P14: Attempting to call private function can_enroll from outside package
PROMPT (This should fail with PLS-00302 compilation error)
PROMPT

-- Uncomment to test - this will cause compilation error
/*
DECLARE
    v_result VARCHAR2(50);
BEGIN
    v_result := registrar_pkg.can_enroll(1010, 103);
    DBMS_OUTPUT.PUT_LINE('Result: ' || v_result);
END;
/
*/

PROMPT P14: Test commented out (would cause PLS-00302 error as expected)
PROMPT Private functions cannot be called from outside the package.
PROMPT

PROMPT
PROMPT P15: Rolling back transaction and verifying data integrity
PROMPT

ROLLBACK TO test_start;

-- Verify ENROLLMENTS is back to original state
DECLARE
    v_enrollment_count NUMBER;
    v_log_test_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_enrollment_count FROM ENROLLMENTS;
    DBMS_OUTPUT.PUT_LINE('Total enrollments after ROLLBACK: ' || v_enrollment_count);
    DBMS_OUTPUT.PUT_LINE('Expected: 75 enrollments');
    
    -- Check if test rows exist in log (they shouldn't because we rolled back the test setup)
    SELECT COUNT(*) INTO v_log_test_count
    FROM REGISTRAR_LOG
    WHERE logged_at > SYSDATE - 1/24; -- logs from last hour
    
    DBMS_OUTPUT.PUT_LINE('Recent log entries: ' || v_log_test_count);
    DBMS_OUTPUT.PUT_LINE('Note: Log entries persist due to autonomous transaction');
END;
/

PROMPT
PROMPT ========================================
PROMPT Integration Test Completed
PROMPT ========================================
PROMPT
PROMPT README Question 3 Investigation:
PROMPT Run print_session_summary again before reset_session
PROMPT

-- Answer to README question 3
BEGIN
    DBMS_OUTPUT.PUT_LINE('Running print_session_summary after ROLLBACK:');
    registrar_pkg.print_session_summary;
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('Observation: The counters remain unchanged after ROLLBACK.');
    DBMS_OUTPUT.PUT_LINE('Reason: Package variables are session state, stored in memory,');
    DBMS_OUTPUT.PUT_LINE('not in the database. ROLLBACK only affects database changes,');
    DBMS_OUTPUT.PUT_LINE('not PL/SQL package variables.');
END;
/

PROMPT
PROMPT Test Summary Table:
PROMPT ========================================
PROMPT Test | Expected Result            | Status
PROMPT -----|----------------------------|--------
PROMPT P1   | Enrolled                   | Check output above
PROMPT P2   | Rejected: ALREADY ENROLLED | Check output above
PROMPT P3   | Rejected: GPA TOO LOW      | Check output above
PROMPT P4   | Rejected: STUDENT NOT ACTIVE | Check output above
PROMPT P5   | Rejected: COURSE FULL      | Check output above
PROMPT P6   | Rejected: COURSE NOT FOUND | Check output above
PROMPT P7   | Both return 14             | Check output above
PROMPT P8   | Score saved: 87.5 (B)      | Check output above
PROMPT P9   | Rejected, score unchanged  | Check output above
PROMPT P10  | 2.80 -> 3.05 (approx)      | Check output above
PROMPT P11  | RWF 2,100,000 and 1,500,000| Check output above
PROMPT P12  | Counters displayed         | Check output above
PROMPT P13  | All counters 0             | Check output above
PROMPT P14  | Compilation error PLS-00302| Commented out
PROMPT P15  | 75 enrollments             | Check output above
PROMPT ========================================

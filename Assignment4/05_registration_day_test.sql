-- ============================================================================
-- SCRIPT  : 05_registration_day_test.sql
-- PURPOSE : Phase 4 - Registration Day Integration Test Simulation
-- MODULE  : AUCA Registrar Module
-- RULES   : R1 through R9 Integration Verification
-- ============================================================================

SET SERVEROUTPUT ON ;

PROMPT ========================================================================
PROMPT STARTING AUCA REGISTRAR MODULE REGISTRATION DAY SIMULATION
PROMPT ========================================================================

DECLARE
    v_msg             VARCHAR2(200);
    v_new_enroll_id   enrollments.enrollment_id%TYPE;
    v_old_gpa         students.gpa%TYPE;
    v_new_gpa         students.gpa%TYPE;

    -- Step 2: Cursor for enrollment requests (T1 - T7)
    CURSOR c_enrollment_requests IS
        SELECT 1010 AS student_id, 103 AS course_id, 'T1' AS test_id FROM dual UNION ALL
        SELECT 1001 AS student_id, 101 AS course_id, 'T2' AS test_id FROM dual UNION ALL
        SELECT 1016 AS student_id, 110 AS course_id, 'T3' AS test_id FROM dual UNION ALL
        SELECT 1049 AS student_id, 104 AS course_id, 'T4' AS test_id FROM dual UNION ALL
        SELECT 1020 AS student_id, 115 AS course_id, 'T5' AS test_id FROM dual UNION ALL
        SELECT 9999 AS student_id, 101 AS course_id, 'T6' AS test_id FROM dual UNION ALL
        SELECT 1030 AS student_id, 999 AS course_id, 'T7' AS test_id FROM dual;

BEGIN
    -- ------------------------------------------------------------------------
    -- STEP 1: Set Test Conditions
    -- ------------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- STEP 1: Setting Test Conditions ---');
    
    -- Suspend student 1049 (Rule R1 test condition)
    UPDATE students 
    SET status = 'Suspended' 
    WHERE student_id = 1049;
    
    -- Reduce max_students of course 115 to 3 (Rule R3 test condition)
    UPDATE courses 
    SET max_students = 3 
    WHERE course_id = 115;
    
    DBMS_OUTPUT.PUT_LINE('Test conditions applied: Student 1049 Suspended, Course 115 max_students = 3' || CHR(10));

    -- ------------------------------------------------------------------------
    -- STEP 2: Enrollment Requests (T1 - T7)
    -- ------------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- STEP 2: Processing Enrollment Requests (T1 - T7) ---');
    FOR r IN c_enrollment_requests LOOP
        pr_enroll_student(
            p_student_id => r.student_id,
            p_course_id  => r.course_id,
            p_message    => v_msg
        );
        DBMS_OUTPUT.PUT_LINE('[' || r.test_id || '] Request: Enroll ' || r.student_id || 
                             ' into ' || r.course_id || ' -> ' || v_msg);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('');

    -- ------------------------------------------------------------------------
    -- STEP 3: Recording Scores (T8 - T11)
    -- ------------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- STEP 3: Recording Scores (T8 - T11) ---');
    
    -- T8: Look up new enrollment ID dynamically for student 1010 in course 103
    SELECT enrollment_id 
    INTO v_new_enroll_id
    FROM enrollments
    WHERE student_id = 1010 AND course_id = 103;

    pr_record_score(v_new_enroll_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('[T8]  Score 87.3 for student 1010 in course 103 (Enrollment ' || 
                         v_new_enroll_id || ') -> ' || v_msg);

    -- T9: Score 91.2 for enrollment 3
    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('[T9]  Score 91.2 for enrollment 3 -> ' || v_msg);

    -- T10: Score 105 for enrollment 5 (Out of range)
    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('[T10] Score 105 for enrollment 5 -> ' || v_msg);

    -- T11: Score 80 for non-existent enrollment 9999
    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('[T11] Score 80 for enrollment 9999 -> ' || v_msg);
    DBMS_OUTPUT.PUT_LINE('');

    -- ------------------------------------------------------------------------
    -- STEP 4: Recalculate GPA (T12 - T13)
    -- ------------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- STEP 4: Recalculating GPAs (T12 - T13) ---');
    
    -- T12: Recalculate GPA for Student 1001
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('[T12] Recalculate GPA Student 1001: ' || 
                         TO_CHAR(v_old_gpa, '0.00') || ' -> ' || TO_CHAR(v_new_gpa, '0.00'));

    -- T13: Recalculate GPA for Student 1010
    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('[T13] Recalculate GPA Student 1010: ' || 
                         TO_CHAR(v_old_gpa, '0.00') || ' -> ' || TO_CHAR(v_new_gpa, '0.00'));
    DBMS_OUTPUT.PUT_LINE('');

    -- ------------------------------------------------------------------------
    -- STEP 5: Course Performance Report
    -- ------------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- STEP 5: Course Report for Computer Science ---');
    pr_course_report('Computer Science');

    -- ------------------------------------------------------------------------
    -- STEP 6: Verification (SQL Snapshot before ROLLBACK)
    -- ------------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- STEP 6: Verification of Log Actions and Object Validity ---');
    DBMS_OUTPUT.PUT_LINE('[T14] Row counts by action in REGISTRAR_LOG for this transaction:');
    
    FOR log_rec IN (
        SELECT action, COUNT(*) AS action_count
        FROM registrar_log
        GROUP BY action
        ORDER BY action
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('      ' || RPAD(log_rec.action, 18) || ': ' || log_rec.action_count);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Checking validity of newly created subprograms:');
    FOR obj_rec IN (
        SELECT object_name, object_type, status
        FROM user_objects
        WHERE object_name IN (
            'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT', 
            'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL', 'PR_LOG_ACTION', 
            'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 'PR_RECORD_SCORE', 
            'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
        )
        ORDER BY object_type, object_name
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('      ' || RPAD(obj_rec.object_type, 12) || 
                             RPAD(obj_rec.object_name, 26) || ': ' || obj_rec.status);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('');

    -- ------------------------------------------------------------------------
    -- STEP 7: Transaction Cleanup & Baseline Verification
    -- ------------------------------------------------------------------------
    DBMS_OUTPUT.PUT_LINE('--- STEP 7: Rolling Back Transaction (R9 Cleanup) ---');
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('ROLLBACK executed successfully.');
END;
/

-- Verification queries outside the PL/SQL block confirming pristine database state
SELECT COUNT(*) AS total_enrollments_after_rollback FROM enrollments;

SELECT COUNT(*) AS test_rows_remaining_in_log FROM registrar_log;
-- =============================================================================
-- SCRIPT  : 05_registration_day_test.sql
-- PURPOSE : Phase 4 - Registration Day Integration Test Suite (Single Transaction)
-- RULES   : R1 - R9
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

SET DEFINE OFF;
SET SERVEROUTPUT ON;

DECLARE
    v_msg          VARCHAR2(200);
    v_old_gpa      STUDENTS.gpa%TYPE;
    v_new_gpa      STUDENTS.gpa%TYPE;
    v_enroll_1010  ENROLLMENTS.enrollment_id%TYPE;
    v_enroll_cnt   NUMBER;
    v_log_cnt      NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('================================================================');
    DBMS_OUTPUT.PUT_LINE('STARTING REGISTRATION DAY INTEGRATION TEST');
    DBMS_OUTPUT.PUT_LINE('================================================================');

    -- STEP 1: Set up Test Initial Conditions
    UPDATE STUDENTS SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE COURSES SET max_students = 3 WHERE course_id = 115;

    -- STEP 2: Process Seven Enrollment Requests (T1 to T7)
    DBMS_OUTPUT.PUT_LINE('--- STEP 2: Enrollment Requests ---');
    FOR r_req IN (
        SELECT 1010 AS student_id, 103 AS course_id, 'T1' AS test_id FROM DUAL UNION ALL
        SELECT 1001, 101, 'T2' FROM DUAL UNION ALL
        SELECT 1016, 110, 'T3' FROM DUAL UNION ALL
        SELECT 1049, 104, 'T4' FROM DUAL UNION ALL
        SELECT 1020, 115, 'T5' FROM DUAL UNION ALL
        SELECT 9999, 101, 'T6' FROM DUAL UNION ALL
        SELECT 1030, 999, 'T7' FROM DUAL
    ) LOOP
        pr_enroll_student(r_req.student_id, r_req.course_id, v_msg);
        DBMS_OUTPUT.PUT_LINE('[' || r_req.test_id || '] ' || v_msg);
    END LOOP;

    -- STEP 3: Record Scores (T8 to T11)
    DBMS_OUTPUT.PUT_LINE('--- STEP 3: Score Recording ---');

    SELECT enrollment_id INTO v_enroll_1010
    FROM ENROLLMENTS
    WHERE student_id = 1010 AND course_id = 103;

    pr_record_score(v_enroll_1010, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('[T8] ' || v_msg);

    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('[T9] ' || v_msg);

    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('[T10] ' || v_msg);

    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('[T11] ' || v_msg);

    -- STEP 4: Recalculate Student GPAs (T12 to T13)
    DBMS_OUTPUT.PUT_LINE('--- STEP 4: GPA Recalculations ---');

    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('[T12] Recalculate GPA 1001: ' || TO_CHAR(v_old_gpa, '0.00') || 
                         ' -> ' || TO_CHAR(v_new_gpa, '0.00'));

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('[T13] Recalculate GPA 1010: ' || TO_CHAR(v_old_gpa, '0.00') || 
                         ' -> ' || TO_CHAR(v_new_gpa, '0.00'));

    -- STEP 5: Run Course Report for Computer Science
    DBMS_OUTPUT.PUT_LINE('--- STEP 5: Department Report ---');
    pr_course_report('Computer Science');

    -- STEP 6: Verification Queries (Log Summary & Object Status)
    DBMS_OUTPUT.PUT_LINE('--- STEP 6: Verification & Log Summary ---');
    FOR r_log IN (
        SELECT action, COUNT(*) AS cnt
        FROM REGISTRAR_LOG
        GROUP BY action
        ORDER BY action
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('Action: ' || RPAD(r_log.action, 18) || ' | Count: ' || r_log.cnt);
    END LOOP;

    FOR r_obj IN (
        SELECT object_name, object_type, status
        FROM USER_OBJECTS
        WHERE object_name IN (
            'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT', 'FN_STUDENT_AVERAGE', 
            'FN_CAN_ENROLL', 'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT', 
            'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA', 'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT'
        )
        ORDER BY object_type, object_name
    ) LOOP
        DBMS_OUTPUT.PUT_LINE('Object: ' || RPAD(r_obj.object_name, 25) || ' | Status: ' || r_obj.status);
    END LOOP;

    -- STEP 7: Rollback Transaction & Cleanup Verification
    DBMS_OUTPUT.PUT_LINE('--- STEP 7: Rollback & Integrity Verification ---');
    ROLLBACK;

    SELECT COUNT(*) INTO v_enroll_cnt FROM ENROLLMENTS;
    SELECT COUNT(*) INTO v_log_cnt FROM REGISTRAR_LOG;

    DBMS_OUTPUT.PUT_LINE('[T15] After ROLLBACK -> Total Enrollments: ' || v_enroll_cnt || 
                         ' (Expected: 75) | Log Rows: ' || v_log_cnt || ' (Expected: 0)');
END;
/

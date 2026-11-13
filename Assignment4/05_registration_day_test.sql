-- ============================================================================
-- SCRIPT: 05_registration_day_test.sql
-- PHASE : Phase 4 - Registration Day Integration Test
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
    v_msg            VARCHAR2(200);
    v_new_enroll_id  NUMBER;
    v_old_gpa        NUMBER(3,2);
    v_new_gpa        NUMBER(3,2);
    v_enroll_count   NUMBER;
    v_log_test_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('========================================================');
    DBMS_OUTPUT.PUT_LINE('STARTING REGISTRATION DAY TEST');
    DBMS_OUTPUT.PUT_LINE('========================================================');

    -- STEP 1: Set test conditions
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses SET max_students = 3 WHERE course_id = 115;

    -- STEP 2: Process 7 enrollment requests
    DBMS_OUTPUT.PUT_LINE('--- Step 2: Enrollments ---');
    FOR req IN (
        SELECT 1010 AS student_id, 103 AS course_id, 'T1' AS test_id FROM dual UNION ALL
        SELECT 1001, 101, 'T2' FROM dual UNION ALL
        SELECT 1016, 110, 'T3' FROM dual UNION ALL
        SELECT 1049, 104, 'T4' FROM dual UNION ALL
        SELECT 1020, 115, 'T5' FROM dual UNION ALL
        SELECT 9999, 101, 'T6' FROM dual UNION ALL
        SELECT 1030, 999, 'T7' FROM dual
    ) LOOP
        pr_enroll_student(req.student_id, req.course_id, v_msg);
        DBMS_OUTPUT.PUT_LINE(req.test_id || ': ' || v_msg);
    END LOOP;

    -- STEP 3: Record scores
    DBMS_OUTPUT.PUT_LINE('--- Step 3: Scores ---');
    
    -- T8: Score 87.3 for student 1010 in course 103
    SELECT enrollment_id
      INTO v_new_enroll_id
      FROM enrollments
     WHERE student_id = 1010 AND course_id = 103;

    pr_record_score(v_new_enroll_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('T8: ' || v_msg);

    -- T9: Score 91.2 for enrollment 3
    pr_record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('T9: ' || v_msg);

    -- T10: Score 105 for enrollment 5
    pr_record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('T10: ' || v_msg);

    -- T11: Score 80 for enrollment 9999
    pr_record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('T11: ' || v_msg);

    -- STEP 4: Recalculate GPAs
    DBMS_OUTPUT.PUT_LINE('--- Step 4: Recalculate GPA ---');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12: Recalculate 1001: ' || v_old_gpa || ' -> ' || v_new_gpa);

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13: Recalculate 1010: ' || v_old_gpa || ' -> ' || v_new_gpa);

    -- STEP 5: Course report
    DBMS_OUTPUT.PUT_LINE('--- Step 5: Computer Science Report ---');
    pr_course_report('Computer Science');

    -- STEP 6: Verification
    DBMS_OUTPUT.PUT_LINE('--- Step 6a: Log Summary (T14) ---');
    FOR r_log IN (
        SELECT action, COUNT(*) AS cnt 
          FROM registrar_log 
         GROUP BY action 
         ORDER BY action
    ) LOOP
        DBMS_OUTPUT.PUT_LINE(r_log.action || ': ' || r_log.cnt);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('--- Step 6b: Object Validity Check ---');
    FOR r_obj IN (
        SELECT object_name, object_type, status
          FROM user_objects
         WHERE object_type IN ('FUNCTION', 'PROCEDURE')
         ORDER BY object_type, object_name
    ) LOOP
        DBMS_OUTPUT.PUT_LINE(r_obj.object_type || ': ' || r_obj.object_name || ' -> ' || r_obj.status);
    END LOOP;

    -- STEP 7: Rollback and final verification (T15)
    ROLLBACK;
    
    SELECT COUNT(*) INTO v_enroll_count FROM enrollments;
    SELECT COUNT(*) INTO v_log_test_count FROM registrar_log;
    
    DBMS_OUTPUT.PUT_LINE('--- Step 7: Clean Up (T15) ---');
    DBMS_OUTPUT.PUT_LINE('Enrollments count: ' || v_enroll_count || ' (Expected: 75)');
    DBMS_OUTPUT.PUT_LINE('Log count: ' || v_log_test_count || ' (Expected: 0)');
    DBMS_OUTPUT.PUT_LINE('========================================================');
END;
/
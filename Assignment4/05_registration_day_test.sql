-- ===========================================
-- PHASE 4: Registration Day Integration Test
-- Author : Nsabimana Gervais | ID: 29193
-- NOTE: This runs in a single transaction and ends with ROLLBACK
-- ===========================================

SET SERVEROUTPUT ON;

DECLARE
    -- Cursor for enrollment requests
    CURSOR c_requests IS
        SELECT 1010 AS student_id, 103 AS course_id, 'T1' AS test_id FROM dual UNION ALL
        SELECT 1001, 101, 'T2' FROM dual UNION ALL
        SELECT 1016, 110, 'T3' FROM dual UNION ALL
        SELECT 1049, 104, 'T4' FROM dual UNION ALL
        SELECT 1020, 115, 'T5' FROM dual UNION ALL
        SELECT 9999, 101, 'T6' FROM dual UNION ALL
        SELECT 1030, 999, 'T7' FROM dual;
    
    v_message VARCHAR2(200);
    v_enrollment_id NUMBER;
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
    v_log_count NUMBER;
    v_enroll_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('==========================================');
    DBMS_OUTPUT.PUT_LINE('REGISTRATION DAY TEST');
    DBMS_OUTPUT.PUT_LINE('==========================================');
    
    -- Step 1: Test conditions
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('STEP 1: Setting test conditions');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('Set student 1049 to Suspended');
    DBMS_OUTPUT.PUT_LINE('Set course 115 max_students to 3');
    
    -- Step 2: Enrollment requests
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('STEP 2: Processing enrollment requests');
    FOR rec IN c_requests LOOP
        pr_enroll_student(rec.student_id, rec.course_id, v_message);
        DBMS_OUTPUT.PUT_LINE(rec.test_id || ': ' || v_message);
    END LOOP;
    
    -- Step 3: Scores
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('STEP 3: Recording scores');
    
    -- Find enrollment_id for student 1010 in course 103
    SELECT enrollment_id INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010 AND course_id = 103 AND status = 'Active';
    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('T8: ' || v_message);
    
    -- Score for enrollment 3
    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9: ' || v_message);
    
    -- Score of 105 for enrollment 5
    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10: ' || v_message);
    
    -- Score for enrollment 9999
    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11: ' || v_message);
    
    -- Step 4: GPA recalculation
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('STEP 4: Recalculating GPAs');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12: GPA of 1001 recalculated');
    
    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13: GPA of 1010 recalculated');
    
    -- Step 5: Report
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('STEP 5: Course report for Computer Science');
    pr_course_report('Computer Science');
    
    -- Step 6: Verification
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('STEP 6: Verification');
    DBMS_OUTPUT.PUT_LINE('--- Log entries for this run ---');
    FOR rec_log IN (SELECT action, COUNT(*) as cnt FROM registrar_log GROUP BY action ORDER BY action) LOOP
        DBMS_OUTPUT.PUT_LINE(rec_log.action || ': ' || rec_log.cnt);
    END LOOP;
    
    DBMS_OUTPUT.PUT_LINE('--- Object status ---');
    FOR rec_obj IN (SELECT object_name, object_type, status FROM user_objects 
                    WHERE object_name IN ('FN_LETTER_GRADE','FN_STUDENT_NAME','FN_SEATS_LEFT','FN_STUDENT_AVERAGE','FN_CAN_ENROLL',
                                         'PR_LOG_ACTION','PR_ROUND_SCORE','PR_ENROLL_STUDENT','PR_RECORD_SCORE','PR_RECALCULATE_GPA',
                                         'PR_RECALCULATE_ALL_GPAS','PR_COURSE_REPORT')
                    ORDER BY object_type, object_name) LOOP
        DBMS_OUTPUT.PUT_LINE(rec_obj.object_type || ': ' || rec_obj.object_name || ' - ' || rec_obj.status);
    END LOOP;
    
    -- Step 7: Clean up with ROLLBACK
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('STEP 7: Rolling back changes');
    ROLLBACK;
    
    SELECT COUNT(*) INTO v_enroll_count FROM enrollments;
    DBMS_OUTPUT.PUT_LINE('ENROLLMENTS count after ROLLBACK: ' || v_enroll_count);
    
    SELECT COUNT(*) INTO v_log_count FROM registrar_log;
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG count after ROLLBACK: ' || v_log_count);
    
    DBMS_OUTPUT.PUT_LINE('');
    DBMS_OUTPUT.PUT_LINE('==========================================');
    DBMS_OUTPUT.PUT_LINE('TEST COMPLETED - ROLLBACK PERFORMED');
    DBMS_OUTPUT.PUT_LINE('==========================================');
    
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('Error: ' || SQLERRM);
        ROLLBACK;
END;
/

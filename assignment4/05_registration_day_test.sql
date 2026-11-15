-- ===========================================
-- TEST: REGISTRATION DAY
-- Purpose : tests enrollment, score, GPA, logging
--           and rollback requirements
-- Rules   : R1, R2, R3, R4, R5, R6, R7, R8, R9
-- Author  : Uwera Justine|| ID: 28866
-- ===========================================
SET SERVEROUTPUT ON;
DECLARE
    v_message VARCHAR2(400);
    v_new_enrollment_id enrollments.enrollment_id%TYPE;
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('======================================');
    DBMS_OUTPUT.PUT_LINE('       REGISTRATION DAY TEST');
    DBMS_OUTPUT.PUT_LINE('======================================');
    -- STEP 1: Prepare test conditions
    UPDATE students  SET status = 'Suspended'  WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3  WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('Step 1: Test conditions prepared.');
    -- STEP 2: Seven enrollment requests
    DBMS_OUTPUT.PUT_LINE(' ');
   DBMS_OUTPUT.PUT_LINE('STEP 2: ENROLLMENT REQUESTS');
    FOR req IN (
        SELECT 1010 AS student_id, 103 AS course_id FROM dual
        UNION ALL
        SELECT 1001, 101 FROM dual
        UNION ALL
        SELECT 1016, 110 FROM dual
        UNION ALL
        SELECT 1049, 104 FROM dual
        UNION ALL
        SELECT 1020, 115 FROM dual
        UNION ALL
        SELECT 9999, 101 FROM dual
        UNION ALL
        SELECT 1030, 999 FROM dual
    )
    LOOP
        pr_enroll_student(  req.student_id, req.course_id,  v_message );
        DBMS_OUTPUT.PUT_LINE(
            'Student ' || req.student_id ||
            ', Course ' || req.course_id ||
            ': ' || v_message
        );
       -- Save the ID of the successful 1010/103 enrollment
        IF req.student_id = 1010
           AND req.course_id = 103
           AND v_message LIKE 'Enrolled:%'
        THEN
            SELECT MAX(enrollment_id) INTO v_new_enrollment_id  FROM enrollments WHERE student_id = 1010  AND course_id = 103;
        END IF;
    END LOOP;
    -- STEP 3: Record scores
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('STEP 3: SCORE RECORDING');
    IF v_new_enrollment_id IS NOT NULL THEN
        pr_record_score( v_new_enrollment_id, 87.3,v_message);
        DBMS_OUTPUT.PUT_LINE(
            'Score for student 1010/course 103: ' || v_message
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'Could not find the new enrollment for student 1010.'
        );
    END IF;
    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 3: ' || v_message);
    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 5: ' || v_message);
    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 9999: ' || v_message);
    -- STEP 4: Recalculate selected student GPAs
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('STEP 4: GPA RECALCULATION');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE(
        'Student 1001 GPA: ' || v_old_gpa ||
        ' -> ' || v_new_gpa
    );
    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE(
        'Student 1010 GPA: ' || v_old_gpa ||
        ' -> ' || v_new_gpa
    );
    -- STEP 5: Computer Science course report
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('STEP 5: COMPUTER SCIENCE REPORT');
    pr_course_report('Computer Science');
    -- STEP 6A: Display log counts by action
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('STEP 6: LOG COUNTS');
    FOR log_rec IN (
        SELECT action, COUNT(*) AS total
        FROM registrar_log
        GROUP BY action
        ORDER BY action
    )
    LOOP
        DBMS_OUTPUT.PUT_LINE(
            log_rec.action || ': ' || log_rec.total
        );
    END LOOP;
    -- STEP 6B: Check  functions and procedures
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('OBJECT VALIDITY');
    FOR obj_rec IN (
        SELECT object_name, object_type, status
        FROM user_objects
        WHERE object_type IN ('FUNCTION', 'PROCEDURE')
          AND object_name IN (
              'FN_LETTER_GRADE',
              'FN_STUDENT_NAME',
              'FN_SEATS_LEFT',
              'FN_STUDENT_AVERAGE',
              'FN_CAN_ENROLL',
              'PR_LOG_ACTION',
              'PR_ROUND_SCORE',
              'PR_ENROLL_STUDENT',
              'PR_RECORD_SCORE',
              'PR_RECALCULATE_GPA',
              'PR_RECALCULATE_ALL_GPAS',
              'PR_COURSE_REPORT'
          )
        ORDER BY object_type, object_name
    )
    LOOP
        DBMS_OUTPUT.PUT_LINE(
            obj_rec.object_type || ' ' ||
            obj_rec.object_name || ': ' ||
            obj_rec.status
        );
    END LOOP;

    -- STEP 7: Roll back all test changes
    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('STEP 7: All test changes rolled back.');

END;
/
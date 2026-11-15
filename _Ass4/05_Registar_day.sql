
SET SERVEROUTPUT ON;

-- Save the highest existing log ID to identify this test run.
VARIABLE v_start_log_id NUMBER;

BEGIN
    SELECT NVL(MAX(log_id), 0)
    INTO :v_start_log_id
    FROM registrar_log;
END;
/

DECLARE
    v_message       VARCHAR2(400);
    v_enrollment_id NUMBER;
    v_old_gpa       NUMBER;
    v_new_gpa       NUMBER;

BEGIN
    DBMS_OUTPUT.PUT_LINE('===== REGISTRATION DAY TEST STARTED =====');

    -- STEP 1: Prepare test conditions
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    DBMS_OUTPUT.PUT_LINE('Step 1: Test conditions prepared.');

    -- STEP 2: Process seven enrollment requests
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== STEP 2: ENROLLMENT REQUESTS =====');

    FOR req IN (
        SELECT 1010 AS student_id, 103 AS course_id FROM dual
        UNION ALL SELECT 1001, 101 FROM dual
        UNION ALL SELECT 1016, 110 FROM dual
        UNION ALL SELECT 1049, 104 FROM dual
        UNION ALL SELECT 1020, 115 FROM dual
        UNION ALL SELECT 9999, 101 FROM dual
        UNION ALL SELECT 1030, 999 FROM dual
    )
    LOOP
        pr_enroll_student(
            p_student_id => req.student_id,
            p_course_id  => req.course_id,
            p_message    => v_message
        );

        DBMS_OUTPUT.PUT_LINE(
            'Student ' || req.student_id ||
            ', Course ' || req.course_id ||
            ': ' || v_message
        );
    END LOOP;

    -- STEP 3: Record scores
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== STEP 3: RECORD SCORES =====');

    -- Find the enrollment ID for student 1010 in course 103.
    SELECT enrollment_id
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103
      AND status = 'Active';

    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('Student 1010, Course 103: ' || v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 3: ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 5: ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('Enrollment 9999: ' || v_message);

    -- STEP 4: Recalculate GPAs
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== STEP 4: GPA RECALCULATION =====');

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

    -- STEP 5: Course report
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== STEP 5: COURSE REPORT =====');

    pr_course_report('Computer Science');

    -- STEP 6: Verify log counts for this test run
    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== STEP 6: REGISTRAR LOG SUMMARY =====');

    FOR log_rec IN (
        SELECT action, COUNT(*) AS total
        FROM registrar_log
        WHERE log_id > :v_start_log_id
        GROUP BY action
        ORDER BY action
    )
    LOOP
        DBMS_OUTPUT.PUT_LINE(
            log_rec.action || ': ' || log_rec.total
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== OBJECT VALIDATION =====');

    FOR obj IN (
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
            obj.object_type || ' ' ||
            obj.object_name || ': ' || obj.status
        );
    END LOOP;

    -- STEP 7: Restore database changes
    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('===== ROLLBACK COMPLETED =====');

END;
/

-- Verify that the database was restored.
SELECT COUNT(*) AS enrollment_count
FROM enrollments;

SELECT COUNT(*) AS test_log_rows_remaining
FROM registrar_log
WHERE log_id > :v_start_log_id;

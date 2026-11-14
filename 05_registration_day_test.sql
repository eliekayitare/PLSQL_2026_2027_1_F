-- ===========================================
-- PHASE 4: REGISTRATION DAY INTEGRATION TEST
-- Student: Cyuzuzo Lydivine | ID: 29670
-- IMPORTANT: Run this script using F5 (Run Script).
-- The final ROLLBACK restores the original data.
-- ===========================================

SET SERVEROUTPUT ON;

-- ===========================================
-- STEPS 1-5: CONDITIONS, ENROLLMENTS, SCORES,
--            GPA RECALCULATION AND COURSE REPORT
-- ===========================================
DECLARE
    v_message VARCHAR2(400);
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    -- Step 1: Prepare the two required test conditions.
    UPDATE students
    SET status = 'Suspended'
    WHERE student_id = 1049;

    UPDATE courses
    SET max_students = 3
    WHERE course_id = 115;

    DBMS_OUTPUT.PUT_LINE('STEP 1: Test conditions prepared.');

    -- Step 2: Process the seven enrollment requests with a cursor FOR loop.
    FOR request_rec IN (
        SELECT 1010 AS student_id, 103 AS course_id FROM dual
        UNION ALL SELECT 1001, 101 FROM dual
        UNION ALL SELECT 1016, 110 FROM dual
        UNION ALL SELECT 1049, 104 FROM dual
        UNION ALL SELECT 1020, 115 FROM dual
        UNION ALL SELECT 9999, 101 FROM dual
        UNION ALL SELECT 1030, 999 FROM dual
    ) LOOP
        pr_enroll_student(request_rec.student_id,
                          request_rec.course_id, v_message);
        DBMS_OUTPUT.PUT_LINE(v_message);
    END LOOP;

    -- Step 3: Find the new enrollment ID; do not hardcode it.
    SELECT enrollment_id
    INTO v_enrollment_id
    FROM enrollments
    WHERE student_id = 1010
      AND course_id = 103;

    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('T8: ' || v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9: ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10: ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11: ' || v_message);

    -- Step 4: Recalculate the GPAs of students 1001 and 1010.
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12 GPA 1001: ' || v_old_gpa || ' -> ' || v_new_gpa);

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13 GPA 1010: ' || v_old_gpa || ' -> ' || v_new_gpa);

    -- Step 5: Print the Computer Science course report.
    pr_course_report('Computer Science');
END;
/

-- ===========================================
-- STEP 6: VERIFY LOG COUNTS AND VALID OBJECTS
-- ===========================================
SELECT action, COUNT(*) AS number_of_rows
FROM registrar_log
GROUP BY action
ORDER BY action;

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
ORDER BY object_type, object_name;

-- ===========================================
-- STEP 7: ROLLBACK AND VERIFY RESTORATION
-- ===========================================
ROLLBACK;

SELECT COUNT(*) AS enrollment_count_after_rollback
FROM enrollments;

SELECT COUNT(*) AS log_rows_after_rollback
FROM registrar_log;

-- ===========================================
-- SCRIPT  : 05_registration_day_test.sql
-- Purpose : simulates a busy registration day in ONE transaction
--           and ends with ROLLBACK, so it can be re-run with the same results
-- Tests   : T1 to T15 of the Phase 4 table
-- Rules   : R1 to R9 (R9: only this script decides to ROLLBACK)
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
SET SERVEROUTPUT ON;

-- Remember the starting point (used for T14 and T15)
VARIABLE v_start_log NUMBER
VARIABLE v_start_enr NUMBER
BEGIN
    SELECT NVL(MAX(log_id), 0) INTO :v_start_log FROM registrar_log;
    SELECT COUNT(*)            INTO :v_start_enr FROM enrollments;
END;
/
PRINT v_start_log
PRINT v_start_enr

-- STEP 1: Test conditions
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

-- STEPS 2 TO 5
DECLARE
    v_message       VARCHAR2(200);
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_old_gpa       students.gpa%TYPE;
    v_new_gpa       students.gpa%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('====================================');
    DBMS_OUTPUT.PUT_LINE('       REGISTRATION DAY TEST');
    DBMS_OUTPUT.PUT_LINE('====================================');

    -- STEP 2: seven enrollment requests (T1 to T7)
    DBMS_OUTPUT.PUT_LINE('STEP 2: ENROLLMENT REQUESTS');
    FOR req IN (SELECT 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
                SELECT 1001, 101 FROM dual UNION ALL
                SELECT 1016, 110 FROM dual UNION ALL
                SELECT 1049, 104 FROM dual UNION ALL
                SELECT 1020, 115 FROM dual UNION ALL
                SELECT 9999, 101 FROM dual UNION ALL
                SELECT 1030, 999 FROM dual)
    LOOP
        pr_enroll_student(req.student_id, req.course_id, v_message);
        DBMS_OUTPUT.PUT_LINE('Student ' || req.student_id ||
                             ', Course ' || req.course_id || ': ' || v_message);
    END LOOP;

    -- STEP 3: scores (T8 to T11)
    DBMS_OUTPUT.PUT_LINE('------------------------------------');
    DBMS_OUTPUT.PUT_LINE('STEP 3: RECORD SCORES');

    -- Find the new enrollment with SQL instead of typing its ID
    SELECT enrollment_id
      INTO v_enrollment_id
      FROM enrollments
     WHERE student_id = 1010
       AND course_id  = 103
       AND status     = 'Active';

    pr_record_score(v_enrollment_id, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('T8  Score 87.3 for 1010 in 103: ' || v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('T9  Score 91.2 for enrollment 3: ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('T10 Score 105 for enrollment 5: ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('T11 Score 80 for enrollment 9999: ' || v_message);

    -- STEP 4: GPA (T12, T13)
    DBMS_OUTPUT.PUT_LINE('------------------------------------');
    DBMS_OUTPUT.PUT_LINE('STEP 4: GPA RECALCULATION');

    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12 Student 1001: ' || TO_CHAR(v_old_gpa, 'FM0.00') ||
                         ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13 Student 1010: ' || TO_CHAR(v_old_gpa, 'FM0.00') ||
                         ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

    -- STEP 5: report
    DBMS_OUTPUT.PUT_LINE('------------------------------------');
    DBMS_OUTPUT.PUT_LINE('STEP 5: COURSE REPORT');
    pr_course_report('Computer Science');
END;
/

-- STEP 6A: log rows per action for this run only (T14)
SELECT action, COUNT(*) AS total_records
  FROM registrar_log
 WHERE log_id > :v_start_log
 GROUP BY action
 ORDER BY action;

-- Evidence for T10: enrollment 5 was not changed by the rejected score of 105
SELECT enrollment_id, score, grade
  FROM enrollments
 WHERE enrollment_id IN (3, 5);

-- STEP 6B: all functions and procedures are VALID
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
   AND (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
 ORDER BY object_type, object_name;

-- STEP 7: clean up
ROLLBACK;

-- T15: enrollments back to the starting count (75), no test rows in the log
SELECT COUNT(*)           AS enrollments_now,
       :v_start_enr       AS enrollments_at_start
  FROM enrollments;

SELECT COUNT(*) AS test_log_rows_left
  FROM registrar_log
 WHERE log_id > :v_start_log;

-- The test conditions are undone too
SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;
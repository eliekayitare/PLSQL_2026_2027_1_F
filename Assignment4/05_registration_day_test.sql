-- ===========================================
-- SCRIPT  : 05_registration_day_test.sql
-- Phase   : 4 - Registration Day Integration Test (20 pts)
-- Purpose : runs the seven enrollment requests, four score attempts,
--           two GPA recalculations and the course report as one
--           transaction, then rolls everything back
-- Rules   : exercises R1-R9; the ROLLBACK is the caller's decision (R9)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- Run 01-04 first. This script assumes:
--   * 75 rows in ENROLLMENTS (the Phase 0 baseline). If your count
--     is 70, restore the five deleted rows first, or T13 and T15
--     cannot match the expected results.
--   * an empty REGISTRAR_LOG. If earlier tests committed log rows,
--     the Step 6 counts will include them.
--   * enrollment 3 belongs to student 1001 and has no score.
-- If any statement raises an error, user can ROLLBACK by hand: nothing
-- here commits, so the data is still recoverable.
-- ===========================================


SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 400
SET FEEDBACK ON
SET VERIFY OFF

COLUMN action      FORMAT A18  HEADING 'ACTION'
COLUMN cnt         FORMAT 9999 HEADING 'ROWS'
COLUMN object_name FORMAT A24  HEADING 'OBJECT'
COLUMN object_type FORMAT A12  HEADING 'TYPE'
COLUMN status      FORMAT A10  HEADING 'STATUS'
COLUMN enrollments_after_rollback FORMAT 9999 HEADING 'ENROLLMENTS'
COLUMN log_rows_after_rollback    FORMAT 9999 HEADING 'LOG_ROWS'


-- Pre-flight: the log must be empty before the run.
SELECT COUNT(*) AS log_rows_before_test FROM registrar_log;


-- ---------------------------------------------------------------
-- Steps 1-5: one transaction, no COMMIT anywhere
-- ---------------------------------------------------------------
DECLARE
    v_message VARCHAR2(400);
    v_new_enr enrollments.enrollment_id%TYPE;
    v_old_gpa students.gpa%TYPE;
    v_new_gpa students.gpa%TYPE;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Step 1: test conditions ===');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    UPDATE courses  SET max_students = 3 WHERE course_id = 115;
    DBMS_OUTPUT.PUT_LINE('student 1049 -> Suspended, course 115 max_students -> 3');

    DBMS_OUTPUT.PUT_LINE('=== Step 2: enrollment requests ===');
    FOR r IN (SELECT 1010 AS student_id, 103 AS course_id FROM dual
              UNION ALL SELECT 1001, 101 FROM dual
              UNION ALL SELECT 1016, 110 FROM dual
              UNION ALL SELECT 1049, 104 FROM dual
              UNION ALL SELECT 1020, 115 FROM dual
              UNION ALL SELECT 9999, 101 FROM dual
              UNION ALL SELECT 1030, 999 FROM dual)
    LOOP
        pr_enroll_student(r.student_id, r.course_id, v_message);
        DBMS_OUTPUT.PUT_LINE('student ' || RPAD(r.student_id, 5) ||
                             ' course '  || RPAD(r.course_id, 5) ||
                             ' -> ' || v_message);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('=== Step 3: scores ===');
    -- The new enrollment's id is looked up, never typed in.
    SELECT enrollment_id
    INTO   v_new_enr
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;

    DBMS_OUTPUT.PUT_LINE('new enrollment of 1010 in 103 is ' || v_new_enr);
    pr_record_score(v_new_enr, 87.3, v_message);
    DBMS_OUTPUT.PUT_LINE('enrollment ' || v_new_enr || ', score 87.3 -> ' || v_message);

    pr_record_score(3, 91.2, v_message);
    DBMS_OUTPUT.PUT_LINE('enrollment 3, score 91.2 -> ' || v_message);

    pr_record_score(5, 105, v_message);
    DBMS_OUTPUT.PUT_LINE('enrollment 5, score 105 -> ' || v_message);

    pr_record_score(9999, 80, v_message);
    DBMS_OUTPUT.PUT_LINE('enrollment 9999, score 80 -> ' || v_message);

    DBMS_OUTPUT.PUT_LINE('=== Step 4: GPA recalculation ===');
    pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('student 1001 GPA: ' ||
                         TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' ||
                         TO_CHAR(v_new_gpa, 'FM0.00'));

    pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('student 1010 GPA: ' ||
                         TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' ||
                         TO_CHAR(v_new_gpa, 'FM0.00'));

    DBMS_OUTPUT.PUT_LINE('=== Step 5: report ===');
    pr_course_report('Computer Science');
END;
/


-- ---------------------------------------------------------------
-- Step 6: verification, before the rollback
-- ---------------------------------------------------------------
SELECT action, COUNT(*) AS cnt
FROM   registrar_log
GROUP  BY action
ORDER  BY action;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                       'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION',
                       'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA',
                       'PR_RECORD_SCORE', 'PR_ROUND_SCORE')
ORDER  BY object_type, object_name;

SELECT COUNT(*) AS invalid_objects
FROM   user_objects
WHERE  object_name IN ('FN_CAN_ENROLL', 'FN_LETTER_GRADE', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_STUDENT_NAME',
                       'PR_COURSE_REPORT', 'PR_ENROLL_STUDENT', 'PR_LOG_ACTION',
                       'PR_RECALCULATE_ALL_GPAS', 'PR_RECALCULATE_GPA',
                       'PR_RECORD_SCORE', 'PR_ROUND_SCORE')
AND    status <> 'VALID';


-- ---------------------------------------------------------------
-- Step 7: clean up and prove the rollback worked
-- ---------------------------------------------------------------
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback FROM registrar_log;

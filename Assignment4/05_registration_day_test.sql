

SET SERVEROUTPUT ON

-- ===========================================
-- SCRIPT  : 05_registration_day_test.sql (Phase 4)
-- Purpose : simulates a busy registration day in one transaction
--           (test conditions, 7 enrollment requests, 4 scores,
--           2 GPA recalculations, a course report, verification)
--           and ends with ROLLBACK so it can be re-run with the
--           same results
-- Params  : none
-- Returns : none
-- Rules   : R1 to R9 (through the module's functions and procedures)
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================

-- Marker used in Steps 6 and 7 to count only the log rows of this run
VARIABLE v_start_log NUMBER

BEGIN
SELECT NVL(MAX(log_id), 0)
INTO :v_start_log
FROM registrar_log;
END;
/

-- ===========================================
-- Step 1: Test conditions
-- ===========================================
BEGIN
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;

DBMS_OUTPUT.PUT_LINE('Step 1: student 1049 Suspended, course 115 max_students = 3');
END;
/

-- ===========================================
-- Step 2: Enrollment requests (T1 to T7)
-- ===========================================
DECLARE
v_message VARCHAR2(200);
BEGIN
DBMS_OUTPUT.PUT_LINE('Step 2: enrollment requests');
FOR r IN (SELECT 1010 AS student_id, 103 AS course_id FROM dual
UNION ALL SELECT 1001, 101 FROM dual
UNION ALL SELECT 1016, 110 FROM dual
UNION ALL SELECT 1049, 104 FROM dual
UNION ALL SELECT 1020, 115 FROM dual
UNION ALL SELECT 9999, 101 FROM dual
UNION ALL SELECT 1030, 999 FROM dual)
LOOP
pr_enroll_student(r.student_id, r.course_id, v_message);
DBMS_OUTPUT.PUT_LINE('Enroll ' || r.student_id || ' in ' || r.course_id
|| ' -> ' || v_message);
END LOOP;
END;
/

-- ===========================================
-- Step 3: Scores (T8 to T11 and T12)
-- ===========================================
DECLARE
v_message       VARCHAR2(200);
v_enrollment_id enrollments.enrollment_id%TYPE;
BEGIN
DBMS_OUTPUT.PUT_LINE('Step 3: scores');

-- find the new enrollment of student 1010 in course 103 with SQL
SELECT enrollment_id
INTO v_enrollment_id
FROM enrollments
WHERE student_id = 1010
AND course_id  = 103;

pr_record_score(v_enrollment_id, 87.3, v_message);
DBMS_OUTPUT.PUT_LINE('Score 87.3 for 1010 in 103 (enrollment '
|| v_enrollment_id || ') -> ' || v_message);

pr_record_score(3, 91.2, v_message);
DBMS_OUTPUT.PUT_LINE('Score 91.2 for enrollment 3 -> ' || v_message);

pr_record_score(5, 105, v_message);
DBMS_OUTPUT.PUT_LINE('Score 105 for enrollment 5 -> ' || v_message);

pr_record_score(9999, 80, v_message);
DBMS_OUTPUT.PUT_LINE('Score 80 for enrollment 9999 -> ' || v_message);
END;
/

-- ===========================================
-- Step 4: GPA recalculation (T13 and T14 in the test table)
-- ===========================================
DECLARE
v_old students.gpa%TYPE;
v_new students.gpa%TYPE;
BEGIN
DBMS_OUTPUT.PUT_LINE('Step 4: GPA recalculation');

pr_recalculate_gpa(1001, v_old, v_new);
DBMS_OUTPUT.PUT_LINE('Student 1001: ' || v_old || ' -> ' || v_new);

pr_recalculate_gpa(1010, v_old, v_new);
DBMS_OUTPUT.PUT_LINE('Student 1010: ' || v_old || ' -> ' || v_new);
END;
/

-- ===========================================
-- Step 5: Report
-- ===========================================
BEGIN
DBMS_OUTPUT.PUT_LINE('Step 5: course report');
pr_course_report('Computer Science');
END;
/

-- ===========================================
-- Step 6: Verification
-- ===========================================
-- Log rows per action for this run
SELECT action, COUNT(*) AS log_rows
FROM registrar_log
GROUP BY action
ORDER BY action;

-- All functions and procedures must be VALID
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

-- ===========================================
-- Step 7: Clean up
-- ===========================================
ROLLBACK;

SELECT (SELECT COUNT(*) FROM enrollments) AS enrollments,
(SELECT COUNT(*) FROM registrar_log) AS test_log_rows
FROM dual;
-- INSY 8311 Database Development with PL/SQL
-- Assignment 4 (Project): The AUCA Registrar Module
-- Phase 4: Registration Day Integration Test
-- Lorie Altessa UGANJE - 28820
--
-- Steps 1 to 6 are one transaction (no DDL, no COMMIT). Step 7 ROLLBACKs
-- it, so the script gives the same results every time it is run.

SET SERVEROUTPUT ON;

--------------------------------------PHASE 4: REGISTRATION DAY------------------------------------------
-----------Start marker---------------------------
-- Remember the last log_id before the test, so the rows of "this run"
-- can be told apart from older rows in Steps 6 and 7.
VARIABLE g_start_log_id NUMBER;
BEGIN
  SELECT NVL(MAX(log_id), 0) INTO :g_start_log_id FROM registrar_log;
END;
/

-----------Steps 1 to 5---------------------------
-- Step 1 sets the test conditions. Step 2 runs the seven requests
-- through a cursor FOR loop over a UNION ALL query. Step 3 records the
-- four scores (the new enrollment_id is found with SQL). Step 4
-- recalculates two GPAs. Step 5 prints the Computer Science report.
DECLARE
  CURSOR c_requests IS
    SELECT 'T1' AS test_id, 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
    SELECT 'T2', 1001, 101 FROM dual UNION ALL
    SELECT 'T3', 1016, 110 FROM dual UNION ALL
    SELECT 'T4', 1049, 104 FROM dual UNION ALL
    SELECT 'T5', 1020, 115 FROM dual UNION ALL
    SELECT 'T6', 9999, 101 FROM dual UNION ALL
    SELECT 'T7', 1030, 999 FROM dual;

  v_message VARCHAR2(200);
  v_enr_id enrollments.enrollment_id%TYPE;
  v_old_gpa students.gpa%TYPE;
  v_new_gpa students.gpa%TYPE;
BEGIN
  -- Step 1: test conditions
  DBMS_OUTPUT.PUT_LINE('===== STEP 1: Test conditions =====');
  UPDATE students
  SET status = 'Suspended'
  WHERE student_id = 1049;
  DBMS_OUTPUT.PUT_LINE('Student 1049 suspended (' || SQL%ROWCOUNT || ' row)');

  UPDATE courses
  SET max_students = 3
  WHERE course_id = 115;
  DBMS_OUTPUT.PUT_LINE('Course 115 max_students set to 3 (' || SQL%ROWCOUNT || ' row)');

  -- Step 2: enrollment requests
  DBMS_OUTPUT.PUT_LINE('===== STEP 2: Enrollment requests =====');
  FOR r IN c_requests LOOP
    pr_enroll_student(r.student_id, r.course_id, v_message);
    DBMS_OUTPUT.PUT_LINE(r.test_id || ' Enroll ' || r.student_id || ' in ' || r.course_id || ' -> ' || v_message);
  END LOOP;

  -- Step 3: scores
  DBMS_OUTPUT.PUT_LINE('===== STEP 3: Scores =====');
  SELECT enrollment_id
  INTO v_enr_id
  FROM enrollments
  WHERE student_id = 1010
    AND course_id = 103;

  pr_record_score(v_enr_id, 87.3, v_message);
  DBMS_OUTPUT.PUT_LINE('T8 Score 87.3 for enrollment ' || v_enr_id || ' (1010 in 103) -> ' || v_message);
  pr_record_score(3, 91.2, v_message);
  DBMS_OUTPUT.PUT_LINE('T9 Score 91.2 for enrollment 3 -> ' || v_message);
  pr_record_score(5, 105, v_message);
  DBMS_OUTPUT.PUT_LINE('T10 Score 105 for enrollment 5 -> ' || v_message);
  pr_record_score(9999, 80, v_message);
  DBMS_OUTPUT.PUT_LINE('T11 Score 80 for enrollment 9999 -> ' || v_message);

  -- Step 4: GPA
  DBMS_OUTPUT.PUT_LINE('===== STEP 4: GPA =====');
  pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('T12 GPA of 1001: ' || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));
  pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('T13 GPA of 1010: ' || TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

  -- Step 5: report
  DBMS_OUTPUT.PUT_LINE('===== STEP 5: Report =====');
  pr_course_report('Computer Science');
END;
/

-----------Step 6: verification---------------------------
-- Still inside the same transaction, so the test rows are visible.
-- T14: number of log rows per action for this run.
SELECT action, COUNT(*) AS rows_this_run
FROM registrar_log
WHERE log_id > :g_start_log_id
GROUP BY action
ORDER BY action;

-- The log rows themselves, to check details, logged_by and logged_at.
SELECT log_id, action, student_id, course_id, details, logged_by,
  TO_CHAR(logged_at, 'DD-MON-YYYY HH24:MI:SS') AS logged_at
FROM registrar_log
WHERE log_id > :g_start_log_id
ORDER BY log_id;

-- Every function and procedure of the module must be VALID.
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
  AND (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
ORDER BY object_type, object_name;

-----------Step 7: clean up---------------------------
-- ROLLBACK undoes Steps 1 to 5 together.
ROLLBACK;

-- T15: back to 70 enrollments and no test rows left in the log.
SELECT COUNT(*) AS enrollment_rows
FROM enrollments;

SELECT COUNT(*) AS test_rows_left_in_log
FROM registrar_log
WHERE log_id > :g_start_log_id;

-- The Step 1 test conditions are undone as well.
SELECT student_id, status
FROM students
WHERE student_id = 1049;

SELECT course_id, max_students
FROM courses
WHERE course_id = 115;
 
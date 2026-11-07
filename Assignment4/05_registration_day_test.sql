-- ============================================================
-- SCRIPT : 05_registration_day_test.sql  (Phase 4)
-- Author : Musabwa Kagisha Jemuel | ID: 20251SEN172
-- Everything runs in ONE transaction and ends with ROLLBACK, so
-- the script can be re-run with identical results.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET PAGESIZE 100
SET DEFINE ON

-- remember the start time to isolate this run's log rows
COLUMN start_ts NEW_VALUE start_ts NOPRINT
SELECT TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI:SS') AS start_ts FROM dual;

DECLARE
  v_msg     VARCHAR2(400);
  v_enr_id  enrollments.enrollment_id%TYPE;
  v_old     students.gpa%TYPE;
  v_new     students.gpa%TYPE;
  c_gpa_fmt CONSTANT VARCHAR2(10) := 'FM0.00';
BEGIN
  -- Step 1: test conditions
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
  DBMS_OUTPUT.PUT_LINE('--- Step 1: conditions set (1049 Suspended, course 115 max 3)');

  -- Step 2: enrollment requests
  DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests');
  FOR r IN (SELECT 'T1' AS test_id, 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
            SELECT 'T2', 1001, 101 FROM dual UNION ALL
            SELECT 'T3', 1016, 110 FROM dual UNION ALL
            SELECT 'T4', 1049, 104 FROM dual UNION ALL
            SELECT 'T5', 1020, 115 FROM dual UNION ALL
            SELECT 'T6', 9999, 101 FROM dual UNION ALL
            SELECT 'T7', 1030, 999 FROM dual)
  LOOP
    pr_enroll_student(r.student_id, r.course_id, v_msg);
    DBMS_OUTPUT.PUT_LINE(r.test_id || ' [' || r.student_id || ' -> ' || r.course_id || ']: ' || v_msg);
  END LOOP;

  -- Step 3: scores
  DBMS_OUTPUT.PUT_LINE('--- Step 3: scores');
  SELECT enrollment_id
  INTO   v_enr_id
  FROM   enrollments
  WHERE  student_id = 1010
  AND    course_id  = 103;

  pr_record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('T8 : ' || v_msg);
  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('T9 : ' || v_msg);
  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('T10: ' || v_msg);
  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('T11: ' || v_msg);

  -- Step 4: GPA
  DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA recalculation');
  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('T12: 1001  ' || TO_CHAR(v_old, c_gpa_fmt) || ' -> ' || TO_CHAR(v_new, c_gpa_fmt));
  pr_recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('T13: 1010  ' || TO_CHAR(v_old, c_gpa_fmt) || ' -> ' || TO_CHAR(v_new, c_gpa_fmt));

  -- Step 5: report
  DBMS_OUTPUT.PUT_LINE('--- Step 5: report');
  pr_course_report('Computer Science');
END;
/

-- Step 6: verification (T14)
SELECT action, COUNT(*) AS log_rows
FROM   registrar_log
WHERE  logged_at >= TO_DATE('&start_ts', 'YYYY-MM-DD HH24:MI:SS')
GROUP  BY action
ORDER  BY action;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;

-- Step 7: clean up (T15)
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS test_log_rows_after_rollback
FROM   registrar_log
WHERE  logged_at >= TO_DATE('&start_ts', 'YYYY-MM-DD HH24:MI:SS');
SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;

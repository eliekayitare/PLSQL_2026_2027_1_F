-- ===========================================
-- SCRIPT  : 05_registration_day_test.sql
-- Purpose : Simulates a busy registration day in ONE transaction and ends with
--           ROLLBACK, so it can be re-run with the same results.
-- Calls   : pr_enroll_student, pr_record_score, pr_recalculate_gpa,
--           pr_course_report (and through them the other helpers)
-- Rules   : R1-R9
-- Author  : Umunyehirwe Jehovah Jireh Amina | ID: 20251SEN247
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
VARIABLE v_base_log NUMBER

-- Baseline: remember the last log row, so Step 6 only counts rows from this run
BEGIN
  SELECT NVL(MAX(log_id), 0) INTO :v_base_log FROM registrar_log;
END;
/

-- Step 1: test conditions
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== STEP 1: Test conditions ===');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
  DBMS_OUTPUT.PUT_LINE('Student 1049 suspended, course 115 limited to 3 seats.');
END;
/

-- Step 2: enrollment requests (cursor FOR loop over a query of the requests)
DECLARE
  v_msg VARCHAR2(200);
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== STEP 2: Enrollment requests ===');
  FOR req IN (
    -- PLACEHOLDER rows: replace with the seven requests from your table
    SELECT 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
    SELECT 1001, 101 FROM dual UNION ALL     -- PLACEHOLDER
    SELECT 1016, 110 FROM dual UNION ALL     -- PLACEHOLDER
    SELECT 1049, 104 FROM dual UNION ALL     -- PLACEHOLDER
    SELECT 1020, 115 FROM dual UNION ALL     -- PLACEHOLDER
    SELECT 9999, 101 FROM dual UNION ALL     -- PLACEHOLDER
    SELECT 1030, 999 FROM dual               -- PLACEHOLDER
  ) LOOP
    pr_enroll_student(req.student_id, req.course_id, v_msg);
    DBMS_OUTPUT.PUT_LINE('Student ' || req.student_id || ', course ' || req.course_id
                         || ' -> ' || v_msg);
  END LOOP;
END;
/

-- Step 3: scores
DECLARE
  v_msg    VARCHAR2(200);
  v_enr_id enrollments.enrollment_id%TYPE;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== STEP 3: Scores ===');

  -- find the new enrollment of student 1010 in course 103 with SQL
  BEGIN
    SELECT enrollment_id
    INTO   v_enr_id
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;

    pr_record_score(v_enr_id, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('1010 / 103 (enrollment ' || v_enr_id || '): ' || v_msg);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('1010 / 103: no enrollment found (the request was rejected)');
  END;

  pr_record_score(3, 91.2, v_msg);    DBMS_OUTPUT.PUT_LINE('Enrollment 3: '    || v_msg);
  pr_record_score(5, 105, v_msg);     DBMS_OUTPUT.PUT_LINE('Enrollment 5: '    || v_msg);
  pr_record_score(9999, 80, v_msg);   DBMS_OUTPUT.PUT_LINE('Enrollment 9999: ' || v_msg);
END;
/

-- Step 4: GPA recalculation
DECLARE
  v_old NUMBER;
  v_new NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== STEP 4: GPA recalculation ===');
  FOR s IN (SELECT 1001 AS student_id FROM dual UNION ALL
            SELECT 1010 FROM dual) LOOP
    pr_recalculate_gpa(s.student_id, v_old, v_new);
    DBMS_OUTPUT.PUT_LINE('Student ' || s.student_id || ': GPA '
                         || NVL(TO_CHAR(v_old), 'none') || ' -> '
                         || NVL(TO_CHAR(v_new), 'none'));
  END LOOP;
END;
/

-- Step 5: report
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== STEP 5: Course report ===');
  pr_course_report('Computer Science');
END;
/

-- Step 6: verification (SQL recap)
-- 6a. log rows per action for this run only
SELECT action, COUNT(*) AS rows_logged
FROM   registrar_log
WHERE  log_id > :v_base_log
GROUP  BY action
ORDER  BY action;

-- 6b. all my functions and procedures should be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
AND    object_name IN ('FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
                       'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
                       'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
                       'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
                       'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_type, object_name;

-- Step 7: clean up
ROLLBACK;

SELECT (SELECT COUNT(*) FROM enrollments)                       AS enrollments_rows,
       (SELECT COUNT(*) FROM registrar_log WHERE log_id > :v_base_log) AS test_log_rows,
       (SELECT status        FROM students WHERE student_id = 1049) AS status_1049,
       (SELECT max_students  FROM courses  WHERE course_id  = 115)  AS max_students_115
FROM   dual;
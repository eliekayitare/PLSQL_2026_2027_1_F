SET SERVEROUTPUT ON

SELECT COUNT(*) AS enrollments_before FROM enrollments;

-- ---------------------------------------------------------------------
-- Step 1: test conditions
-- ---------------------------------------------------------------------
UPDATE students
   SET status = 'Suspended'
 WHERE student_id = 1049;

UPDATE courses
   SET max_students = 3
 WHERE course_id = 115;

DECLARE
  v_msg     VARCHAR2(200);
  v_enr_id  enrollments.enrollment_id%TYPE;
  v_old     students.gpa%TYPE;
  v_new     students.gpa%TYPE;
BEGIN
  -- -------------------------------------------------------------------
  -- Step 2: seven enrollment requests (cursor FOR loop over a query)
  -- -------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('--- Step 2: enrollment requests ---');
  FOR r IN (SELECT 1010 AS student_id, 103 AS course_id FROM dual
            UNION ALL SELECT 1001, 101  FROM dual
            UNION ALL SELECT 1016, 110  FROM dual
            UNION ALL SELECT 1049, 104  FROM dual
            UNION ALL SELECT 1020, 115  FROM dual
            UNION ALL SELECT 9999, 101  FROM dual
            UNION ALL SELECT 1030, 999  FROM dual) LOOP
    pr_enroll_student(r.student_id, r.course_id, v_msg);
    DBMS_OUTPUT.PUT_LINE('Request ' || r.student_id || ' in ' || r.course_id
                         || ': ' || v_msg);
  END LOOP;

  -- -------------------------------------------------------------------
  -- Step 3: scores. The enrollment ID for 1010/103 is looked up with SQL.
  -- -------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('--- Step 3: scores ---');
  SELECT enrollment_id
    INTO v_enr_id
    FROM enrollments
   WHERE student_id = 1010
     AND course_id  = 103;

  pr_record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('Enrollment ' || v_enr_id || ' (1010/103), score 87.3: ' || v_msg);

  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('Enrollment 3, score 91.2: ' || v_msg);

  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('Enrollment 5, score 105: ' || v_msg);

  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('Enrollment 9999, score 80: ' || v_msg);

  -- -------------------------------------------------------------------
  -- Step 4: GPA recalculation for students 1001 and 1010
  -- -------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA ---');
  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('Student 1001: ' || v_old || ' -> ' || v_new);

  pr_recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('Student 1010: ' || v_old || ' -> ' || v_new);

  -- -------------------------------------------------------------------
  -- Step 5: course report for Computer Science
  -- -------------------------------------------------------------------
  DBMS_OUTPUT.PUT_LINE('--- Step 5: course report ---');
  pr_course_report('Computer Science');
END;
/

-- ---------------------------------------------------------------------
-- Step 6: verification (run before the ROLLBACK, while the log rows exist)
-- ---------------------------------------------------------------------
SELECT action,
       COUNT(*) AS rows_logged
  FROM registrar_log
 GROUP BY action
 ORDER BY action;

SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_name;

-- ---------------------------------------------------------------------
-- Step 7: clean up. Undo the whole test and check the result.
-- ---------------------------------------------------------------------
ROLLBACK;

SELECT COUNT(*) AS enrollments_after FROM enrollments;

SELECT COUNT(*) AS log_rows_after FROM registrar_log;

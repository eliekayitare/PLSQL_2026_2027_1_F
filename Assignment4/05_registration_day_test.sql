--=====================================================
--Phase 4: Registration Day Integration Test
--05.registration_day_test.sql
--Author  : Nadia Niyompano | ID:29124
--Runs in ONE transaction and ends with ROLLBACK, so it is repeatable.
--
SET SERVEROUTPUT ON 
--=====================================================
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS log_rows_before  FROM registrar_log;

DECLARE
v_msg  VARCHAR2(500);
v_enr_id enrollments.enrollment_id%TYPE;
v_old_gpa students.gpa%TYPE;
v_new_gpa students.gpa%TYPE;
v_start_log_id NUMBER;    
v_cnt  NUMBER;
BEGIN

SELECT NVL(MAX(log_id), 0) INTO v_start_log_id FROM registrar_log;

DBMS_OUTPUT.PUT_LINE('===== REGISTRATION DAY TEST =====');
--STEP 1: Test conditions
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3  WHERE course_id  = 115;
DBMS_OUTPUT.PUT_LINE('Step 1: student 1049 suspended, course 115 limited to 3 seats');

--STEP 2: Enrollment requests (cursor FOR loop over a query)
DBMS_OUTPUT.PUT_LINE('--- Step 2: Enrollment requests ---');
FOR req IN (
SELECT 'T1' AS test_id, 1010 AS student_id,103 AS course_id FROM dual UNION ALL
SELECT 'T2', 1001, 101 FROM dual UNION ALL
SELECT 'T3', 1016, 110 FROM dual UNION ALL
SELECT 'T4', 1049, 104 FROM dual UNION ALL
SELECT 'T5', 1020, 115 FROM dual UNION ALL
SELECT 'T6', 9999, 101 FROM dual UNION ALL
SELECT 'T7', 1030, 999 FROM dual
ORDER BY 1)LOOP
BEGIN
v_msg := NULL;
pr_enroll_student(req.student_id, req.course_id, v_msg);
DBMS_OUTPUT.PUT_LINE(req.test_id || ' | enroll ' || req.student_id ||' in ' || req.course_id || ' -> ' || v_msg);
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE(req.test_id || ' | UNEXPECTED ERROR: ' || SQLERRM);
END;
END LOOP;
--STEP 3: Scores

 DBMS_OUTPUT.PUT_LINE('--- Step 3: Scores ---');
  SELECT enrollment_id INTO v_enr_id
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;


  pr_record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('T8  | 87.3 for 1010 in 103 (enrollment ' || v_enr_id || ') -> ' || v_msg);

  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('T9  | 91.2 for enrollment 3 -> ' || v_msg);

  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('T10 | 105 for enrollment 5 -> ' || v_msg);

  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('T11 | 80 for enrollment 9999 -> ' || v_msg);


-- STEP 4: GPA recalculation (old and new values)

  DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA recalculation ---');
  pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('T12 | student 1001: ' || TO_CHAR(v_old_gpa, 'FM0.00') ||
                       ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));
  pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('T13 | student 1010: ' || TO_CHAR(v_old_gpa, 'FM0.00') ||
                       ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));


--STEP 5: Report

  DBMS_OUTPUT.PUT_LINE('--- Step 5: Course report ---');
  pr_course_report('Computer Science');


--STEP 6: Verification (SQL recap)

  DBMS_OUTPUT.PUT_LINE('--- Step 6: REGISTRAR_LOG rows per action (this run) ---');
  FOR r IN (SELECT action, COUNT(*) AS n
            FROM   registrar_log
            WHERE  log_id > v_start_log_id          -- only rows from this run
            GROUP  BY action
            ORDER  BY action) LOOP
    DBMS_OUTPUT.PUT_LINE('T14 | ' || RPAD(r.action, 18) || r.n);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('--- Step 6: Status of my functions and procedures ---');
  FOR o IN (SELECT object_name, object_type, status
            FROM   user_objects
            WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
            ORDER  BY object_type, object_name) LOOP
    DBMS_OUTPUT.PUT_LINE(RPAD(o.object_type, 10) || RPAD(o.object_name, 30) || o.status);
  END LOOP;

  SELECT COUNT(*) INTO v_cnt
  FROM   user_objects
  WHERE  object_type IN ('FUNCTION', 'PROCEDURE') AND status <> 'VALID';
  DBMS_OUTPUT.PUT_LINE('Objects NOT valid: ' || v_cnt);

--   STEP 7: Clean up
   
ROLLBACK;
DBMS_OUTPUT.PUT_LINE('--- Step 7: ROLLBACK done ---');

SELECT COUNT(*) INTO v_cnt FROM enrollments;
DBMS_OUTPUT.PUT_LINE('T15 | enrollments after rollback: ' || v_cnt);
SELECT COUNT(*) INTO v_cnt FROM registrar_log WHERE log_id > v_start_log_id;
DBMS_OUTPUT.PUT_LINE('T15 | test rows left in registrar_log: ' || v_cnt);
END;
/

-- Step 7 proof with plain SQL (run after the block)
SELECT COUNT(*) AS enrollments_after FROM enrollments;          
SELECT COUNT(*) AS log_rows_after    FROM registrar_log;         
SELECT student_id, status FROM students WHERE student_id = 1049; 
SELECT course_id, max_students FROM courses WHERE course_id = 115; 

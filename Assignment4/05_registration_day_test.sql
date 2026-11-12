05_registration_day_test.sql
-- Phase 4: Registration Day integration test (single transaction, ends with ROLLBACK)
-- Author: MBABAZI KEZA Fidelis | ID: 20251SEN178
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  v_msg VARCHAR2(200);
  v_enr_id enrollments.enrollment_id%TYPE;
  v_old students.gpa%TYPE;
  v_new students.gpa%TYPE;
BEGIN
  -- Step 1: test conditions
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses SET max_students = 3 WHERE course_id = 115;

  -- Step 2: enrollment requests
  FOR r IN (SELECT 1010 sid, 103 cid FROM dual UNION ALL
            SELECT 1001, 101 FROM dual UNION ALL
            SELECT 1016, 110 FROM dual UNION ALL
            SELECT 1049, 104 FROM dual UNION ALL
            SELECT 1020, 115 FROM dual UNION ALL
            SELECT 9999, 101 FROM dual UNION ALL
            SELECT 1030, 999 FROM dual) LOOP
    pr_enroll_student(r.sid, r.cid, v_msg);
    DBMS_OUTPUT.PUT_LINE('Enroll ' || r.sid || ' in ' || r.cid || ' -> ' || v_msg);
  END LOOP;

  -- Step 3: scores
  SELECT enrollment_id INTO v_enr_id FROM enrollments
   WHERE student_id = 1010 AND course_id = 103;
  pr_record_score(v_enr_id, 87.3, v_msg); DBMS_OUTPUT.PUT_LINE('Score 87.3 (1010/103) -> ' || v_msg);
  pr_record_score(3, 91.2, v_msg); DBMS_OUTPUT.PUT_LINE('Score 91.2 (enr 3) -> ' || v_msg);
  pr_record_score(5, 105, v_msg); DBMS_OUTPUT.PUT_LINE('Score 105 (enr 5) -> ' || v_msg);
  pr_record_score(9999, 80, v_msg); DBMS_OUTPUT.PUT_LINE('Score 80 (enr 9999) -> ' || v_msg);

  -- Step 4: GPA
  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('GPA 1001: ' || v_old || ' -> ' || v_new);
  pr_recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('GPA 1010: ' || v_old || ' -> ' || v_new);

  -- Step 5: report
  pr_course_report('Computer Science');
END;
/

-- Step 6: verification (same transaction, nothing committed yet)
SELECT action, COUNT(*) AS rows_in_log FROM registrar_log GROUP BY action ORDER BY action;

SELECT object_name, object_type, status FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
AND (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
ORDER BY object_type, object_name;

-- Step 7: clean up
ROLLBACK;
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback FROM registrar_log;
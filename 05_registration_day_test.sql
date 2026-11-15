-- ============================================================
-- 05_registration_day_test.sql   (Phase 4: Registration Day integration test)
-- Project : AUCA Registrar Module  |  Course: INSY 8311
-- Author  : [uwase cathy] | ID: [29078]
-- Everything runs in ONE transaction and ends with ROLLBACK, so the script can be
-- re-run again and again with the same results.
-- IMPORTANT: run it as a script (F5 in SQL Developer) and make sure AUTO-COMMIT
-- is OFF, otherwise the test data would be saved.
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
  v_msg        VARCHAR2(400);
  v_base_log   NUMBER;       -- last log_id before the test (to count only THIS run)
  v_enr_1010   enrollments.enrollment_id%TYPE;
  v_old_gpa    students.gpa%TYPE;
  v_new_gpa    students.gpa%TYPE;
  v_count      NUMBER;
  v_invalid    NUMBER;
BEGIN
  SELECT NVL(MAX(log_id), 0) INTO v_base_log FROM registrar_log;

  DBMS_OUTPUT.PUT_LINE('===== STEP 1: TEST CONDITIONS =====');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
  DBMS_OUTPUT.PUT_LINE('Student 1049 set to Suspended; course 115 max_students set to 3');

  DBMS_OUTPUT.PUT_LINE('===== STEP 2: ENROLLMENT REQUESTS =====');
  FOR req IN (SELECT 'T1' AS test_id, 1010 AS student_id, 103 AS course_id FROM dual UNION ALL
              SELECT 'T2', 1001, 101 FROM dual UNION ALL
              SELECT 'T3', 1016, 110 FROM dual UNION ALL
              SELECT 'T4', 1049, 104 FROM dual UNION ALL
              SELECT 'T5', 1020, 115 FROM dual UNION ALL
              SELECT 'T6', 9999, 101 FROM dual UNION ALL
              SELECT 'T7', 1030, 999 FROM dual
              ORDER BY test_id) LOOP
    pr_enroll_student(req.student_id, req.course_id, v_msg);
    DBMS_OUTPUT.PUT_LINE(req.test_id || ': enroll ' || req.student_id || ' in '
                         || req.course_id || ' -> ' || v_msg);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('===== STEP 3: SCORES =====');
  -- Find the new enrollment's ID with SQL; never type it
  SELECT enrollment_id INTO v_enr_1010
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;

  pr_record_score(v_enr_1010, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('T8 : score 87.3 for enrollment ' || v_enr_1010 || ' -> ' || v_msg);

  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('T9 : score 91.2 for enrollment 3 -> ' || v_msg);

  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('T10: score 105 for enrollment 5 -> ' || v_msg);

  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('T11: score 80 for enrollment 9999 -> ' || v_msg);

  DBMS_OUTPUT.PUT_LINE('===== STEP 4: GPA =====');
  pr_recalculate_gpa(1001, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('T12: student 1001 GPA ' || TO_CHAR(v_old_gpa, 'FM0.00')
                       || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));
  pr_recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('T13: student 1010 GPA ' || TO_CHAR(v_old_gpa, 'FM0.00')
                       || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

  DBMS_OUTPUT.PUT_LINE('===== STEP 5: REPORT =====');
  pr_course_report('Computer Science');

  DBMS_OUTPUT.PUT_LINE('===== STEP 6: VERIFICATION =====');
  DBMS_OUTPUT.PUT_LINE('T14: REGISTRAR_LOG rows per action in this run:');
  FOR r IN (SELECT action, COUNT(*) AS n
            FROM   registrar_log
            WHERE  log_id > v_base_log
            GROUP  BY action
            ORDER  BY action) LOOP
    DBMS_OUTPUT.PUT_LINE('   ' || RPAD(r.action, 16) || r.n);
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Module objects in USER_OBJECTS:');
  FOR o IN (SELECT object_name, object_type, status
            FROM   user_objects
            WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
            AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
            ORDER  BY object_type, object_name) LOOP
    DBMS_OUTPUT.PUT_LINE('   ' || RPAD(o.object_type, 10) || RPAD(o.object_name, 26) || o.status);
  END LOOP;

  SELECT COUNT(*) INTO v_invalid
  FROM   user_objects
  WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
  AND   (object_name LIKE 'FN\_%' ESCAPE '\' OR object_name LIKE 'PR\_%' ESCAPE '\')
  AND    status <> 'VALID';
  DBMS_OUTPUT.PUT_LINE('Invalid objects: ' || v_invalid);

  DBMS_OUTPUT.PUT_LINE('===== STEP 7: CLEAN UP =====');
  ROLLBACK;                                         -- undoes steps 1 to 5

  SELECT COUNT(*) INTO v_count FROM enrollments;
  DBMS_OUTPUT.PUT_LINE('T15: enrollments after ROLLBACK: ' || v_count);

  SELECT COUNT(*) INTO v_count FROM registrar_log WHERE log_id > v_base_log;
  DBMS_OUTPUT.PUT_LINE('T15: log rows from this test after ROLLBACK: ' || v_count);
END;
/

-- Step 7 proof in plain SQL (separate statements, for the screenshot)
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS registrar_log_rows_total   FROM registrar_log;
SELECT student_id, status FROM students WHERE student_id = 1049;   -- back to its old status
SELECT course_id, max_students FROM courses WHERE course_id = 115; -- back to its old capacity

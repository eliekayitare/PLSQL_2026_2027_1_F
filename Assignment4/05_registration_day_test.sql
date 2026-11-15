--============================================================
-- Phase 4: Registration Day integration test
-- One anonymous block, ends with ROLLBACK, safe to re-run.
--author: Karinijabo Lynda/20251IMA041
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
 DECLARE
  v_msg    VARCHAR2(4000);
  v_enr_id enrollments.enrollment_id%TYPE;
  v_old    students.gpa%TYPE;
  v_new    students.gpa%TYPE;
  v_n      NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Step 1: test conditions ===');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
 
  DBMS_OUTPUT.PUT_LINE('=== Step 2: enrollment requests ===');
  FOR r IN (SELECT 'T1' AS test_no, 1010 AS sid, 103 AS cid FROM dual UNION ALL
            SELECT 'T2', 1001, 101 FROM dual UNION ALL
            SELECT 'T3', 1016, 110 FROM dual UNION ALL
            SELECT 'T4', 1049, 104 FROM dual UNION ALL
            SELECT 'T5', 1020, 115 FROM dual UNION ALL
            SELECT 'T6', 9999, 101 FROM dual UNION ALL
            SELECT 'T7', 1030, 999 FROM dual)
  LOOP
    pr_enroll_student(r.sid, r.cid, v_msg);
    DBMS_OUTPUT.PUT_LINE(r.test_no || ' Enroll ' || r.sid || ' in ' || r.cid || ' -> ' || v_msg);
  END LOOP;
 
  DBMS_OUTPUT.PUT_LINE('=== Step 3: scores ===');
  SELECT enrollment_id INTO v_enr_id
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;
  pr_record_score(v_enr_id, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('T8  Score 87.3 for 1010 in 103 -> ' || v_msg);
 
  pr_record_score(3, 91.2, v_msg);
  DBMS_OUTPUT.PUT_LINE('T9  Score 91.2 for enrollment 3 -> ' || v_msg);
 
  pr_record_score(5, 105, v_msg);
  DBMS_OUTPUT.PUT_LINE('T10 Score 105 for enrollment 5 -> ' || v_msg);
 
  pr_record_score(9999, 80, v_msg);
  DBMS_OUTPUT.PUT_LINE('T11 Score 80 for enrollment 9999 -> ' || v_msg);
 
  DBMS_OUTPUT.PUT_LINE('=== Step 4: GPA recalculation ===');
  pr_recalculate_gpa(1001, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('T12 GPA of 1001: ' || v_old || ' -> ' || v_new);
  pr_recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('T13 GPA of 1010: ' || v_old || ' -> ' || v_new);
 
  DBMS_OUTPUT.PUT_LINE('=== Step 5: report ===');
  pr_course_report('Computer Science');
 
  DBMS_OUTPUT.PUT_LINE('=== Step 6: verification ===');
  DBMS_OUTPUT.PUT_LINE('T14 Log rows per action:');
  FOR r IN (SELECT action, COUNT(*) AS n
            FROM   registrar_log
            GROUP BY action
            ORDER BY action)
  LOOP
    DBMS_OUTPUT.PUT_LINE('   ' || r.action || ' ' || r.n);
  END LOOP;
 
  DBMS_OUTPUT.PUT_LINE('Functions and procedures (USER_OBJECTS):');
  FOR r IN (SELECT object_name, object_type, status
            FROM   user_objects
            WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
            AND   (object_name LIKE 'FN\%' ESCAPE '\' OR object_name LIKE 'PR\%' ESCAPE '\')
            ORDER BY object_type, object_name)
  LOOP
    DBMS_OUTPUT.PUT_LINE('   ' || RPAD(r.object_type, 10) || RPAD(r.object_name, 28) || r.status);
  END LOOP;
 
  DBMS_OUTPUT.PUT_LINE('=== Step 7: clean up ===');
  ROLLBACK;
 
  SELECT COUNT(*) INTO v_n FROM enrollments;
  DBMS_OUTPUT.PUT_LINE('T15 Enrollments after ROLLBACK: ' || v_n);
  SELECT COUNT(*) INTO v_n FROM registrar_log;
  DBMS_OUTPUT.PUT_LINE('T15 Registrar_log rows after ROLLBACK: ' || v_n);
END;
/



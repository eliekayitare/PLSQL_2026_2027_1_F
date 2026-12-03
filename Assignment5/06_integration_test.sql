-- ===========================================
-- SCRIPT  : 06_integration_test.sql (Phase 5.1)
-- Purpose : run tests P1-P15 in ONE transaction, then ROLLBACK
--Author  : Nadia Niyompano | ID: 29124
-- ===========================================
SET SERVEROUTPUT ON


-- Baselines taken BEFORE the transaction work
--COLUMN mx NEW_VALUE v_max_log NOPRINT
SELECT NVL(MAX(log_id), 0) AS mx FROM registrar_log;
SELECT COUNT(*) AS enrollments_before FROM enrollments;

-- Test conditions
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3 WHERE course_id  = 115;

DECLARE
v_msg VARCHAR2(200);
v_enr NUMBER;
v_old NUMBER;
v_new NUMBER;
v_s_before NUMBER;
v_s_after NUMBER;
BEGIN
registrar_pkg.reset_session;

registrar_pkg.enroll_student(1010, 103, v_msg);      
DBMS_OUTPUT.PUT_LINE('P1 : ' || v_msg);
registrar_pkg.enroll_student(1001, 'CS101', v_msg);  
DBMS_OUTPUT.PUT_LINE('P2 : ' || v_msg);
registrar_pkg.enroll_student(1016, 'CS501', v_msg);  
DBMS_OUTPUT.PUT_LINE('P3 : ' || v_msg);
registrar_pkg.enroll_student(1049, 104, v_msg);      
DBMS_OUTPUT.PUT_LINE('P4 : ' || v_msg);
registrar_pkg.enroll_student(1020, 'ENG101', v_msg); 
DBMS_OUTPUT.PUT_LINE('P5 : ' || v_msg);
registrar_pkg.enroll_student(1030, 'XX999', v_msg);  
DBMS_OUTPUT.PUT_LINE('P6 : ' || v_msg);

DBMS_OUTPUT.PUT_LINE('P7 : seats_left(103)=' || reg_util_pkg.seats_left(103)
|| '  seats_left(''CS202'')=' || reg_util_pkg.seats_left('CS202'));

--   P1 enrollment found with SQL, not typed
  SELECT enrollment_id INTO v_enr FROM enrollments
  WHERE  student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_enr, 87.3, v_msg);      
DBMS_OUTPUT.PUT_LINE('P8 : ' || v_msg);

  SELECT score INTO v_s_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);           
  DBMS_OUTPUT.PUT_LINE('P9 : ' || v_msg);
  SELECT score INTO v_s_after  FROM enrollments WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('P9 : score before=' || v_s_before || ' after=' || v_s_after);

  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  DBMS_OUTPUT.PUT_LINE('P11: 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
 || ' ; 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  DBMS_OUTPUT.PUT_LINE('P12:');
  registrar_pkg.print_session_summary;

  registrar_pkg.reset_session;
  DBMS_OUTPUT.PUT_LINE('P13:');
  registrar_pkg.print_session_summary;
END;
/

-- P14: private function from outside. Run it once, take the screenshot
-- (PLS-00302: component 'CAN_ENROLL' must be declared), then keep it commented.
-- BEGIN
--   DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /

-- README Q3: run the summary AFTER the rollback, before reset_session, so
-- do this step right after ROLLBACK below.
ROLLBACK;

-- P15 proof
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;  
SELECT COUNT(*) AS test_rows_in_log FROM registrar_log WHERE log_id > &v_max_log; 
SELECT student_id, status FROM students WHERE student_id = 1049; 

-- Q3 observation: counters after ROLLBACK (before any reset_session)
EXEC registrar_pkg.print_session_summary;

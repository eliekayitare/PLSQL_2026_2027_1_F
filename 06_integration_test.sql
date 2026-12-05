SET SERVEROUTPUT ON SIZE UNLIMITED
-- All DML below is rolled back. Run this file after packages 02-05.
PROMPT === Pre-test counts ===
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS log_before FROM registrar_log;
SAVEPOINT assignment5_test;
UPDATE students SET status='Suspended' WHERE student_id=1049;
UPDATE courses SET max_students=3 WHERE course_id=115;

DECLARE
  v_msg VARCHAR2(400); v_p1_id NUMBER; v_old NUMBER; v_new NUMBER;
  v_before NUMBER; v_after NUMBER;
BEGIN
  registrar_pkg.enroll_student(1010,103,v_msg);
  dbms_output.put_line('P1 '||v_msg);
  SELECT MAX(enrollment_id) INTO v_p1_id FROM enrollments
    WHERE student_id=1010 AND course_id=103;
  registrar_pkg.enroll_student(1001,'CS101',v_msg);
  dbms_output.put_line('P2 '||v_msg);
  registrar_pkg.enroll_student(1016,'CS501',v_msg);
  dbms_output.put_line('P3 '||v_msg);
  registrar_pkg.enroll_student(1049,104,v_msg);
  dbms_output.put_line('P4 '||v_msg);
  registrar_pkg.enroll_student(1020,'ENG101',v_msg);
  dbms_output.put_line('P5 '||v_msg);
  registrar_pkg.enroll_student(1030,'XX999',v_msg);
  dbms_output.put_line('P6 '||v_msg);
  dbms_output.put_line('P7 seats by ID='||reg_util_pkg.seats_left(103)||
                       ', by code='||reg_util_pkg.seats_left('CS202'));
  registrar_pkg.record_score(v_p1_id,87.3,v_msg);
  dbms_output.put_line('P8 '||v_msg);
  SELECT score INTO v_before FROM enrollments WHERE enrollment_id=5;
  registrar_pkg.record_score(5,105,v_msg);
  SELECT score INTO v_after FROM enrollments WHERE enrollment_id=5;
  dbms_output.put_line('P9 '||v_msg||'; unchanged='||
    CASE WHEN v_before=v_after OR (v_before IS NULL AND v_after IS NULL)
         THEN 'YES' ELSE 'NO' END);
  registrar_pkg.recalculate_gpa(1010,v_old,v_new);
  dbms_output.put_line('P10 GPA '||v_old||' -> '||v_new);
  dbms_output.put_line('P11 student 1001='||
    reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))||
    ', student 1010='||reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));
  dbms_output.put_line('P12'); registrar_pkg.print_session_summary;
END;
/
-- P14: deliberately excluded from the runnable file because it must fail.
-- To capture the required PLS-00302 screenshot, run separately and then undo:
-- DECLARE v_result VARCHAR2(50);
-- BEGIN v_result := registrar_pkg.can_enroll(1010,103); END;
-- /
PROMPT === P15 rollback and count check ===
ROLLBACK TO assignment5_test;
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_after_rollback FROM registrar_log;
-- The before/after log counts must match: no test log row remains.
PROMPT === State after rollback (the package state is session memory) ===
BEGIN
  registrar_pkg.print_session_summary;
  dbms_output.put_line('P13 after reset');
  registrar_pkg.reset_session;
  registrar_pkg.print_session_summary;
END;
/

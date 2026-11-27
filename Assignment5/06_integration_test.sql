SET SERVEROUTPUT ON SIZE UNLIMITED
SET PAGESIZE 120
SET LINESIZE 220

VARIABLE log_start NUMBER

-- Everything from the test condition to the ROLLBACK is one
-- transaction. No package commits or rolls back (R9).
DECLARE
  v_message       VARCHAR2(400);
  v_enrollment_id enrollments.enrollment_id%TYPE;
  v_old_gpa       NUMBER;
  v_new_gpa       NUMBER;
  v_seats_id      NUMBER;
  v_seats_code    NUMBER;
  v_tuition_1001  NUMBER;
  v_tuition_1010  NUMBER;
  v_count         NUMBER;
BEGIN
  SELECT NVL(MAX(log_id), 0)
  INTO   :log_start
  FROM   registrar_log;

  UPDATE students
  SET    status = 'Suspended'
  WHERE  student_id = 1049;

  UPDATE courses
  SET    max_students = 3
  WHERE  course_id = 115;

  DBMS_OUTPUT.PUT_LINE('=== Registrar Module 2.0 - integration test ===');

  registrar_pkg.enroll_student(1010, 103, v_message);
  DBMS_OUTPUT.PUT_LINE('P1  ' || v_message);

  registrar_pkg.enroll_student(1001, 'CS101', v_message);
  DBMS_OUTPUT.PUT_LINE('P2  ' || v_message);

  registrar_pkg.enroll_student(1016, 'CS501', v_message);
  DBMS_OUTPUT.PUT_LINE('P3  ' || v_message);

  registrar_pkg.enroll_student(1049, 104, v_message);
  DBMS_OUTPUT.PUT_LINE('P4  ' || v_message);

  registrar_pkg.enroll_student(1020, 'ENG101', v_message);
  DBMS_OUTPUT.PUT_LINE('P5  ' || v_message);

  registrar_pkg.enroll_student(1030, 'XX999', v_message);
  DBMS_OUTPUT.PUT_LINE('P6  ' || v_message);

  v_seats_id   := reg_util_pkg.seats_left(103);
  v_seats_code := reg_util_pkg.seats_left('CS202');
  DBMS_OUTPUT.PUT_LINE('P7  seats_left(103) = ' || v_seats_id ||
                       ', seats_left(''CS202'') = ' || v_seats_code);

  -- The enrollment ID created in P1 is found, never typed.
  SELECT enrollment_id
  INTO   v_enrollment_id
  FROM   enrollments
  WHERE  student_id = 1010
    AND  course_id = 103;

  registrar_pkg.record_score(v_enrollment_id, 87.3, v_message);
  DBMS_OUTPUT.PUT_LINE('P8  ' || v_message);

  registrar_pkg.record_score(5, 105, v_message);
  DBMS_OUTPUT.PUT_LINE('P9  ' || v_message);

  registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  DBMS_OUTPUT.PUT_LINE('P10 ' ||
                       NVL(TO_CHAR(v_old_gpa, 'FM990.00'),
                           reg_constants_pkg.c_not_available) || ' -> ' ||
                       NVL(TO_CHAR(v_new_gpa, 'FM990.00'),
                           reg_constants_pkg.c_not_available));

  v_tuition_1001 := report_pkg.tuition_for_student(1001);
  v_tuition_1010 := report_pkg.tuition_for_student(1010);
  DBMS_OUTPUT.PUT_LINE('P11 1001: ' ||
                       reg_util_pkg.format_rwf(v_tuition_1001) ||
                       ' | 1010: ' ||
                       reg_util_pkg.format_rwf(v_tuition_1010));

  DBMS_OUTPUT.PUT_LINE('P12 before reset_session');
  registrar_pkg.print_session_summary;

  registrar_pkg.reset_session;
  DBMS_OUTPUT.PUT_LINE('P13 after reset_session');
  registrar_pkg.print_session_summary;

  ROLLBACK;

  SELECT COUNT(*)
  INTO   v_count
  FROM   enrollments;

  DBMS_OUTPUT.PUT_LINE('P15 enrollments after rollback: ' || v_count);

  SELECT COUNT(*)
  INTO   v_count
  FROM   registrar_log
  WHERE  log_id > :log_start;

  DBMS_OUTPUT.PUT_LINE('P15 test rows left in REGISTRAR_LOG: ' || v_count);
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('Test failed and was rolled back: ' || SQLERRM);
    RAISE;
END;
/

-- P15 proof repeated as plain SQL, outside the PL/SQL block.
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS test_log_rows_after_rollback
FROM   registrar_log
WHERE  log_id > :log_start;

-- -----------------------------------------------------------
-- P14: can_enroll is private. Uncommenting the three lines
-- below and running the script produces PLS-00302, "component
-- 'CAN_ENROLL' must be declared". The screenshot of that error
-- is in the PDF report; the call is commented out so that the
-- rest of the integration script still runs to completion.
-- -----------------------------------------------------------
-- BEGIN
--   registrar_pkg.can_enroll(1010, 103);
-- END;
-- /

-- README question 3: one more rejection, then a rollback with
-- no reset_session in between. The counters survive the ROLLBACK
-- because they are package variables, not table rows.
DECLARE
  v_message VARCHAR2(400);
BEGIN
  registrar_pkg.reset_session;
  registrar_pkg.enroll_student(1001, 101, v_message);
  DBMS_OUTPUT.PUT_LINE('Q3 before ROLLBACK: ' || v_message);
  registrar_pkg.print_session_summary;

  ROLLBACK;

  DBMS_OUTPUT.PUT_LINE('Q3 after ROLLBACK:');
  registrar_pkg.print_session_summary;
END;
/

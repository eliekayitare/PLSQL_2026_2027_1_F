-- Phase 5.1: integration test (single transaction, rolled back at the end)
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

VARIABLE v_enr_before NUMBER
VARIABLE v_log_before NUMBER
BEGIN
  SELECT COUNT(*) INTO :v_enr_before FROM enrollments;
  SELECT COUNT(*) INTO :v_log_before FROM registrar_log;
END;
/

-- test conditions
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

DECLARE
  v_msg    VARCHAR2(400);
  v_enr_id NUMBER;
  v_old    NUMBER;
  v_new    NUMBER;
  v_s_a    NUMBER;
  v_s_b    NUMBER;
  v_before NUMBER;
  v_after  NUMBER;

  PROCEDURE show(p_test VARCHAR2, p_expected VARCHAR2, p_actual VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5) || RPAD(p_expected, 38) || p_actual);
  END show;
BEGIN
  DBMS_OUTPUT.PUT_LINE(RPAD('Test', 5) || RPAD('Expected', 38) || 'Actual');

  registrar_pkg.enroll_student(1010, 103, v_msg);
  show('P1', 'Enrolled', v_msg);

  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  show('P2', 'Rejected: ALREADY ENROLLED', v_msg);

  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  show('P3', 'Rejected: GPA TOO LOW', v_msg);

  registrar_pkg.enroll_student(1049, 104, v_msg);
  show('P4', 'Rejected: STUDENT NOT ACTIVE', v_msg);

  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  show('P5', 'Rejected: COURSE FULL', v_msg);

  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  show('P6', 'Rejected: COURSE NOT FOUND', v_msg);

  v_s_a := reg_util_pkg.seats_left(103);
  v_s_b := reg_util_pkg.seats_left('CS202');
  show('P7', 'Both return 14', v_s_a || ' and ' || v_s_b);

  -- enrollment created in P1, found with SQL
  SELECT MAX(enrollment_id) INTO v_enr_id
  FROM   enrollments WHERE student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
  show('P8', 'Score saved: 87.5 (B)', v_msg);

  SELECT score INTO v_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT score INTO v_after FROM enrollments WHERE enrollment_id = 5;
  show('P9', 'Rejected, score unchanged',
       v_msg || ' | score ' || v_before || ' -> ' || v_after);

  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  show('P10', '2.80 -> 3.05', TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  show('P11', 'RWF 2,100,000 and RWF 1,500,000',
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) || ' and ' ||
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  DBMS_OUTPUT.PUT_LINE('P12 expected: Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA 1');
  registrar_pkg.print_session_summary;

  registrar_pkg.reset_session;
  DBMS_OUTPUT.PUT_LINE('P13 expected: all counters 0');
  registrar_pkg.print_session_summary;

  -- P14: private routine must not be callable from outside.
  -- Uncomment, run, take the screenshot (PLS-00302), then comment it out again:
  -- DECLARE v VARCHAR2(50); BEGIN v := registrar_pkg.can_enroll(1010, 103); END;
END;
/

-- P15 (still inside the transaction) then ROLLBACK
ROLLBACK;

SELECT COUNT(*) AS enrollments_after_rollback, :v_enr_before AS expected FROM enrollments;
SELECT COUNT(*) AS log_rows_after_rollback,    :v_log_before AS expected FROM registrar_log;
SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;

-- README question 3: run it again BEFORE reset_session and compare with the counters above
-- EXEC registrar_pkg.print_session_summary

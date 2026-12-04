SET SERVEROUTPUT ON

DECLARE
  v_msg      VARCHAR2(400);
  v_enr_id   NUMBER;
  v_old      NUMBER;
  v_new      NUMBER;
  v_before   NUMBER;
  v_after    NUMBER;
  v_cnt      NUMBER;
  v_max_log  NUMBER;
BEGIN
  -- baseline
  SELECT NVL(MAX(log_id), 0) INTO v_max_log FROM registrar_log;
  SELECT COUNT(*) INTO v_cnt FROM enrollments;
  DBMS_OUTPUT.PUT_LINE('Enrollments before: ' || v_cnt);

  -- prepare test conditions (same transaction)
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

  -- P1-P6
  registrar_pkg.enroll_student(1010, 103, v_msg);      DBMS_OUTPUT.PUT_LINE('P1: ' || v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);  DBMS_OUTPUT.PUT_LINE('P2: ' || v_msg);
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);  DBMS_OUTPUT.PUT_LINE('P3: ' || v_msg);
  registrar_pkg.enroll_student(1049, 104, v_msg);      DBMS_OUTPUT.PUT_LINE('P4: ' || v_msg);
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg); DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);  DBMS_OUTPUT.PUT_LINE('P6: ' || v_msg);

  -- P7
  DBMS_OUTPUT.PUT_LINE('P7: seats_left(103)=' || reg_util_pkg.seats_left(103) ||
                       ', seats_left(''CS202'')=' || reg_util_pkg.seats_left('CS202'));

  -- P8 (enrollment found with SQL, not typed)
  SELECT enrollment_id INTO v_enr_id
  FROM enrollments WHERE student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_enr_id, 87.3, v_msg);   DBMS_OUTPUT.PUT_LINE('P8: ' || v_msg);

  -- P9 (score of enrollment 5 before and after)
  SELECT score INTO v_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT score INTO v_after  FROM enrollments WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('P9: ' || v_msg || ' | score before=' || v_before || ', after=' || v_after);

  -- P10
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  -- P11
  DBMS_OUTPUT.PUT_LINE('P11: 1001=' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) ||
                       ', 1010=' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  -- P12
  DBMS_OUTPUT.PUT_LINE('--- P12 summary ---');
  registrar_pkg.print_session_summary;

  -- ROLLBACK, then README Q3 check (before reset_session)
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('--- Summary after ROLLBACK (README Q3) ---');
  registrar_pkg.print_session_summary;

  -- P13
  registrar_pkg.reset_session;
  DBMS_OUTPUT.PUT_LINE('--- P13 summary after reset ---');
  registrar_pkg.print_session_summary;

  -- P15 proof
  SELECT COUNT(*) INTO v_cnt FROM enrollments;
  DBMS_OUTPUT.PUT_LINE('P15: enrollments after ROLLBACK = ' || v_cnt);
  SELECT COUNT(*) INTO v_cnt FROM registrar_log WHERE log_id > v_max_log;
  DBMS_OUTPUT.PUT_LINE('P15: test rows left in REGISTRAR_LOG = ' || v_cnt);
END;
/
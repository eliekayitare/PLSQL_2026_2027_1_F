-- ===========================================
-- 06_integration_test.sql  (Phase 5.1)
-- Purpose : test every rule in one transaction, then ROLLBACK
-- Author  : UWAMARIYA HENRIETTE | ID: 29585
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- State before the test
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS log_rows_before    FROM registrar_log;
SELECT s.status AS student_1049_status, c.course_code AS course_115_code,
       c.max_students AS course_115_max
FROM   students s, courses c
WHERE  s.student_id = 1049 AND c.course_id = 115;

-- Test conditions (same transaction, nothing committed)
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

-- P1 to P12
DECLARE
  v_msg      VARCHAR2(400);
  v_enr_id   NUMBER;
  v_before   VARCHAR2(20);
  v_after    VARCHAR2(20);
  v_old      NUMBER;
  v_new      NUMBER;
  v_seats_id NUMBER;
  v_seats_cd NUMBER;

  PROCEDURE show(p_test IN VARCHAR2, p_expected IN VARCHAR2, p_actual IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5)
      || CASE WHEN INSTR(p_actual, p_expected) > 0 THEN 'PASS' ELSE 'FAIL' END
      || ' | expected: ' || p_expected || ' | actual: ' || p_actual);
  END show;
BEGIN
  registrar_pkg.reset_session;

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

  v_seats_id := reg_util_pkg.seats_left(103);
  v_seats_cd := reg_util_pkg.seats_left('CS202');
  show('P7', '14 and 14', v_seats_id || ' and ' || v_seats_cd);

  SELECT enrollment_id INTO v_enr_id
    FROM enrollments
   WHERE student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_enr_id, 87.3, v_msg);
  show('P8', 'Score saved: 87.5 (B)', v_msg);

  SELECT NVL(TO_CHAR(score), 'NULL') INTO v_before
    FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT NVL(TO_CHAR(score), 'NULL') INTO v_after
    FROM enrollments WHERE enrollment_id = 5;
  show('P9', 'Rejected', v_msg);
  show('P9', v_before, 'score before ' || v_before || ', after ' || v_after);

  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  show('P10', '2.80 -> 3.05',
       TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  show('P11', 'RWF 2,100,000 and RWF 1,500,000',
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
       || ' and ' ||
       reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  DBMS_OUTPUT.PUT_LINE('P12  expected: Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1');
  registrar_pkg.print_session_summary;
END;
/

-- P14: private routine called from outside. Uncomment, run ONLY this block,
-- screenshot the PLS-00302 error, then comment it out again so the script runs clean.
-- BEGIN
--   DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /

-- Undo everything the test did
ROLLBACK;

-- P15: proof that the data is back
SELECT COUNT(*) AS enrollments_after FROM enrollments;
SELECT COUNT(*) AS log_rows_after    FROM registrar_log;
SELECT s.status AS student_1049_status, c.max_students AS course_115_max
FROM   students s, courses c
WHERE  s.student_id = 1049 AND c.course_id = 115;

-- : summary after ROLLBACK, before reset_session
BEGIN
  registrar_pkg.print_session_summary;
END;
/

-- P13: reset, then summary
BEGIN
  registrar_pkg.reset_session;
  registrar_pkg.print_session_summary;
END;
/
-- ===========================================
-- FILE    : 06_integration_test.sql   (Phase 5.1)
-- Purpose : prove every business rule in ONE transaction, then
--           ROLLBACK and prove nothing from the test was kept
-- Run as  : lecturer, F5 (Run Script), Dbms Output on
-- Author  : Rwigamba Irakoze Corban | ID: 20251SEN254
-- ===========================================
SET SERVEROUTPUT ON
SET AUTOCOMMIT OFF
SET LINESIZE 200

-- remember the last log row BEFORE the test (used in P15)
VARIABLE v_last_log NUMBER
BEGIN
  SELECT NVL(MAX(log_id), 0) INTO :v_last_log FROM registrar_log;
END;
/

-- counts before the test
SELECT (SELECT COUNT(*) FROM enrollments)   AS enrollments_before,
       (SELECT COUNT(*) FROM registrar_log) AS log_rows_before
FROM   dual;

-- ---------- test conditions (same transaction) ----------
UPDATE students SET status       = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3           WHERE course_id  = 115;

-- ---------- P1 - P13 ----------
DECLARE
  v_msg  VARCHAR2(400);
  v_eid  enrollments.enrollment_id%TYPE;
  v_old  NUMBER;
  v_new  NUMBER;

  PROCEDURE show(p_test VARCHAR2, p_result VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5) || p_result);
  END show;
BEGIN
  registrar_pkg.reset_session;            -- start the test from zero

  registrar_pkg.enroll_student(1010, 103, v_msg);        show('P1',  v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);    show('P2',  v_msg);
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);    show('P3',  v_msg);
  registrar_pkg.enroll_student(1049, 104, v_msg);        show('P4',  v_msg);
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);   show('P5',  v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);    show('P6',  v_msg);

  show('P7', 'seats_left(103) = ' || reg_util_pkg.seats_left(103)
             || ', seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

  -- the enrollment created in P1, found with SQL
  SELECT enrollment_id INTO v_eid
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;

  registrar_pkg.record_score(v_eid, 87.3, v_msg);        show('P8',  v_msg);
  registrar_pkg.record_score(5, 105, v_msg);             show('P9',  v_msg);

  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  show('P10', TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  show('P11', reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
              || ' and '
              || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  DBMS_OUTPUT.PUT_LINE('P12');
  registrar_pkg.print_session_summary;

  DBMS_OUTPUT.PUT_LINE('P13');
  registrar_pkg.reset_session;
  registrar_pkg.print_session_summary;
END;
/

-- P9 proof: enrollment 5 still has its old score (no change)
SELECT enrollment_id, score, grade FROM enrollments WHERE enrollment_id = 5;

-- -- ---------- P14: private routine called from outside ----------
-- -- Remove the comment marks, run ONLY this block, take the screenshot of
-- -- PLS-00302: component 'CAN_ENROLL' must be declared, then comment it again.
-- -- BEGIN
-- --   DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- -- END;
-- -- /

-- -- ---------- end of the transaction ----------
-- ROLLBACK;

-- ---------- P15: proof that nothing from the test was kept ----------
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;          -- 75

SELECT COUNT(*) AS test_log_rows_left
FROM   registrar_log
WHERE  log_id > :v_last_log;                                              -- 0

SELECT student_id, status FROM students WHERE student_id = 1049;         -- old status
SELECT course_id, max_students FROM courses WHERE course_id = 115;       -- old max

-- ---------- README question 3 ----------
-- 1) Counters right after the ROLLBACK (they were reset in P13, so 0).
BEGIN
  registrar_pkg.print_session_summary;
END;
/
-- 2) Clearer proof: enroll again, ROLLBACK, then look at the counters
--    BEFORE reset_session. The row is gone but the counter still says 1.
DECLARE
  v_msg VARCHAR2(400);
BEGIN
  registrar_pkg.enroll_student(1010, 103, v_msg);
  DBMS_OUTPUT.PUT_LINE(v_msg);
END;
/
ROLLBACK;
SELECT COUNT(*) AS enrollments_after_second_rollback FROM enrollments;   -- 75
BEGIN
  registrar_pkg.print_session_summary;      -- Enrolled 1 although rolled back
  registrar_pkg.reset_session;
END;
/

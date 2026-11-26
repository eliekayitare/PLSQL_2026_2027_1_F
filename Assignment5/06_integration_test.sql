SET SERVEROUTPUT ON
SET LINESIZE 200
SET AUTOCOMMIT OFF

-- Values captured before the test, used to prove the ROLLBACK
VARIABLE b_enr_before NUMBER
VARIABLE b_log_before NUMBER
VARIABLE b_p1_enr     NUMBER
VARIABLE b_p9_before  NUMBER

-- ---------- baseline (first call also fires the initialization section) ----------
BEGIN
  SELECT COUNT(*) INTO :b_enr_before FROM enrollments;
  SELECT COUNT(*) INTO :b_log_before FROM registrar_log;
  registrar_pkg.reset_session;          -- start the test with all counters at 0
END;
/

-- ---------- test conditions (same transaction, never committed) ----------
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

-- P1: successful enrollment
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1010, 103, v_msg);
  DBMS_OUTPUT.PUT_LINE('P1  | ' || v_msg);
END;
/
-- find the P1 enrollment ID with SQL, not by typing it
BEGIN
  SELECT MAX(enrollment_id) INTO :b_p1_enr
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;
END;
/

-- P2: already enrolled
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  DBMS_OUTPUT.PUT_LINE('P2  | ' || v_msg);
END;
/
-- P3: GPA too low
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  DBMS_OUTPUT.PUT_LINE('P3  | ' || v_msg);
END;
/
-- P4: student not active
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1049, 104, v_msg);
  DBMS_OUTPUT.PUT_LINE('P4  | ' || v_msg);
END;
/
-- P5: course full
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  DBMS_OUTPUT.PUT_LINE('P5  | ' || v_msg);
END;
/
-- P6: course not found
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  DBMS_OUTPUT.PUT_LINE('P6  | ' || v_msg);
END;
/
-- P7: both seats_left versions
BEGIN
  DBMS_OUTPUT.PUT_LINE('P7  | by id: '   || reg_util_pkg.seats_left(103)
                           || ' | by code: ' || reg_util_pkg.seats_left('CS202'));
END;
/
-- P8: score saved (87.3 rounds to 87.5)
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.record_score(:b_p1_enr, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('P8  | ' || v_msg);
END;
/
-- P9: invalid score, stored score must not change
DECLARE v_msg VARCHAR2(200); v_after NUMBER;
BEGIN
  SELECT score INTO :b_p9_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT score INTO v_after FROM enrollments WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('P9  | ' || v_msg || ' | before: ' || :b_p9_before
                       || ' after: ' || v_after);
END;
/
-- P10: GPA recalculation
DECLARE v_old NUMBER; v_new NUMBER;
BEGIN
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('P10 | ' || TO_CHAR(v_old, 'FM0.00') || ' -> '
                                 || TO_CHAR(v_new, 'FM0.00'));
END;
/
-- P11: tuition
BEGIN
  DBMS_OUTPUT.PUT_LINE('P11 | 1001: '
      || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
      || ' | 1010: '
      || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));
END;
/
-- P12: session summary
PROMPT P12 | session summary
EXEC registrar_pkg.print_session_summary

-- P13: reset, then summary
PROMPT P13 | after reset_session
EXEC registrar_pkg.reset_session
EXEC registrar_pkg.print_session_summary

-- P14: private routine called from outside.
-- Run it ONCE un-commented, screenshot the PLS-00302, then comment it out again.
-- BEGIN
--   DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /

-- ---------- P15: ROLLBACK and proof ----------
ROLLBACK;

SELECT COUNT(*) AS enrollments_now, :b_enr_before AS enrollments_before
FROM   enrollments;

SELECT COUNT(*) - :b_log_before AS new_log_rows_after_rollback
FROM   registrar_log;

SELECT status FROM students WHERE student_id = 1049;       -- back to original
SELECT max_students FROM courses WHERE course_id = 115;    -- back to original

-- ---------- README Q3 experiment (separate from the P1-P15 table) ----------
-- Counters are 0 here because of P13. Make them non-zero, roll back,
-- and look at the summary BEFORE calling reset_session.
DECLARE v_msg VARCHAR2(200);
BEGIN
  registrar_pkg.enroll_student(1010, 103, v_msg);
END;
/
ROLLBACK;
PROMPT Q3 | summary after ROLLBACK, before reset_session
EXEC registrar_pkg.print_session_summary
EXEC registrar_pkg.reset_session
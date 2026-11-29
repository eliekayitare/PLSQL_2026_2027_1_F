-- ===========================================
-- SCRIPT  : 06_integration_test.sql (Phase 5.1)
-- Purpose : test all rules in ONE transaction, then ROLLBACK
-- Author  :Uwera Justine  | ID: 28866
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- Before state
SELECT COUNT(*) AS enrollments_before FROM enrollments;
SELECT COUNT(*) AS log_rows_before    FROM registrar_log;

-- Test conditions (same transaction, no commit)
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

DECLARE
  v_msg  VARCHAR2(200);
  v_enr  NUMBER;
  v_old  NUMBER;
  v_new  NUMBER;
  PROCEDURE show(p_id VARCHAR2, p_text VARCHAR2) IS
  BEGIN DBMS_OUTPUT.PUT_LINE(RPAD(p_id, 5) || p_text); END;
BEGIN
  registrar_pkg.enroll_student(1010, 103, v_msg);          show('P1',  v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);      show('P2',  v_msg);
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);      show('P3',  v_msg);
  registrar_pkg.enroll_student(1049, 104, v_msg);          show('P4',  v_msg);
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);     show('P5',  v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);      show('P6',  v_msg);
  show('P7', 'seats_left(103)=' || reg_util_pkg.seats_left(103) ||
             ', seats_left(''CS202'')=' || reg_util_pkg.seats_left('CS202'));

  SELECT enrollment_id INTO v_enr FROM enrollments
   WHERE student_id = 1010 AND course_id = 103;            -- found by SQL, not typed
  registrar_pkg.record_score(v_enr, 87.3, v_msg);          show('P8',  v_msg);
  registrar_pkg.record_score(5, 105, v_msg);               show('P9',  v_msg);
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  show('P10', TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));
  show('P11', report_pkg.tuition_for_student(1001) || ' -> ' ||
              reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) || ' and ' ||
              reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));
  DBMS_OUTPUT.PUT_LINE('P12:'); registrar_pkg.print_session_summary;
  registrar_pkg.reset_session;
  DBMS_OUTPUT.PUT_LINE('P13:'); registrar_pkg.print_session_summary;
END;
/

-- P14: private routine is not visible. Run it once, screenshot PLS-00302, then comment out.
-- DECLARE v VARCHAR2(40); BEGIN v := registrar_pkg.can_enroll(1010, 103); END;
-- /

-- P15: ROLLBACK and prove the data is back
ROLLBACK;
SELECT COUNT(*) AS enrollments_after FROM enrollments;   -- expect 75
SELECT COUNT(*) AS log_rows_after    FROM registrar_log; -- must equal log_rows_before
SELECT COUNT(*) AS test_rows_left
  FROM registrar_log
 WHERE details LIKE 'Enrolled: %' OR details LIKE 'Rejected: %' OR details LIKE 'Score saved: %';

-- README question 3: package variables live in session memory, not in the database,
-- so ROLLBACK does not undo them. To observe it, re-run P1 and P2, then ROLLBACK,
-- then call print_session_summary BEFORE reset_session: the counters keep their values.
EXEC registrar_pkg.print_session_summary

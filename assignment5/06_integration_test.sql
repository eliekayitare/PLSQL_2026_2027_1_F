-- ===========================================
-- Phase 5.1 : Integration test (single transaction, rolled back at end)
-- Author    : Kamikazi Carmen Mignonne | ID: 28848
-- NOTE: run with auto-commit OFF (SQL Developer: run as script, F5).
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200

-- Warm-up: absorb ORA-04068 if registrar_pkg was recompiled in this session
BEGIN
  registrar_pkg.reset_session;
EXCEPTION
  WHEN OTHERS THEN NULL;
END;
/
SET SERVEROUTPUT ON SIZE UNLIMITED

-- Before-state evidence
COLUMN n NEW_VALUE v_enr_before
SELECT COUNT(*) AS n FROM enrollments;
COLUMN n NEW_VALUE v_log_before
SELECT COUNT(*) AS n FROM registrar_log;
COLUMN t NEW_VALUE v_start
SELECT TO_CHAR(SYSDATE, 'YYYY-MM-DD HH24:MI:SS') AS t FROM dual;

-- Test conditions
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

-- P1 to P6: enrollment tests
DECLARE v_msg VARCHAR2(400);
BEGIN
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
END;
/

-- P7: seats left
BEGIN
  DBMS_OUTPUT.PUT_LINE('P7 : seats_left(103) = ' || reg_util_pkg.seats_left(103)
                       || ' | seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));
END;
/

-- P8: score for the P1 enrollment (id found by SQL)
DECLARE
  v_msg VARCHAR2(400);
  v_eid enrollments.enrollment_id%TYPE;
BEGIN
  SELECT enrollment_id INTO v_eid
  FROM   enrollments WHERE student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_eid, 87.3, v_msg);
  DBMS_OUTPUT.PUT_LINE('P8 : (enrollment ' || v_eid || ') ' || v_msg);
END;
/

-- P9: invalid score, stored score must stay unchanged
DECLARE
  v_msg    VARCHAR2(400);
  v_before enrollments.score%TYPE;
  v_after  enrollments.score%TYPE;
BEGIN
  SELECT score INTO v_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT score INTO v_after FROM enrollments WHERE enrollment_id = 5;
  DBMS_OUTPUT.PUT_LINE('P9 : ' || v_msg || ' | score before=' || NVL(TO_CHAR(v_before),'NULL')
                       || ' after=' || NVL(TO_CHAR(v_after),'NULL'));
END;
/

-- P10: GPA
DECLARE v_old NUMBER; v_new NUMBER;
BEGIN
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));
END;
/

-- P11: tuition
BEGIN
  DBMS_OUTPUT.PUT_LINE('P11: 1001 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
                       || ' | 1010 = ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));
END;
/

-- P12: session summary
PROMPT P12: session summary
EXEC registrar_pkg.print_session_summary;

-- P13: reset, then summary
PROMPT P13: after reset_session
EXEC registrar_pkg.reset_session;
EXEC registrar_pkg.print_session_summary;

-- P14: private routine called from outside (run alone, expect PLS-00302)
/*
BEGIN
  DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
END;
/
*/

-- P15: ROLLBACK and proof
ROLLBACK;

PROMPT P15: proof after ROLLBACK
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_now, &v_log_before AS log_rows_before
FROM   registrar_log;
SELECT COUNT(*) AS test_log_rows
FROM   registrar_log
WHERE  logged_at >= TO_DATE('&v_start', 'YYYY-MM-DD HH24:MI:SS');
SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;

-- README question 3 experiment: counters before and after a ROLLBACK
DECLARE v_msg VARCHAR2(400);
BEGIN
  registrar_pkg.enroll_student(1010, 103, v_msg);
  DBMS_OUTPUT.PUT_LINE('Q3 : ' || v_msg);
END;
/
PROMPT Q3: counters BEFORE rollback
EXEC registrar_pkg.print_session_summary;
ROLLBACK;
PROMPT Q3: counters AFTER rollback
EXEC registrar_pkg.print_session_summary;
EXEC registrar_pkg.reset_session;
ROLLBACK;

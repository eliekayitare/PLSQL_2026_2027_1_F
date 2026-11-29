-- ===========================================
-- SCRIPT  : 06_integration_test.sql
-- Phase   : 5 - Integration test (Registration Day)
-- Purpose : proves R1-R10 through the package interface, the two
--           enroll versions, the session summary and privacy
-- Rules   : R1-R10
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- The test runs in one transaction and ends with ROLLBACK, so it can
-- be run again and again with the same results. The DELETE of the log
-- at the start is also undone by that ROLLBACK; it only makes the
-- per-action counts deterministic.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET LINESIZE 200
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF

COLUMN action        FORMAT A18  HEADING 'ACTION'
COLUMN rows_for_run  FORMAT 9999 HEADING 'ROWS_THIS_RUN'
COLUMN object_name   FORMAT A26  HEADING 'OBJECT'
COLUMN object_type   FORMAT A14  HEADING 'TYPE'
COLUMN status        FORMAT A10  HEADING 'STATUS'
COLUMN enrollments   FORMAT 9999 HEADING 'ENROLLMENTS'
COLUMN log_rows      FORMAT 9999 HEADING 'LOG_ROWS'
COLUMN active_credits FORMAT 9999 HEADING 'CREDITS'
COLUMN tuition       FORMAT 9999999999 HEADING 'TUITION_RWF'


-- ---------------------------------------------------------------
-- Steps 1-5: one anonymous block, one transaction
-- ---------------------------------------------------------------
DECLARE
    v_msg        VARCHAR2(200);
    v_new_enr    enrollments.enrollment_id%TYPE;
    v_old_gpa    students.gpa%TYPE;
    v_new_gpa    students.gpa%TYPE;
    v_log_before NUMBER;
    v_log_after  NUMBER;
    v_log_total  NUMBER;
    v_base_enr   NUMBER;
BEGIN
    registrar_pkg.reset_session;

    -- A clean audit table inside this transaction (undone by Step 7)
    DELETE FROM registrar_log;
    SELECT COUNT(*) INTO v_base_enr FROM enrollments;
    DBMS_OUTPUT.PUT_LINE('Baseline inside transaction: enrollments = ' ||
                         v_base_enr || ', log rows = 0');

    -- ---------------- Step 1: test conditions ----------------
    DBMS_OUTPUT.PUT_LINE('--- Step 1: test conditions ---');
    UPDATE students
    SET    status = reg_constants_pkg.c_status_suspended
    WHERE  student_id = 1049;
    DBMS_OUTPUT.PUT_LINE('Student 1049 suspended (rows updated: ' ||
                         SQL%ROWCOUNT || ')');

    UPDATE courses
    SET    max_students = 3
    WHERE  course_id = 115;
    DBMS_OUTPUT.PUT_LINE('Course 115 capped at 3 (rows updated: ' ||
                         SQL%ROWCOUNT || ')');

    -- ---------------- Step 2: seven requests ----------------
    DBMS_OUTPUT.PUT_LINE('--- Step 2: seven enrollment requests ---');
    FOR r IN (SELECT 1 AS seq, 'T1' AS test_id,
                     1010 AS student_id, 103 AS course_id FROM dual
              UNION ALL
              SELECT 2, 'T2', 1001, 101 FROM dual
              UNION ALL
              SELECT 3, 'T3', 1016, 110 FROM dual
              UNION ALL
              SELECT 4, 'T4', 1049, 104 FROM dual
              UNION ALL
              SELECT 5, 'T5', 1020, 115 FROM dual
              UNION ALL
              SELECT 6, 'T6', 9999, 101 FROM dual
              UNION ALL
              SELECT 7, 'T7', 1030, 999 FROM dual
              ORDER BY seq)
    LOOP
        registrar_pkg.enroll_student(r.student_id, r.course_id, v_msg);
        DBMS_OUTPUT.PUT_LINE(r.test_id || ' enroll ' || r.student_id ||
                             ' in ' || r.course_id || ' -> ' || v_msg);
    END LOOP;

    -- ---------------- Step 3: four scores ----------------
    DBMS_OUTPUT.PUT_LINE('--- Step 3: scores ---');

    -- The new T1 enrollment is found with SQL, never typed in
    SELECT MAX(enrollment_id)
    INTO   v_new_enr
    FROM   enrollments
    WHERE  student_id = 1010
    AND    course_id  = 103;
    DBMS_OUTPUT.PUT_LINE('T8 new enrollment for 1010 in 103 = ' ||
                         v_new_enr);

    registrar_pkg.record_score(v_new_enr, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('T8 score 87.3 -> ' || v_msg);

    registrar_pkg.record_score(3, 91.2, v_msg);
    DBMS_OUTPUT.PUT_LINE('T9 score 91.2 -> ' || v_msg);

    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('T10 score 105 -> ' || v_msg);

    registrar_pkg.record_score(9999, 80, v_msg);
    DBMS_OUTPUT.PUT_LINE('T11 score 80 for 9999 -> ' || v_msg);

    -- ---------------- Step 4: GPA ----------------
    DBMS_OUTPUT.PUT_LINE('--- Step 4: GPA recalculation ---');
    registrar_pkg.recalculate_gpa(1001, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T12 GPA 1001: ' ||
                         NVL(TO_CHAR(v_old_gpa, 'FM0.00'), '(null)') ||
                         ' -> ' ||
                         NVL(TO_CHAR(v_new_gpa, 'FM0.00'), '(null)'));

    registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
    DBMS_OUTPUT.PUT_LINE('T13 GPA 1010: ' ||
                         NVL(TO_CHAR(v_old_gpa, 'FM0.00'), '(null)') ||
                         ' -> ' ||
                         NVL(TO_CHAR(v_new_gpa, 'FM0.00'), '(null)'));

    -- ---------------- Step 5: report ----------------
    DBMS_OUTPUT.PUT_LINE('--- Step 5: course report (Computer Science) ---');
    report_pkg.course_report('Computer Science');

    -- ---------------- Session summary, no extra rows ----------------
    DBMS_OUTPUT.PUT_LINE('--- Session summary ---');
    SELECT COUNT(*) INTO v_log_before FROM registrar_log;
    registrar_pkg.print_session_summary;
    SELECT COUNT(*) INTO v_log_after FROM registrar_log;
    SELECT COUNT(*) INTO v_log_total FROM registrar_log;

    DBMS_OUTPUT.PUT_LINE('Log rows before summary: ' || v_log_before);
    DBMS_OUTPUT.PUT_LINE('Log rows after summary : ' || v_log_after);
    DBMS_OUTPUT.PUT_LINE('T14 log rows for this run: ' || v_log_total);

    IF v_log_before = v_log_after THEN
        DBMS_OUTPUT.PUT_LINE('PASS: the summary wrote nothing.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL: the summary changed the log.');
    END IF;
END;
/


-- ---------------------------------------------------------------
-- Step 6: verification (plain SQL)
-- ---------------------------------------------------------------

-- T14: rows per action for this run.
SELECT action, COUNT(*) AS rows_for_run
FROM   registrar_log
GROUP  BY action
ORDER  BY action;

-- R10: tuition = Active credits x 150000. The rate itself is printed
-- by report_pkg.tuition_report; here the numbers cross-check it.
SELECT s.student_id,
       reg_util_pkg.fn_active_credits(s.student_id)     AS active_credits,
       reg_util_pkg.fn_tuition(s.student_id)            AS tuition
FROM   students s
WHERE  s.student_id IN (1001, 1010, 1016, 1020, 1030, 1049)
ORDER  BY s.student_id;

-- All package elements and the retired-so-far standalone objects.
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN (
           'REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
           'REGISTRAR_PKG', 'REPORT_PKG',
           'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
           'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
           'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
           'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
           'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT')
ORDER  BY object_type, object_name;

SELECT COUNT(*) AS invalid_objects
FROM   user_objects
WHERE  status <> 'VALID'
AND    object_name IN (
           'REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
           'REGISTRAR_PKG', 'REPORT_PKG',
           'FN_LETTER_GRADE', 'FN_STUDENT_NAME', 'FN_SEATS_LEFT',
           'FN_STUDENT_AVERAGE', 'FN_CAN_ENROLL',
           'PR_LOG_ACTION', 'PR_ROUND_SCORE', 'PR_ENROLL_STUDENT',
           'PR_RECORD_SCORE', 'PR_RECALCULATE_GPA',
           'PR_RECALCULATE_ALL_GPAS', 'PR_COURSE_REPORT');


-- ---------------------------------------------------------------
-- Step 7: clean up
-- ---------------------------------------------------------------
ROLLBACK;

-- T15: the baseline is back and the test left no log rows.
SELECT COUNT(*) AS enrollments FROM enrollments;
SELECT COUNT(*) AS log_rows    FROM registrar_log;


-- ---------------------------------------------------------------
-- Appendix A: both enroll versions and session state
-- ---------------------------------------------------------------
-- A1: the numeric version.
DECLARE
    v_msg VARCHAR2(200);
BEGIN
    registrar_pkg.reset_session;
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('ID version   enroll_student(1010, 103) -> ' ||
                         v_msg);
    registrar_pkg.print_session_summary;
END;
/

ROLLBACK;

-- A2: after the rollback the counters still hold A1's value, because
-- package variables live in memory and are not transactional.
DECLARE
    v_msg VARCHAR2(200);
BEGIN
    DBMS_OUTPUT.PUT_LINE('Counters after ROLLBACK (A1 value survives):');
    registrar_pkg.print_session_summary;

    registrar_pkg.reset_session;

    -- The code version: a quoted value is a VARCHAR2, so this reaches
    -- the overload that expects p_course_code. CS202 is course 103,
    -- the same course A1 enrolled in by id.
    registrar_pkg.enroll_student(1010, 'CS202', v_msg);
    DBMS_OUTPUT.PUT_LINE('Code version enroll_student(1010, ''CS202'') -> ' ||
                         v_msg);

    -- The overload trap: '103' is a string, and there is no course
    -- CODE '103', so the code version rejects it.
    registrar_pkg.enroll_student(1010, '103', v_msg);
    DBMS_OUTPUT.PUT_LINE('Code version enroll_student(1010, ''103'')   -> ' ||
                         v_msg);
END;
/

-- Both versions must resolve to the same courses: show the row the
-- code version inserted.
SELECT e.enrollment_id, e.student_id, e.course_id, c.course_code
FROM   enrollments e
       JOIN courses c ON c.course_id = e.course_id
WHERE  e.student_id = 1010
ORDER  BY e.enrollment_id;

ROLLBACK;

-- Session state after the second rollback, then a clean reset.
BEGIN
    DBMS_OUTPUT.PUT_LINE('Counters after the second ROLLBACK:');
    registrar_pkg.print_session_summary;
    registrar_pkg.reset_session;
    DBMS_OUTPUT.PUT_LINE('Counters after reset_session:');
    registrar_pkg.print_session_summary;
END;
/

SELECT COUNT(*) AS log_rows_after_appendix FROM registrar_log;


-- ---------------------------------------------------------------
-- Appendix B: privacy and R9 evidence
-- ---------------------------------------------------------------

-- The private names appear zero times in the specification...
SELECT COUNT(*) AS private_names_in_spec
FROM   user_source
WHERE  name = 'REGISTRAR_PKG'
AND    type = 'PACKAGE'
AND    (UPPER(text) LIKE '%FN_CAN_ENROLL%'
        OR UPPER(text) LIKE '%PR_LOG_ACTION%');

-- ...and several times in the body, where their callers are.
SELECT COUNT(*) AS private_lines_in_body
FROM   user_source
WHERE  name = 'REGISTRAR_PKG'
AND    type = 'PACKAGE BODY'
AND    (UPPER(text) LIKE '%FN_CAN_ENROLL%'
        OR UPPER(text) LIKE '%PR_LOG_ACTION%');

-- Privacy proof: run this line manually to capture the screenshot.
-- It is commented out so that this script itself completes cleanly.
--   EXEC registrar_pkg.fn_can_enroll(1001, 101)
-- Expected: ORA-06550 ... PLS-00302: component 'FN_CAN_ENROLL'
--           must be declared
-- The same error is returned for registrar_pkg.pr_log_action.

-- R9: no transaction control in any package source (must be 0).
SELECT COUNT(*) AS tcl_hits_in_packages
FROM   user_source
WHERE  name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG',
                'REGISTRAR_PKG', 'REPORT_PKG')
AND    (UPPER(text) LIKE '%COMMIT%'
        OR UPPER(text) LIKE '%ROLLBACK%');

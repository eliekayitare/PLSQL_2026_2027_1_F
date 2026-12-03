-- =====================================================================
-- FILE   : 06_integration_test.sql
-- PHASE  : 5.1 - Integration test (single transaction, ends in ROLLBACK)
-- Author : isingizwe hugue christopher ID: 28541
-- IMPORTANT: run the WHOLE file in ONE session (F5 / Run Script) and
--            make sure AUTOCOMMIT is OFF.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET FEEDBACK ON

-- ---------------------------------------------------------------------
-- Step 0: remember the starting point (read-only, no data change)
-- ---------------------------------------------------------------------
VARIABLE v_enr_before NUMBER
VARIABLE v_log_before NUMBER
VARIABLE v_log_maxid  NUMBER

BEGIN
  SELECT COUNT(*)              INTO :v_enr_before FROM enrollments;
  SELECT COUNT(*), NVL(MAX(log_id), 0)
  INTO   :v_log_before, :v_log_maxid
  FROM   registrar_log;
END;
/
PRINT v_enr_before
PRINT v_log_before

-- ---------------------------------------------------------------------
-- Step 1: prepare the test conditions (inside the transaction)
-- ---------------------------------------------------------------------
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

-- ---------------------------------------------------------------------
-- Step 2: tests P1 - P12
-- ---------------------------------------------------------------------
DECLARE
  v_msg          VARCHAR2(200);
  v_enr_p1       NUMBER;
  v_score_before NUMBER;
  v_score_after  NUMBER;
  v_old          NUMBER;
  v_new          NUMBER;
  v_s1           NUMBER;
  v_s2           NUMBER;
  v_actual       VARCHAR2(300);

  PROCEDURE show (p_test     IN VARCHAR2,
                  p_expected IN VARCHAR2,
                  p_actual   IN VARCHAR2,
                  p_pass     IN BOOLEAN) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5)
      || CASE WHEN p_pass THEN 'PASS' ELSE 'FAIL' END
      || ' | expected: ' || p_expected
      || ' | actual: '   || p_actual);
  END show;
BEGIN
  registrar_pkg.reset_session;   -- start the counters from zero

  -- P1: normal enrollment
  registrar_pkg.enroll_student(1010, 103, v_msg);
  show('P1', 'Enrolled', v_msg, INSTR(v_msg, 'Enrolled') = 1);

  -- P2: duplicate
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  show('P2', 'Rejected: ALREADY ENROLLED', v_msg,
       v_msg = 'Rejected: ALREADY ENROLLED');

  -- P3: 500-level course, GPA too low
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  show('P3', 'Rejected: GPA TOO LOW', v_msg, v_msg = 'Rejected: GPA TOO LOW');

  -- P4: suspended student
  registrar_pkg.enroll_student(1049, 104, v_msg);
  show('P4', 'Rejected: STUDENT NOT ACTIVE', v_msg,
       v_msg = 'Rejected: STUDENT NOT ACTIVE');

  -- P5: full course (max_students set to 3 above)
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  show('P5', 'Rejected: COURSE FULL', v_msg, v_msg = 'Rejected: COURSE FULL');

  -- P6: unknown course code
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  show('P6', 'Rejected: COURSE NOT FOUND', v_msg,
       v_msg = 'Rejected: COURSE NOT FOUND');

  -- P7: seats_left by id and by code
  v_s1 := reg_util_pkg.seats_left(103);
  v_s2 := reg_util_pkg.seats_left('CS202');
  show('P7', '14 and 14', v_s1 || ' and ' || v_s2,
       v_s1 = 14 AND v_s2 = 14);

  -- P8: record a score on the enrollment created in P1 (found with SQL)
  SELECT enrollment_id
  INTO   v_enr_p1
  FROM   enrollments
  WHERE  student_id = 1010
  AND    course_id  = 103;

  registrar_pkg.record_score(v_enr_p1, 87.3, v_msg);
  show('P8', 'Score saved: 87.5 (B)', v_msg,
       v_msg = 'Score saved: 87.5 (B)');

  -- P9: invalid score, stored score must not change
  SELECT MAX(score) INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT MAX(score) INTO v_score_after  FROM enrollments WHERE enrollment_id = 5;
  show('P9', 'Rejected, score unchanged',
       v_msg || ' (score before=' || NVL(TO_CHAR(v_score_before), 'NULL')
             || ', after=' || NVL(TO_CHAR(v_score_after), 'NULL') || ')',
       INSTR(v_msg, 'Rejected') = 1
       AND NVL(v_score_before, -1) = NVL(v_score_after, -1));

  -- P10: GPA recalculation for student 1010
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  v_actual := TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00');
  show('P10', '2.80 -> 3.05', v_actual, v_actual = '2.80 -> 3.05');

  -- P11: tuition
  v_actual := reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
              || ' and '
              || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010));
  show('P11', 'RWF 2,100,000 and RWF 1,500,000', v_actual,
       v_actual = 'RWF 2,100,000 and RWF 1,500,000');

  -- P12: session summary
  DBMS_OUTPUT.PUT_LINE('P12  expected: Enrolled 1, Rejected 5, Scores saved 1,'
                       || ' Scores rejected 1, GPA updates 1');
  registrar_pkg.print_session_summary;
END;
/

-- ---------------------------------------------------------------------
-- P14: private routine called from outside the package.
-- TO CAPTURE THE SCREENSHOT: remove the leading "-- " from the 4 lines
-- below, run only that block (expect PLS-00302), take the screenshot,
-- then comment the lines out again so the script runs without errors.
-- ---------------------------------------------------------------------
-- BEGIN
--   DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /

-- ---------------------------------------------------------------------
-- Step 3: ROLLBACK - undo every change of the test
-- ---------------------------------------------------------------------
ROLLBACK;

-- README question 3: summary AFTER the rollback, BEFORE reset_session
PROMPT === Summary after ROLLBACK (before reset_session) ===
BEGIN
  registrar_pkg.print_session_summary;
END;
/

-- P13: reset the session, then print again (all counters must be 0)
PROMPT === P13: reset_session, then summary ===
BEGIN
  registrar_pkg.reset_session;
  registrar_pkg.print_session_summary;
END;
/

-- ---------------------------------------------------------------------
-- P15: prove the rollback with SQL
-- ---------------------------------------------------------------------
PROMPT === P15: proof after ROLLBACK ===
SELECT COUNT(*)           AS enrollments_now,
       :v_enr_before      AS enrollments_before
FROM   enrollments;

SELECT COUNT(*)           AS test_rows_in_log
FROM   registrar_log
WHERE  log_id > :v_log_maxid;

SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;

SELECT COUNT(*)           AS p1_enrollment_still_exists
FROM   enrollments
WHERE  student_id = 1010 AND course_id = 103 AND enrollment_date >= TRUNC(SYSDATE)
AND    score = 87.5;
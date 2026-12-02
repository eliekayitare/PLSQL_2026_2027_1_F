-- =====================================================
-- Assignment 5 - Phase 5.1 : Integration test (single transaction)
-- Author : Isaro Kelly | ID: 20251SEN153
-- IMPORTANT: make sure auto-commit is OFF in VS Code and run the whole
-- script in ONE session. Nothing here may COMMIT; the block ends with ROLLBACK.
-- =====================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

DECLARE
  v_msg           VARCHAR2(400);
  v_enr_id        NUMBER;
  v_old           NUMBER;
  v_new           NUMBER;
  v_enr_before    NUMBER;
  v_log_before    NUMBER;
  v_enr_after     NUMBER;
  v_log_after     NUMBER;
  v_score_before  NUMBER;
  v_score_after   NUMBER;

  PROCEDURE show(p_test VARCHAR2, p_text VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5) || p_text);
  END show;
BEGIN
  -- Baseline counts (used again after the ROLLBACK)
  SELECT COUNT(*) INTO v_enr_before FROM enrollments;
  SELECT COUNT(*) INTO v_log_before FROM registrar_log;
  show('PRE', 'Enrollments before: ' || v_enr_before || ' | log rows before: ' || v_log_before);

  -- Test conditions
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3     WHERE course_id  = 115;
  registrar_pkg.reset_session;               -- first call also fires the initialization section

  -- P1 - P6 : enrollments
  registrar_pkg.enroll_student(1010, 103, v_msg);        show('P1',  v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);    show('P2',  v_msg);
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);    show('P3',  v_msg);
  registrar_pkg.enroll_student(1049, 104, v_msg);        show('P4',  v_msg);
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);   show('P5',  v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);    show('P6',  v_msg);

  -- P7 : seats left, both versions
  show('P7', 'seats_left(103) = ' || reg_util_pkg.seats_left(103)
             || ' | seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

  -- P8 : find the enrollment created in P1 with SQL (no typed ID)
  SELECT enrollment_id INTO v_enr_id
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_enr_id, 87.3, v_msg);     show('P8',  v_msg);

  -- P9 : invalid score, check the stored score did not change
  SELECT score INTO v_score_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT score INTO v_score_after  FROM enrollments WHERE enrollment_id = 5;
  show('P9', v_msg || ' | score before=' || NVL(TO_CHAR(v_score_before), 'NULL')
                   || ', after=' || NVL(TO_CHAR(v_score_after), 'NULL'));

  -- P10 : GPA recalculation
  registrar_pkg.recalculate_gpa(1010, v_old, v_new);
  show('P10', TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

  -- P11 : tuition
  show('P11', '1001: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001))
              || ' | 1010: ' || reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  -- P12 : session summary
  show('P12', '--- summary ---');
  registrar_pkg.print_session_summary;

  -- P13 : reset, then summary
  registrar_pkg.reset_session;
  show('P13', '--- after reset ---');
  registrar_pkg.print_session_summary;

  -- P15 : ROLLBACK and prove it
  ROLLBACK;
  SELECT COUNT(*) INTO v_enr_after FROM enrollments;
  SELECT COUNT(*) INTO v_log_after FROM registrar_log;
  show('P15', 'Enrollments after: ' || v_enr_after || ' (expected ' || v_enr_before || ') | log rows after: '
              || v_log_after || ' (expected ' || v_log_before || ')');
  show('P15', CASE WHEN v_enr_after = v_enr_before AND v_log_after = v_log_before
                   THEN 'PASS' ELSE 'FAIL' END);
EXCEPTION
  WHEN OTHERS THEN
    ROLLBACK;
    DBMS_OUTPUT.PUT_LINE('TEST ABORTED, rolled back: ' || SQLERRM);
    RAISE;
END;
/

-- P15 proof with plain SQL (take a screenshot of these)
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;           -- expect 75
SELECT status        FROM students WHERE student_id = 1049;               -- back to original
SELECT max_students  FROM courses  WHERE course_id  = 115;                -- back to original
SELECT COUNT(*) AS test_rows_in_log
FROM   registrar_log
WHERE  logged_at >= SYSDATE - 1/24
AND    (student_id IN (1010, 1016, 1020, 1030, 1049) OR details LIKE 'Enrollment 5:%');

-- P14 : private routine called from outside -> PLS-00302.
-- Run this block ALONE, take the screenshot, then comment it out again,
-- otherwise the compile error would stop a full-script run.
BEGIN
DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
END;
/

-- README question 3 experiment (counters vs ROLLBACK): the counters are package
-- variables, not table data. Run this block after the main test and read the output.
DECLARE
v_msg VARCHAR2(400);
BEGIN
registrar_pkg.enroll_student(1010, 103, v_msg);
DBMS_OUTPUT.PUT_LINE(v_msg);
ROLLBACK;
registrar_pkg.print_session_summary;   -- before reset_session
END;
/
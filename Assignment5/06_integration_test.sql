-- ===========================================
-- SCRIPT  : 06_integration_test.sql   (Phase 5.1)
-- Purpose : proves that Registrar Module 2.0 still follows R1-R10.
--           Everything runs in ONE transaction that ends with ROLLBACK.
-- Author  : Munezero Sandra | ID: 28759
-- NOTE    : do not run any DDL (CREATE/DROP/ALTER) between the setup and the
--           ROLLBACK because DDL commits the transaction
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 220
SET AUTOCOMMIT OFF

PROMPT ===== Step 0: remember the state BEFORE the test =====
VARIABLE b_enr_before NUMBER
VARIABLE b_log_before NUMBER
VARIABLE b_max_log    NUMBER
BEGIN
  SELECT COUNT(*)                   INTO :b_enr_before FROM enrollments;
  SELECT COUNT(*), NVL(MAX(log_id), 0)
  INTO   :b_log_before, :b_max_log  FROM registrar_log;
END;
/
SELECT :b_enr_before AS enrollments_before,
       :b_log_before AS log_rows_before,
       :b_max_log    AS highest_log_id_before
FROM   dual;

PROMPT ===== Step 1: prepare the test conditions (inside the transaction) =====
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

BEGIN
  registrar_pkg.reset_session;
END;
/

PROMPT ===== Step 2: tests P1 - P12 =====
DECLARE
  v_msg        VARCHAR2(400);
  v_a          NUMBER;
  v_b          NUMBER;
  v_old_gpa    NUMBER;
  v_new_gpa    NUMBER;
  v_p1_enr_id  NUMBER;
  v_before     enrollments.score%TYPE;
  v_after      enrollments.score%TYPE;

  PROCEDURE show_result(p_id IN VARCHAR2, p_expected IN VARCHAR2, p_actual IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_id, 4) || '| expected: ' || p_expected ||
                         ' | actual: ' || p_actual || ' | ' ||
                         CASE WHEN INSTR(p_actual, p_expected) > 0
                              THEN 'PASS' ELSE 'FAIL' END);
  END show_result;
BEGIN
  -- P1: valid enrollment
  registrar_pkg.enroll_student(1010, 103, v_msg);
  show_result('P1', 'Enrolled', v_msg);

  -- P2: already enrolled
  registrar_pkg.enroll_student(1001, 'CS101', v_msg);
  show_result('P2', 'Rejected: ALREADY ENROLLED', v_msg);

  -- P3: GPA too low for a 500-level course
  registrar_pkg.enroll_student(1016, 'CS501', v_msg);
  show_result('P3', 'Rejected: GPA TOO LOW', v_msg);

  -- P4: suspended student
  registrar_pkg.enroll_student(1049, 104, v_msg);
  show_result('P4', 'Rejected: STUDENT NOT ACTIVE', v_msg);

  -- P5: full course (course 115 now has max_students = 3)
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
  show_result('P5', 'Rejected: COURSE FULL', v_msg);

  -- P6: unknown course code
  registrar_pkg.enroll_student(1030, 'XX999', v_msg);
  show_result('P6', 'Rejected: COURSE NOT FOUND', v_msg);

  -- P7: both versions of seats_left give the same answer
  v_a := reg_util_pkg.seats_left(103);
  v_b := reg_util_pkg.seats_left('CS202');
  show_result('P7', '14 and 14',
              NVL(TO_CHAR(v_a), 'NULL') || ' and ' || NVL(TO_CHAR(v_b), 'NULL'));

  -- P8: record a score for the enrollment created in P1 (found with SQL)
  SELECT enrollment_id INTO v_p1_enr_id
  FROM   enrollments
  WHERE  student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_p1_enr_id, 87.3, v_msg);
  show_result('P8', 'Score saved: 87.5 (B)', v_msg);

  -- P9: invalid score, the stored score must not change
  SELECT score INTO v_before FROM enrollments WHERE enrollment_id = 5;
  registrar_pkg.record_score(5, 105, v_msg);
  SELECT score INTO v_after  FROM enrollments WHERE enrollment_id = 5;
  show_result('P9', 'Rejected',
              v_msg || CASE WHEN (v_before = v_after) OR (v_before IS NULL AND v_after IS NULL)
                            THEN ' (score unchanged)' ELSE ' (SCORE CHANGED!)' END);

  -- P10: GPA recalculation for student 1010
  registrar_pkg.recalculate_gpa(1010, v_old_gpa, v_new_gpa);
  show_result('P10', '2.80 -> 3.05',
              TO_CHAR(v_old_gpa, 'FM0.00') || ' -> ' || TO_CHAR(v_new_gpa, 'FM0.00'));

  -- P11: tuition
  show_result('P11', 'RWF 2,100,000 and RWF 1,500,000',
              reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) || ' and ' ||
              reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

  -- P12: session summary
  DBMS_OUTPUT.PUT_LINE('P12 | expected: Enrolled 1, Rejected 5, Scores saved 1, Scores rejected 1, GPA updates 1');
  registrar_pkg.print_session_summary;
END;
/

PROMPT ===== Step 3: end the transaction =====
ROLLBACK;

PROMPT ===== README question 3: summary AFTER the ROLLBACK, BEFORE reset_session =====
BEGIN
  registrar_pkg.print_session_summary;
END;
/

PROMPT ===== P13: reset_session, then print_session_summary =====
BEGIN
  registrar_pkg.reset_session;
  DBMS_OUTPUT.PUT_LINE('P13 | expected: all counters 0');
  registrar_pkg.print_session_summary;
END;
/

PROMPT ===== P14: calling the PRIVATE function from outside the package =====

DECLARE
  v_dummy VARCHAR2(100);
BEGIN
  EXECUTE IMMEDIATE
    'DECLARE v VARCHAR2(50); BEGIN v := registrar_pkg.can_enroll(1010, 103); END;';
  DBMS_OUTPUT.PUT_LINE('P14 | FAIL: the private function could be called');
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('P14 | expected: PLS-00302 | actual: ' ||
                         REPLACE(SQLERRM, CHR(10), ' ') || ' | ' ||
                         CASE WHEN INSTR(SQLERRM, 'PLS-00302') > 0
                              THEN 'PASS' ELSE 'FAIL' END);
END;
/


-- BEGIN
--   DBMS_OUTPUT.PUT_LINE(registrar_pkg.can_enroll(1010, 103));
-- END;
-- /

PROMPT ===== P15: proof that the ROLLBACK undid everything =====
SELECT :b_enr_before                            AS enrollments_before,
       COUNT(*)                                 AS enrollments_now,
       CASE WHEN COUNT(*) = :b_enr_before AND COUNT(*) = 75
            THEN 'OK: back to 75' ELSE 'CHECK' END AS result
FROM   enrollments;

SELECT :b_log_before                            AS log_rows_before,
       COUNT(*)                                 AS log_rows_now,
       SUM(CASE WHEN log_id > :b_max_log THEN 1 ELSE 0 END) AS rows_from_the_test,
       CASE WHEN COUNT(*) = :b_log_before
            THEN 'OK: no test rows' ELSE 'CHECK' END AS result
FROM   registrar_log;

SELECT (SELECT status        FROM students WHERE student_id = 1049) AS student_1049_status,
       (SELECT max_students  FROM courses  WHERE course_id  = 115)  AS course_115_max_students
FROM   dual;

-- ===========================================
-- SCRIPT  : 06_integration_test.sql (Phase 5.1)
-- Purpose : run tests P1-P15 in one transaction, then ROLLBACK
-- Author  : [Umuhire Kevine] | ID: [28877]
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED;
VARIABLE b_enr_before NUMBER
VARIABLE b_log_before NUMBER

DECLARE
   v_msg VARCHAR2(400);
   v_enr NUMBER;
   v_old NUMBER;
   v_new NUMBER;
   v_cnt NUMBER;

   PROCEDURE show(p_test VARCHAR2, p_text VARCHAR2) IS
   BEGIN
      DBMS_OUTPUT.PUT_LINE(RPAD(p_test, 5) || p_text);
   END show;
BEGIN
   SELECT COUNT(*) INTO :b_enr_before FROM enrollments;
   SELECT COUNT(*) INTO :b_log_before FROM registrar_log;
   show('PRE', 'Enrollments before: ' || :b_enr_before ||
               ', log rows before: ' || :b_log_before);

   -- Test conditions (rolled back at the end)
   UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
   UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

   registrar_pkg.reset_session;

   registrar_pkg.enroll_student(1010, 103, v_msg);      show('P1', v_msg);
   registrar_pkg.enroll_student(1001, 'CS101', v_msg);  show('P2', v_msg);
   registrar_pkg.enroll_student(1016, 'CS501', v_msg);  show('P3', v_msg);
   registrar_pkg.enroll_student(1049, 104, v_msg);      show('P4', v_msg);
   registrar_pkg.enroll_student(1020, 'ENG101', v_msg); show('P5', v_msg);
   registrar_pkg.enroll_student(1030, 'XX999', v_msg);  show('P6', v_msg);

   show('P7', 'seats_left(103) = ' || reg_util_pkg.seats_left(103) ||
              ', seats_left(''CS202'') = ' || reg_util_pkg.seats_left('CS202'));

   -- P8: find the enrollment created in P1 with SQL
   SELECT enrollment_id INTO v_enr
     FROM enrollments WHERE student_id = 1010 AND course_id = 103;
   registrar_pkg.record_score(v_enr, 87.3, v_msg);      show('P8', v_msg);

   -- P9: out-of-range score; check enrollment 5 is unchanged
   SELECT score INTO v_old FROM enrollments WHERE enrollment_id = 5;
   registrar_pkg.record_score(5, 105, v_msg);
   SELECT score INTO v_new FROM enrollments WHERE enrollment_id = 5;
   show('P9', v_msg || ' | score before=' || NVL(TO_CHAR(v_old),'NULL') ||
              ', after=' || NVL(TO_CHAR(v_new),'NULL'));

   registrar_pkg.recalculate_gpa(1010, v_old, v_new);
   show('P10', TO_CHAR(v_old, 'FM0.00') || ' -> ' || TO_CHAR(v_new, 'FM0.00'));

   show('P11', reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) ||
               ' and ' ||
               reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));

   show('P12', 'Session summary:');
   registrar_pkg.print_session_summary;

   ROLLBACK;

   -- README question 3: summary after ROLLBACK, before reset_session
   show('Q3', 'Summary after ROLLBACK (before reset):');
   registrar_pkg.print_session_summary;

   registrar_pkg.reset_session;
   show('P13', 'Summary after reset_session:');
   registrar_pkg.print_session_summary;

   -- P14: can_enroll is private. Uncomment ONE line, take the screenshot
   -- of the PLS-00302 error, then comment it out again:
   -- v_msg := registrar_pkg.can_enroll(1010, 103);

   SELECT COUNT(*) INTO v_cnt FROM enrollments;
   show('P15', 'Enrollments after ROLLBACK: ' || v_cnt ||
               ' (before: ' || :b_enr_before || ')');
   SELECT COUNT(*) INTO v_cnt FROM registrar_log;
   show('P15', 'Log rows after ROLLBACK: ' || v_cnt ||
               ' (before: ' || :b_log_before || ')');
END;
/

-- P15 proof with plain SQL
SELECT COUNT(*) AS enrollments_now FROM enrollments;
SELECT COUNT(*) AS log_rows_now, :b_log_before AS log_rows_before FROM registrar_log;
SELECT student_id, status FROM students WHERE student_id = 1049;
SELECT course_id, max_students FROM courses WHERE course_id = 115;


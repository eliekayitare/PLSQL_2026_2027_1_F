-- ===========================================
-- FILE    : 06_integration_test.sql
-- Purpose : Phase 5.1 - tests P1-P15 in ONE transaction, then ROLLBACK
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- Branch  : 29556_larissa_daniella_niyoyita_assignment5
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200

PROMPT ===== BEFORE THE TEST =====
COLUMN enr_before     NEW_VALUE v_enr_before
COLUMN max_log_before NEW_VALUE v_max_log_before
SELECT COUNT(*) AS enr_before FROM enrollments;
SELECT NVL(MAX(log_id), 0) AS max_log_before FROM registrar_log;

-- Prepare test conditions (same transaction, no COMMIT)
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3     WHERE course_id  = 115;

DECLARE
   v_msg     VARCHAR2(400);
   v_eid     NUMBER;
   v_old     NUMBER;
   v_new     NUMBER;
   v_s_before enrollments.score%TYPE;
   v_s_after  enrollments.score%TYPE;
BEGIN
   registrar_pkg.reset_session;   -- known starting point for P12

   -- P1
   registrar_pkg.enroll_student(1010, 103, v_msg);
   DBMS_OUTPUT.PUT_LINE('P1 : ' || v_msg);

   -- find the P1 enrollment with SQL
   BEGIN
      SELECT enrollment_id INTO v_eid
        FROM enrollments
       WHERE student_id = 1010 AND course_id = 103;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         v_eid := NULL;
         DBMS_OUTPUT.PUT_LINE('P1 enrollment not found - P8 will be rejected');
   END;

   -- P2 - P6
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

   -- P7
   DBMS_OUTPUT.PUT_LINE('P7 : by id = ' || reg_util_pkg.seats_left(103) ||
                        ', by code = '  || reg_util_pkg.seats_left('CS202'));

   -- P8
   registrar_pkg.record_score(v_eid, 87.3, v_msg);
   DBMS_OUTPUT.PUT_LINE('P8 : ' || v_msg);

   -- P9: out-of-range score, prove the stored score is unchanged
   SELECT score INTO v_s_before FROM enrollments WHERE enrollment_id = 5;
   registrar_pkg.record_score(5, 105, v_msg);
   SELECT score INTO v_s_after  FROM enrollments WHERE enrollment_id = 5;
   DBMS_OUTPUT.PUT_LINE('P9 : ' || v_msg || ' | score before=' ||
                        NVL(TO_CHAR(v_s_before), 'NULL') || ' after=' ||
                        NVL(TO_CHAR(v_s_after),  'NULL'));

   -- P10
   registrar_pkg.recalculate_gpa(1010, v_old, v_new);
   DBMS_OUTPUT.PUT_LINE('P10: ' || TO_CHAR(v_old, 'FM0.00') || ' -> ' ||
                        TO_CHAR(v_new, 'FM0.00'));

   -- P11
   DBMS_OUTPUT.PUT_LINE('P11: 1001 = ' ||
        reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1001)) ||
        ' | 1010 = ' ||
        reg_util_pkg.format_rwf(report_pkg.tuition_for_student(1010)));
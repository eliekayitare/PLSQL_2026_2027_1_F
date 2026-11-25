-- ===================================
-- FILE : 06_integration_test.sql
-- Phase 5 integration tests P1-P15
-- ===================================
SET SERVEROUTPUT ON;

-- Prepare conditions
UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
UPDATE courses  SET max_students = 3        WHERE course_id = 115;

DECLARE
   v_msg        VARCHAR2(400);
   v_eid        NUMBER;
   v_old        NUMBER;
   v_new        NUMBER;
   v_seats1     NUMBER;
   v_seats2     NUMBER;
BEGIN
   -- P1
   registrar_pkg.enroll_student(1010, 103, v_msg);
   DBMS_OUTPUT.PUT_LINE('P1: ' || v_msg);

   -- find P1 enrollment id for P8
   SELECT enrollment_id INTO v_eid
     FROM enrollments
    WHERE student_id = 1010 AND course_id = 103
      AND ROWNUM = 1;

   -- P2
   registrar_pkg.enroll_student(1001, 'CS101', v_msg);
   DBMS_OUTPUT.PUT_LINE('P2: ' || v_msg);

   -- P3
   registrar_pkg.enroll_student(1016, 'CS501', v_msg);
   DBMS_OUTPUT.PUT_LINE('P3: ' || v_msg);

   -- P4
   registrar_pkg.enroll_student(1049, 104, v_msg);
   DBMS_OUTPUT.PUT_LINE('P4: ' || v_msg);

   -- P5
   registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
   DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);

   -- P6
   registrar_pkg.enroll_student(1030, 'XX999', v_msg);
   DBMS_OUTPUT.PUT_LINE('P6: ' || v_msg);

   -- P7
   v_seats1 := reg_util_pkg.seats_left(103);
   v_seats2 := reg_util_pkg.seats_left('CS202');
   DBMS_OUTPUT.PUT_LINE('P7: by id=' || v_seats1 || ' by code=' || v_seats2);

   -- P8
   registrar_pkg.record_score(v_eid, 87.3, v_msg);
   DBMS_OUTPUT.PUT_LINE('P8: ' || v_msg);

   -- P9
   registrar_pkg.record_score(5, 105, v_msg);
   DBMS_OUTPUT.PUT_LINE('P9: ' || v_msg);

   -- P10
   registrar_pkg.recalculate_gpa(1010, v_old, v_new);
   DBMS_OUTPUT.PUT_LINE('P10: ' || v_old || ' -> ' || v_new);

   -- P11
   DBMS_OUTPUT.PUT_LINE('P11: 1001=' || report_pkg.tuition_for_student(1001)
                        || ' 1010=' || report_pkg.tuition_for_student(1010));

   -- P12
   DBMS_OUTPUT.PUT_LINE('P12:');
   registrar_pkg.print_session_summary;

   -- P13
   registrar_pkg.reset_session;
   DBMS_OUTPUT.PUT_LINE('P13: after reset');
   registrar_pkg.print_session_summary;

   -- P14: Note: calling a private function is a compile error, 
   -- so we comment it out here. We will test it separately.
   -- registrar_pkg.can_enroll(1010, 103);

END;
/

-- P15: Rollback and verify
ROLLBACK;

PROMPT =====================================
PROMPT P15: enrollments count and log rows after rollback
PROMPT =====================================
SELECT COUNT(*) AS enrollments_count FROM enrollments;
SELECT COUNT(*) AS registrar_log_rows FROM registrar_log;
BEGIN
   registrar_pkg.can_enroll(1010, 103);
END;
/
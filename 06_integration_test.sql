NAMES:UWASE QUESIE
ID:29208

-- ===================================
-- SCRIPT  : 06_integration_test.sql
-- Purpose : Phase 5.1 - Integration testing (P1-P15) and Rollback proof
-- Author  : [Your Name] | ID: [Your ID]
-- ===================================

SET SERVEROUTPUT ON;
SET FEEDBACK OFF;

DECLARE
  v_msg  VARCHAR2(400);
  v_old  NUMBER; v_new  NUMBER;
  v_p1   NUMBER;
BEGIN
  DBMS_OUTPUT.PUT_LINE('--- STARTING INTEGRATION TEST ---');
  UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
  UPDATE courses  SET max_students = 3        WHERE course_id = 115;
  
  registrar_pkg.enroll_student(1010, 103, v_msg); DBMS_OUTPUT.PUT_LINE('P1: ' || v_msg);
  registrar_pkg.enroll_student(1001, 'CS101', v_msg); DBMS_OUTPUT.PUT_LINE('P2: ' || v_msg);
  registrar_pkg.enroll_student(1016, 'CS501', v_msg); DBMS_OUTPUT.PUT_LINE('P3: ' || v_msg);
  registrar_pkg.enroll_student(1049, 104, v_msg); DBMS_OUTPUT.PUT_LINE('P4: ' || v_msg);
  registrar_pkg.enroll_student(1020, 'ENG101', v_msg); DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);
  registrar_pkg.enroll_student(1030, 'XX999', v_msg); DBMS_OUTPUT.PUT_LINE('P6: ' || v_msg);

  SELECT MAX(enrollment_id) INTO v_p1 FROM enrollments WHERE student_id = 1010 AND course_id = 103;
  registrar_pkg.record_score(v_p1, 87.3, v_msg); DBMS_OUTPUT.PUT_LINE('P8: ' || v_msg);
  registrar_pkg.record_score(5, 105, v_msg); DBMS_OUTPUT.PUT_LINE('P9: ' || v_msg);
  registrar_pkg.recalculate_gpa(1010, v_old, v_new); DBMS_OUTPUT.PUT_LINE('P10: GPA ' || v_old || ' -> ' || v_new);

  DBMS_OUTPUT.PUT_LINE('--- P12: Session Summary ---');
  registrar_pkg.print_session_summary;
  DBMS_OUTPUT.PUT_LINE('--- P13: Reset & Summary ---');
  registrar_pkg.reset_session;
  registrar_pkg.print_session_summary;
END;
/

-- P7
SELECT reg_util_pkg.seats_left(103) AS seats_by_id, reg_util_pkg.seats_left('CS202') AS seats_by_code FROM dual;
-- P11
SELECT report_pkg.tuition_for_student(1001) AS t_1001, report_pkg.tuition_for_student(1010) AS t_1010 FROM dual;

-- P14 (Uncomment the line below to show the PLS-00302 error, take a screenshot, then re-comment it)
-- EXEC registrar_pkg.can_enroll(1010, 103);

ROLLBACK;
DBMS_OUTPUT.PUT_LINE('--- ROLLBACK COMPLETE ---');

-- P15
SELECT COUNT(*) AS enrollments_after_rollback FROM enrollments;
SELECT COUNT(*) AS log_rows_from_test FROM registrar_log WHERE logged_at >= SYSTIMESTAMP - INTERVAL '5' MINUTE;
-- ===================================
-- FILE : 06_integration_test.sql
-- Phase 5 integration tests P1-P15
-- ===================================

CREATE OR REPLACE NONEDITIONABLE PACKAGE reg_constants_pkg AS

    -- Grade boundaries
    c_grade_a CONSTANT NUMBER := 90;
    c_grade_b CONSTANT NUMBER := 80;
    c_grade_c CONSTANT NUMBER := 70;
    c_grade_d CONSTANT NUMBER := 60;
    c_pass_mark CONSTANT NUMBER := 60;

    -- Score rules
    c_score_min CONSTANT NUMBER := 0;
    c_score_max CONSTANT NUMBER := 100;
    c_rounding_step CONSTANT NUMBER := 0.5;

    -- GPA rules
    c_gpa_divisor CONSTANT NUMBER := 25;
    c_gpa_max CONSTANT NUMBER := 4.00;
    c_min_gpa_500 CONSTANT NUMBER := 3.00;

    -- Tuition
    c_tuition_per_credit CONSTANT NUMBER := 150000;

    -- Status values
    c_student_active CONSTANT VARCHAR2(20) := 'Active';
    c_enrollment_active CONSTANT VARCHAR2(20) := 'Active';

    -- Log action values
    c_log_enrollment CONSTANT VARCHAR2(30) := 'ENROLL';
    c_log_rejection CONSTANT VARCHAR2(30) := 'ENROLL_REJECTED';
    c_log_score_change CONSTANT VARCHAR2(30) := 'SCORE';
    c_log_gpa_change CONSTANT VARCHAR2(30) := 'GPA_UPDATE';
    c_log_score_rejection CONSTANT VARCHAR2(30) := 'SCORE_REJECTED';

END reg_constants_pkg;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_CONSTANTS_PKG';

ALTER PACKAGE registrar_pkg COMPILE BODY;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REGISTRAR_PKG';


SET SERVEROUTPUT ON;

-- Prepare test conditions
UPDATE students
SET status = 'Suspended'
WHERE student_id = 1049;

UPDATE courses
SET max_students = 3
WHERE course_id = 115;

SELECT enrollment_id, student_id, course_id, status
FROM enrollments
WHERE student_id = 1010
  AND course_id = 103;
  
  
SET SERVEROUTPUT ON;

DECLARE
    v_msg VARCHAR2(400);
BEGIN
    -- P1: Successful enrollment
    registrar_pkg.enroll_student(1010, 103, v_msg);
    DBMS_OUTPUT.PUT_LINE('P1: ' || v_msg);

    -- P2: Duplicate enrollment
    registrar_pkg.enroll_student(1001, 'CS101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P2: ' || v_msg);

    -- P3: Low GPA for 500-level course
    registrar_pkg.enroll_student(1016, 'CS501', v_msg);
    DBMS_OUTPUT.PUT_LINE('P3: ' || v_msg);

    -- P4: Suspended student
    registrar_pkg.enroll_student(1049, 104, v_msg);
    DBMS_OUTPUT.PUT_LINE('P4: ' || v_msg);

    -- P5: Full course
    registrar_pkg.enroll_student(1020, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);

    -- P6: Course not found
    registrar_pkg.enroll_student(1030, 'XX999', v_msg);
    DBMS_OUTPUT.PUT_LINE('P6: ' || v_msg);
END;
/  

DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.enroll_student(1001, 'ENG101', v_msg);
    DBMS_OUTPUT.PUT_LINE('P5: ' || v_msg);
END;
/

DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.record_score(121, 87.3, v_msg);
    DBMS_OUTPUT.PUT_LINE('P8: ' || v_msg);
END;
/

DECLARE
    v_msg VARCHAR2(400);
BEGIN
    registrar_pkg.record_score(5, 105, v_msg);
    DBMS_OUTPUT.PUT_LINE('P9: ' || v_msg);
END;
/

DECLARE
    v_old_gpa NUMBER;
    v_new_gpa NUMBER;
BEGIN
    registrar_pkg.recalculate_gpa(
        1010,
        v_old_gpa,
        v_new_gpa
    );

    DBMS_OUTPUT.PUT_LINE('P10: Old GPA = ' || v_old_gpa);
    DBMS_OUTPUT.PUT_LINE('P10: New GPA = ' || v_new_gpa);
END;
/


BEGIN
    DBMS_OUTPUT.PUT_LINE(
        'P11: Student 1001 tuition = ' ||
        report_pkg.tuition_for_student(1001) || ' RWF'
    );

    DBMS_OUTPUT.PUT_LINE(
        'P11: Student 1010 tuition = ' ||
        report_pkg.tuition_for_student(1010) || ' RWF'
    );
END;
/

BEGIN
    DBMS_OUTPUT.PUT_LINE('P12: SESSION SUMMARY');
    registrar_pkg.print_session_summary;
END;
/

BEGIN
    registrar_pkg.reset_session;

    DBMS_OUTPUT.PUT_LINE('P13: AFTER RESET');

    registrar_pkg.print_session_summary;
END;
/

BEGIN
    registrar_pkg.can_enroll(1010, 103);
END;
/

ROLLBACK;

SELECT COUNT(*) AS total_enrollments
FROM enrollments;

SELECT student_id, status
FROM students
WHERE student_id = 1049;

SELECT course_id, course_code, max_students
FROM courses
WHERE course_id = 115;

SELECT log_id,
       action,
       student_id,
       course_id,
       details
FROM registrar_log
ORDER BY log_id DESC;

SELECT line, text
FROM user_source
WHERE name = 'REGISTRAR_PKG'
  AND type = 'PACKAGE BODY'
  AND UPPER(text) LIKE '%COMMIT%'
ORDER BY line;
SELECT log_id,
       action,
       student_id,
       course_id,
       details,
       logged_at
FROM registrar_log
WHERE log_id BETWEEN 161 AND 172
ORDER BY log_id;

BEGIN
    registrar_pkg.can_enroll(1010, 103);
END;
/
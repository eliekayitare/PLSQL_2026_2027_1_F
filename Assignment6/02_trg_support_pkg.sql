-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : error codes, standard error messages, maintenance mode (R10)
-- Public  : c_err_* constants, c_enroll_dropped, raise_error,
--           set_maintenance_mode, is_maintenance_mode
-- Private : error_text, g_maintenance (flag, only changed via the procedure)
-- Author  : Nadia Niyompano | ID: 29124
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS
c_err_invalid_student CONSTANT PLS_INTEGER := -20101;
c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
c_err_course_full  CONSTANT PLS_INTEGER := -20103;
c_err_invalid_score  CONSTANT PLS_INTEGER := -20104;
c_err_grade_change  CONSTANT PLS_INTEGER := -20105;
c_err_course_in_use CONSTANT PLS_INTEGER := -20106;
c_err_capacity_too_low CONSTANT PLS_INTEGER := -20107;
c_err_maintenance_mode CONSTANT PLS_INTEGER := -20108;
c_err_gpa_too_low CONSTANT PLS_INTEGER := -20109;

c_enroll_dropped CONSTANT VARCHAR2(10) := 'Dropped';   

PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);
PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

g_maintenance BOOLEAN := FALSE;   -- private flag (R10)

  -- error_text: standard text for each code (private)
FUNCTION error_text(p_code PLS_INTEGER) RETURN VARCHAR2 IS
BEGIN
RETURN CASE p_code
WHEN c_err_invalid_student   THEN 'Invalid student data'
WHEN c_err_student_not_active THEN 'Student is not active'
WHEN c_err_course_full  THEN 'Course is full'
WHEN c_err_invalid_score THEN 'Invalid score'
WHEN c_err_grade_change  THEN 'Grade cannot be changed directly, change the score'
WHEN c_err_course_in_use  THEN 'Course still has enrollments'
WHEN c_err_capacity_too_low THEN 'Capacity is below the current number of Active enrollments'
WHEN c_err_maintenance_mode THEN 'Maintenance mode is on, enrollments are locked'
WHEN c_err_gpa_too_low  THEN 'GPA too low for a 500-level course'
ELSE 'Unknown error'
END;
END error_text;

--   raise_error: SQLERRM then reads 'ORA-20103: Course is full: <detail>'
--   (Oracle adds the 'ORA-nnnnn: ' prefix itself, so it is not added here.)
PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
BEGIN
RAISE_APPLICATION_ERROR(p_code,
error_text(p_code) || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
END raise_error;

PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
BEGIN
g_maintenance := NVL(p_on, FALSE);
END set_maintenance_mode;

FUNCTION is_maintenance_mode RETURN BOOLEAN IS
BEGIN
RETURN g_maintenance;
END is_maintenance_mode;

END trg_support_pkg;
/
SHOW ERRORS

 -- Package test (before any trigger exists) 
SET SERVEROUTPUT ON
BEGIN
BEGIN
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
EXCEPTION WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' match=' ||
CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full THEN 'YES' ELSE 'NO' END);
DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
BEGIN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
EXCEPTION WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' match=' ||
CASE WHEN SQLCODE = trg_support_pkg.c_err_invalid_score THEN 'YES' ELSE 'NO' END);
DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
--   Assignment 5 helpers still correct?
DBMS_OUTPUT.PUT_LINE('letter_grade(89.5)=' || reg_util_pkg.letter_grade(89.5) || ' (expect B)');
DBMS_OUTPUT.PUT_LINE('letter_grade(90)='   || reg_util_pkg.letter_grade(90)   || ' (expect A)');
DBMS_OUTPUT.PUT_LINE('letter_grade(59.5)=' || reg_util_pkg.letter_grade(59.5) || ' (expect F)');
DBMS_OUTPUT.PUT_LINE('round_score(87.3)='  || reg_util_pkg.round_score(87.3)  || ' (expect 87.5)');
DBMS_OUTPUT.PUT_LINE('round_score(87.2)='  || reg_util_pkg.round_score(87.2)  || ' (expect 87)');
DBMS_OUTPUT.PUT_LINE('maintenance mode  =' ||
CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END || ' (expect OFF)');
END;
/

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : error codes, one standard way to raise errors, and the maintenance-mode flag for the triggers
-- Public  : c_err_* constants (-20101 .. -20109), raise_error, set_maintenance_mode, is_maintenance_mode
-- Author  : Mugisha Uwase Talia | ID: 29211
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg AS
c_err_invalid_student CONSTANT PLS_INTEGER := -20101;
c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
c_err_course_full CONSTANT PLS_INTEGER := -20103;
c_err_invalid_score CONSTANT PLS_INTEGER := -20104;
c_err_grade_change CONSTANT PLS_INTEGER := -20105;
c_err_course_in_use CONSTANT PLS_INTEGER := -20106;
c_err_capacity_too_low CONSTANT PLS_INTEGER := -20107;
c_err_maintenance_mode CONSTANT PLS_INTEGER := -20108;
c_err_gpa_too_low  CONSTANT PLS_INTEGER := -20109;

PROCEDURE raise_error (p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);
PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);
FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

-- PRIVATE: the maintenance flag can only be changed through set_maintenance_mode (R10)
g_maintenance BOOLEAN := FALSE;
FUNCTION error_text (p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
BEGIN
RETURN CASE p_code
 WHEN c_err_invalid_student THEN 'Invalid student data'
 WHEN c_err_student_not_active THEN 'Student is not active'
 WHEN c_err_course_full THEN 'Course is full'
 WHEN c_err_invalid_score THEN 'Invalid score'
 WHEN c_err_grade_change  THEN 'The grade cannot be changed directly, change the score'
 WHEN c_err_course_in_use THEN 'Course is in use'
 WHEN c_err_capacity_too_low THEN 'Capacity is lower than the current enrollment'
 WHEN c_err_maintenance_mode THEN 'Maintenance mode is on'
 WHEN c_err_gpa_too_low THEN 'GPA too low for a 500-level course'
ELSE 'Unknown error'
END;
END error_text;

-- ---------------------------------------------
-- raise_error | Purpose: raises the standard error 'standard text: detail'
-- Params : p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL
-- ---------------------------------------------
PROCEDURE raise_error (p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
BEGIN
RAISE_APPLICATION_ERROR(p_code,
error_text(p_code) || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
END raise_error;

-- set_maintenance_mode | Params: p_on IN BOOLEAN | Rules: R10
PROCEDURE set_maintenance_mode (p_on IN BOOLEAN) IS
BEGIN
    g_maintenance := NVL(p_on, FALSE);
END set_maintenance_mode;

 -- is_maintenance_mode | Returns: BOOLEAN | Rules: R10
FUNCTION is_maintenance_mode RETURN BOOLEAN IS
BEGIN
RETURN g_maintenance;
END is_maintenance_mode;

END trg_support_pkg;
/

-- ===========================================
-- PHASE 1 TEST: raise_error with two codes, the maintenance flag, and the Assignment 5 functions
-- ===========================================
BEGIN
BEGIN
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || SQLCODE);
DBMS_OUTPUT.PUT_LINE('SQLERRM: ' || SQLERRM);
IF SQLCODE = trg_support_pkg.c_err_course_full THEN
DBMS_OUTPUT.PUT_LINE('Test 1: PASS');
ELSE
DBMS_OUTPUT.PUT_LINE('Test 1: FAIL');
END IF;
END;

BEGIN
trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
EXCEPTION
WHEN OTHERS THEN
DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || SQLCODE);
DBMS_OUTPUT.PUT_LINE('SQLERRM: ' || SQLERRM);
IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
DBMS_OUTPUT.PUT_LINE('Test 2: PASS');
ELSE
DBMS_OUTPUT.PUT_LINE('Test 2: FAIL');
END IF;
END;

DBMS_OUTPUT.PUT_LINE('Maintenance mode at start: '
|| CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
trg_support_pkg.set_maintenance_mode(TRUE);
DBMS_OUTPUT.PUT_LINE('After set_maintenance_mode(TRUE): '
|| CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
trg_support_pkg.set_maintenance_mode(FALSE);
DBMS_OUTPUT.PUT_LINE('After set_maintenance_mode(FALSE): '
|| CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);

DBMS_OUTPUT.PUT_LINE('reg_util_pkg.letter_grade(87.5) = ' || reg_util_pkg.letter_grade(87.5) || ' (expected B)');
DBMS_OUTPUT.PUT_LINE('reg_util_pkg.round_score(87.3)  = ' || reg_util_pkg.round_score(87.3) || ' (expected 87.5)');
END;
/
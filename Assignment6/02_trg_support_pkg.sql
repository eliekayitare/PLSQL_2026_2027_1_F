-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : error codes, standard error messages and maintenance mode
--           for the Registrar triggers (R10 and all error numbers)
-- Public  : c_err_invalid_student, c_err_student_not_active,
--           c_err_course_full, c_err_invalid_score, c_err_grade_change,
--           c_err_course_in_use, c_err_capacity_too_low,
--           c_err_maintenance_mode, c_err_gpa_too_low,
--           raise_error, set_maintenance_mode, is_maintenance_mode
-- Private : error_text (function), g_maintenance (flag)
-- Author  : [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg AS
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

  -- private flag: can only be changed through set_maintenance_mode (R10)
  g_maintenance BOOLEAN := FALSE;

  -- error_text (private): standard text for each error code.
  FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'Grade cannot be changed directly'
             WHEN c_err_course_in_use      THEN 'Course still has enrollments'
             WHEN c_err_capacity_too_low   THEN 'Capacity is lower than current enrollments'
             WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
             WHEN c_err_gpa_too_low        THEN 'GPA too low for this course'
             ELSE 'Unspecified error'
           END;
  END error_text;

  -- raise_error: RAISE_APPLICATION_ERROR with the standard text + detail.
  -- Oracle itself adds the 'ORA-2010x: ' prefix, so SQLERRM reads e.g.
  -- 'ORA-20103: Course is full: CS202 has 25 of 25 seats taken'.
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

-- Test block (before any trigger exists)
SET SERVEROUTPUT ON SIZE UNLIMITED
BEGIN
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Test 1: SQLCODE = ' || SQLCODE || ' | constant = ' ||
                         trg_support_pkg.c_err_course_full ||
                         ' | ' || CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full THEN 'PASS' ELSE 'FAIL' END);
    DBMS_OUTPUT.PUT_LINE('        ' || SQLERRM);
  END;

  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, 'GPA 2.50 is below 3.0');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Test 2: SQLCODE = ' || SQLCODE || ' | constant = ' ||
                         trg_support_pkg.c_err_gpa_too_low ||
                         ' | ' || CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN 'PASS' ELSE 'FAIL' END);
    DBMS_OUTPUT.PUT_LINE('        ' || SQLERRM);
  END;

  -- maintenance mode flag
  DBMS_OUTPUT.PUT_LINE('Maintenance default off: ' ||
    CASE WHEN NOT trg_support_pkg.is_maintenance_mode THEN 'PASS' ELSE 'FAIL' END);
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('Maintenance after ON : ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'PASS' ELSE 'FAIL' END);
  trg_support_pkg.set_maintenance_mode(FALSE);

  -- Assignment 5 helpers still work
  DBMS_OUTPUT.PUT_LINE('letter_grade(95)=' || reg_util_pkg.letter_grade(95) ||
                       ' (85)=' || reg_util_pkg.letter_grade(85) ||
                       ' (75)=' || reg_util_pkg.letter_grade(75) ||
                       ' (65)=' || reg_util_pkg.letter_grade(65) ||
                       ' (40)=' || reg_util_pkg.letter_grade(40) ||
                       ' (NULL)=' || NVL(reg_util_pkg.letter_grade(NULL), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('round_score(87.3)=' || TO_CHAR(reg_util_pkg.round_score(87.3), 'TM') ||
                       ' (72.2)=' || TO_CHAR(reg_util_pkg.round_score(72.2), 'TM') ||
                       ' (59.8)=' || TO_CHAR(reg_util_pkg.round_score(59.8), 'TM'));
END;
/

-- =====================================================================
-- Assignment 6 - Phase 1 : trg_support_pkg
-- Author : Qketzia Mpole | ID: 29027
-- Branch : 29027_qketzia_mpole_assignment6
-- =====================================================================
SET SERVEROUTPUT ON;

CREATE OR REPLACE PACKAGE trg_support_pkg AS
  -- Error-code constants (R1 .. R11)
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
  FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

  -- Private flag : can only be changed through set_maintenance_mode.
  g_maintenance BOOLEAN := FALSE;

  -- Private message formatter : guarantees one standard format.
  FUNCTION standard_message(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
      WHEN c_err_invalid_student    THEN 'Invalid student data'
      WHEN c_err_student_not_active THEN 'Student is not Active'
      WHEN c_err_course_full        THEN 'Course is full'
      WHEN c_err_invalid_score      THEN 'Invalid score'
      WHEN c_err_grade_change       THEN 'Grade cannot be changed independently'
      WHEN c_err_course_in_use      THEN 'Course is in use'
      WHEN c_err_capacity_too_low   THEN 'Capacity too low'
      WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
      WHEN c_err_gpa_too_low        THEN 'GPA too low'
      ELSE 'Unknown application error'
    END;
  END standard_message;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
    v_message VARCHAR2(512);
  BEGIN
    v_message := 'ORA-' || TO_CHAR(ABS(p_code)) || ': ' || standard_message(p_code);
    IF p_detail IS NOT NULL THEN
      v_message := v_message || ': ' || p_detail;
    END IF;
    RAISE_APPLICATION_ERROR(p_code, v_message);
  END raise_error;

  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
  BEGIN
    g_maintenance := p_on;
  END set_maintenance_mode;

  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance;
  END is_maintenance_mode;

END trg_support_pkg;
/

-- ---------------------------------------------------------------------
-- Phase 1 test : two error codes + A5 utility functions
-- ---------------------------------------------------------------------
DECLARE
  PROCEDURE try(p_code IN PLS_INTEGER) IS
  BEGIN
    BEGIN
      trg_support_pkg.raise_error(p_code, 'phase 1 test');
      DBMS_OUTPUT.PUT_LINE('FAIL: no exception raised for ' || p_code);
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE = p_code THEN
          DBMS_OUTPUT.PUT_LINE('PASS: SQLCODE ' || SQLCODE || ' = constant ' || p_code ||
                               ' | ' || SQLERRM);
        ELSE
          DBMS_OUTPUT.PUT_LINE('FAIL: SQLCODE ' || SQLCODE || ' <> constant ' || p_code ||
                               ' | ' || SQLERRM);
        END IF;
    END;
  END;
BEGIN
  try(trg_support_pkg.c_err_invalid_score);
  try(trg_support_pkg.c_err_course_full);

  DBMS_OUTPUT.PUT_LINE('reg_util_pkg.letter_grade(92) = ' ||
                       reg_util_pkg.letter_grade(92) || ' (expected A)');
  DBMS_OUTPUT.PUT_LINE('reg_util_pkg.round_score(87.3) = ' ||
                       reg_util_pkg.round_score(87.3) || ' (expected 87.5)');
END;
/

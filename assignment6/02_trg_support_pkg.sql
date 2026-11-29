-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : error codes, standard error messages, maintenance mode
-- Rules   : R1-R9, R11 (error codes), R10 (maintenance flag)
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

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

  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

  -- Private flag (R10): can only be changed through set_maintenance_mode
  g_maintenance BOOLEAN := FALSE;

  -- Private: standard text for each error code
  FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
      WHEN c_err_invalid_student    THEN 'Invalid student data'
      WHEN c_err_student_not_active THEN 'Student is not active'
      WHEN c_err_course_full        THEN 'Course is full'
      WHEN c_err_invalid_score      THEN 'Invalid score'
      WHEN c_err_grade_change       THEN 'Grade cannot be changed directly, change the score'
      WHEN c_err_course_in_use      THEN 'Course still has enrollments'
      WHEN c_err_capacity_too_low   THEN 'Capacity lower than current Active enrollments'
      WHEN c_err_maintenance_mode   THEN 'Maintenance mode is ON, changes not allowed'
      WHEN c_err_gpa_too_low        THEN 'GPA too low for a 500-level course'
      ELSE 'Unknown error'
    END;
  END error_text;

  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN

    -- Every trigger error goes through here: 'ORA-20xxx: standard text: detail'
    RAISE_APPLICATION_ERROR(p_code,
      error_text(p_code) ||
      CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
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

-- Phase 1 test: two error codes, SQLCODE must equal the constant; then the A5 functions
BEGIN
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'CS202 has 25 of 25 seats taken');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' match=' ||
      CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full THEN 'YES' ELSE 'NO' END);
    DBMS_OUTPUT.PUT_LINE(SQLERRM);
  END;

  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low, 'GPA 2.5');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' match=' ||
      CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN 'YES' ELSE 'NO' END);
    DBMS_OUTPUT.PUT_LINE(SQLERRM);
  END;

  DBMS_OUTPUT.PUT_LINE('letter_grade(95)=' || reg_util_pkg.letter_grade(95)
                    || ' (60)=' || reg_util_pkg.letter_grade(60)
                    || ' (59)=' || reg_util_pkg.letter_grade(59));
  DBMS_OUTPUT.PUT_LINE('round_score(87.3)=' || reg_util_pkg.round_score(87.3)
                    || ' (87.8)=' || reg_util_pkg.round_score(87.8));

  -- Maintenance flag can only be changed through the procedure
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('maintenance on  = ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('maintenance off = ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
END;
/

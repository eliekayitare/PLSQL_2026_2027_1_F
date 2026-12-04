-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : error codes, one standard error procedure and the
--           maintenance-mode flag (rule R10) used by all triggers
-- Author  : Ingabire Alicia | ID: 20251SEN126
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE trg_support_pkg AS
  c_err_invalid_student CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low CONSTANT PLS_INTEGER := -20109;

  PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                         p_detail IN VARCHAR2 DEFAULT NULL);

  PROCEDURE set_maintenance_mode (p_on IN BOOLEAN);

  FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS

  -- private flag: can only be changed through set_maintenance_mode
  g_maintenance BOOLEAN := FALSE;

  -- private: standard text for each error code
  FUNCTION error_text (p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full THEN 'Course is full'
             WHEN c_err_invalid_score THEN 'Invalid score'
             WHEN c_err_grade_change THEN 'Grade cannot be changed on its own'
             WHEN c_err_course_in_use THEN 'Course is in use'
             WHEN c_err_capacity_too_low THEN 'Capacity is lower than the current Active enrollments'
             WHEN c_err_maintenance_mode THEN 'Maintenance mode is on'
             WHEN c_err_gpa_too_low        THEN 'GPA is too low for this course'
             ELSE 'Unknown error'
           END;
  END error_text;

  PROCEDURE raise_error (p_code   IN PLS_INTEGER,
                         p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    RAISE_APPLICATION_ERROR(
      p_code,
      'ORA' || TO_CHAR(p_code) || ': ' || error_text(p_code)
      || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
  END raise_error;

  PROCEDURE set_maintenance_mode (p_on IN BOOLEAN) IS
  BEGIN
    g_maintenance := NVL(p_on, FALSE);
  END set_maintenance_mode;

  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance;
  END is_maintenance_mode;

END trg_support_pkg;
/

SHOW ERRORS PACKAGE BODY trg_support_pkg

-- ===========================================
-- Test of the package (before any trigger exists)
-- ===========================================
BEGIN
  -- Test 1: raise_error with a detail
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'CS202 has 25 of 25 seats taken');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('T1 SQLCODE = ' || SQLCODE);
      DBMS_OUTPUT.PUT_LINE('T1 SQLERRM = ' || SQLERRM);
      IF SQLCODE = trg_support_pkg.c_err_course_full THEN
        DBMS_OUTPUT.PUT_LINE('T1 PASS');
      ELSE
        DBMS_OUTPUT.PUT_LINE('T1 FAIL');
      END IF;
  END;

  -- Test 2: raise_error without a detail, another code
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('T2 SQLCODE = ' || SQLCODE);
      DBMS_OUTPUT.PUT_LINE('T2 SQLERRM = ' || SQLERRM);
      IF SQLCODE = trg_support_pkg.c_err_invalid_score THEN
        DBMS_OUTPUT.PUT_LINE('T2 PASS');
      ELSE
        DBMS_OUTPUT.PUT_LINE('T2 FAIL');
      END IF;
  END;

  -- Test 3: maintenance mode flag
  DBMS_OUTPUT.PUT_LINE('T3 at start     : ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('T3 after TRUE   : ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('T3 after FALSE  : ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'ON' ELSE 'OFF' END);

  -- Test 4: Assignment 5 helper functions still work
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(95)   = ' || reg_util_pkg.letter_grade(95));
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(85)   = ' || reg_util_pkg.letter_grade(85));
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(72)   = ' || reg_util_pkg.letter_grade(72));
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(65)   = ' || reg_util_pkg.letter_grade(65));
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(40)   = ' || reg_util_pkg.letter_grade(40));
  DBMS_OUTPUT.PUT_LINE('T4 letter_grade(NULL) = ' || NVL(reg_util_pkg.letter_grade(NULL), 'NULL'));
  DBMS_OUTPUT.PUT_LINE('T4 round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
  DBMS_OUTPUT.PUT_LINE('T4 round_score(72.2)  = ' || reg_util_pkg.round_score(72.2));
END;
/
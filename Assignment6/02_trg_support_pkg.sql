-- ===========================================
-- PACKAGE : trg_support_pkg
-- Purpose : error codes, uniform error messages and maintenance mode
-- Public  : c_err_* constants, raise_error, set_maintenance_mode,
--           is_maintenance_mode
-- Private : error_text, g_maintenance
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

  PROCEDURE raise_error(p_code   IN PLS_INTEGER,p_detail IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

  -- private flag: can only be changed through set_maintenance_mode (R10)
  g_maintenance BOOLEAN := FALSE;

  -- -------------------------------------------
  -- error_text (private)
  -- Purpose : standard message text for each error code
  -- Params  : p_code (IN PLS_INTEGER)
  -- -------------------------------------------
  FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'Grade cannot be changed directly'
             WHEN c_err_course_in_use      THEN 'Course is in use'
             WHEN c_err_capacity_too_low   THEN 'Capacity is below current enrollments'
             WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
             WHEN c_err_gpa_too_low        THEN 'GPA too low for this course'
             ELSE 'Unknown error'
           END;
  END error_text;

  -- -------------------------------------------
  -- raise_error
  -- Purpose : raise an application error with the standard text + detail
  -- Params  : p_code (IN PLS_INTEGER), p_detail (IN VARCHAR2, optional)
  -- Note    : Oracle adds the 'ORA-20103: ' prefix itself
  -- -------------------------------------------
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,p_detail IN VARCHAR2 DEFAULT NULL) IS
    v_msg VARCHAR2(2000);
  BEGIN
    v_msg := error_text(p_code);
    IF p_detail IS NOT NULL THEN
      v_msg := v_msg || ': ' || p_detail;
    END IF;
    RAISE_APPLICATION_ERROR(p_code, v_msg);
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

-- ===========================================
-- Test before writing any trigger
-- ===========================================
SET SERVEROUTPUT ON
BEGIN
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,'CS202 has 25 of 25 seats taken');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
      DBMS_OUTPUT.PUT_LINE('Equals c_err_course_full: ' ||
        CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full THEN 'YES' ELSE 'NO' END);
  END;
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score,'score 105 is outside 0 to 100');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('SQLCODE=' || SQLCODE || ' | ' || SQLERRM);
      DBMS_OUTPUT.PUT_LINE('Equals c_err_invalid_score: ' ||
        CASE WHEN SQLCODE = trg_support_pkg.c_err_invalid_score THEN 'YES' ELSE 'NO' END);
  END;

  -- maintenance flag
  DBMS_OUTPUT.PUT_LINE('Maintenance at start: ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('After set TRUE      : ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('After set FALSE     : ' ||
    CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
END;
/

-- Assignment 5 helpers still work
SELECT reg_util_pkg.letter_grade(95)    AS a_grade,
       reg_util_pkg.letter_grade(89.5)  AS b_grade,
       reg_util_pkg.letter_grade(59.9)  AS f_grade,
       reg_util_pkg.letter_grade(NULL)  AS null_grade,
       reg_util_pkg.round_score(87.3)   AS r1,
       reg_util_pkg.round_score(87.8)   AS r2
FROM   dual;
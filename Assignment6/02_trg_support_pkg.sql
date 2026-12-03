-- ============================================================
-- Assignment 6 | Phase 1 : trg_support_pkg
-- Error codes, standard error messages and maintenance mode
-- Author   : Uwera Justine | ID: 28866
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE trg_support_pkg AS
  -- Error codes (one per rule error)
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

  -- Raises the error with the standard text for the code plus an optional detail
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL);

  -- Maintenance mode (rule R10): the flag itself is private to the body
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS
  -- Private flag: only set_maintenance_mode can change it
  g_maintenance BOOLEAN := FALSE;

  -- Private: standard text for each code
  FUNCTION std_message(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'Grade cannot be changed directly, change the score instead'
             WHEN c_err_course_in_use      THEN 'Course still has enrollments and cannot be deleted'
             WHEN c_err_capacity_too_low   THEN 'Capacity is lower than the current number of active enrollments'
             WHEN c_err_maintenance_mode   THEN 'Enrollments are locked: maintenance mode is ON'
             WHEN c_err_gpa_too_low        THEN 'GPA too low for a 500-level course'
             ELSE 'Unknown error'
           END;
  END std_message;

  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    -- RAISE_APPLICATION_ERROR itself adds the 'ORA-2010x: ' prefix
    RAISE_APPLICATION_ERROR(
      p_code,
      std_message(p_code) || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END
    );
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

-- ------------------------------------------------------------
-- Test block (run before writing any trigger)
-- ------------------------------------------------------------
BEGIN
  -- Test 1: course full
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'CS202 has 25 of 25 seats taken');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | ' || SQLERRM);
    DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full THEN 'PASS' ELSE 'FAIL' END);
  END;

  -- Test 2: invalid score, no detail
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_score);
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | ' || SQLERRM);
    DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_invalid_score THEN 'PASS' ELSE 'FAIL' END);
  END;

  -- Maintenance flag
  DBMS_OUTPUT.PUT_LINE('Maintenance at start (expect FALSE): '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('After set TRUE: '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('After set FALSE: '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);

  -- Assignment 5 helpers verification
  DBMS_OUTPUT.PUT_LINE('letter_grade(95) = ' || reg_util_pkg.letter_grade(95) || ' (expect A)');
  DBMS_OUTPUT.PUT_LINE('letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5) || ' (expect F)');
  DBMS_OUTPUT.PUT_LINE('round_score(87.3) = ' || reg_util_pkg.round_score(87.3) || ' (expect 87.5)');
  DBMS_OUTPUT.PUT_LINE('round_score(70.7) = ' || reg_util_pkg.round_score(70.7) || ' (expect 70.5)');
END;
/

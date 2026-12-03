-- ============================================================
-- INSY 8311 - Assignment 6 : Guarding the Registrar Data
-- File    : 02_trg_support_pkg.sql   (Phase 1)
-- Author  : Munezero Sandra | ID: 28759
-- Purpose : shared trigger logic: error codes, one standard error
--           format, and the maintenance-mode flag (rule R10)
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ------------------------------------------------------------
-- Specification (the public interface)
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE trg_support_pkg IS
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;  -- R1
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;  -- R3
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;  -- R4
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;  -- R5
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;  -- R6
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;  -- R9
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;  -- R9
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;  -- R10
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;  -- R11

  -- Rule value used by R11, kept here so it is not typed inside a trigger
  c_min_gpa_500_level      CONSTANT NUMBER := 3.0;

  -- Raise one of the errors above with the standard message format
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL);

  -- Maintenance mode (R10): the flag itself is private to the body
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

-- ------------------------------------------------------------
-- Body (the implementation)
-- ------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

  -- Private flag: can only be changed through set_maintenance_mode
  g_maintenance BOOLEAN := FALSE;

  -- Private function: the standard text for each error code
  FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'Grade cannot be changed on its own'
             WHEN c_err_course_in_use      THEN 'Course is in use'
             WHEN c_err_capacity_too_low   THEN 'Capacity is too low'
             WHEN c_err_maintenance_mode   THEN 'Maintenance mode is on'
             WHEN c_err_gpa_too_low        THEN 'GPA is too low for this course'
             ELSE 'Unknown registrar error'
           END;
  END error_text;

  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    -- Oracle adds the 'ORA-20103: ' prefix itself, so only the text is built here
    RAISE_APPLICATION_ERROR(
      p_code,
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

SHOW ERRORS PACKAGE trg_support_pkg
SHOW ERRORS PACKAGE BODY trg_support_pkg

-- ------------------------------------------------------------
-- Phase 1 test (before any trigger is written)
-- ------------------------------------------------------------
PROMPT === Test 1: raise_error with two different codes ===
BEGIN
  -- Code 1: course full, with a detail text
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'CS202 has 25 of 25 seats taken');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
    DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
    DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                              THEN 'PASS' ELSE 'FAIL' END
                         || ' (expected ' || trg_support_pkg.c_err_course_full || ')');
  END;

  -- Code 2: GPA too low, without a detail text
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low);
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
    DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
    DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low
                              THEN 'PASS' ELSE 'FAIL' END
                         || ' (expected ' || trg_support_pkg.c_err_gpa_too_low || ')');
  END;
END;
/

PROMPT === Test 2: maintenance mode flag ===
DECLARE
  FUNCTION yn(p_b BOOLEAN) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE WHEN p_b THEN 'TRUE' ELSE 'FALSE' END;
  END yn;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Initial value        : ' || yn(trg_support_pkg.is_maintenance_mode)
                       || ' (expected FALSE)');
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('After set(TRUE)      : ' || yn(trg_support_pkg.is_maintenance_mode)
                       || ' (expected TRUE)');
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('After set(FALSE)     : ' || yn(trg_support_pkg.is_maintenance_mode)
                       || ' (expected FALSE)');
END;
/

PROMPT === Test 3: Assignment 5 helpers still work ===
DECLARE
  PROCEDURE chk_grade(p_score NUMBER, p_expected VARCHAR2) IS
    v_got VARCHAR2(10) := reg_util_pkg.letter_grade(p_score);
  BEGIN
    DBMS_OUTPUT.PUT_LINE('letter_grade(' || p_score || ') = ' || v_got
      || ' (expected ' || p_expected || ') '
      || CASE WHEN v_got = p_expected THEN 'PASS' ELSE 'FAIL' END);
  END chk_grade;

  PROCEDURE chk_round(p_score NUMBER, p_expected NUMBER) IS
    v_got NUMBER := reg_util_pkg.round_score(p_score);
  BEGIN
    DBMS_OUTPUT.PUT_LINE('round_score(' || p_score || ') = ' || v_got
      || ' (expected ' || p_expected || ') '
      || CASE WHEN v_got = p_expected THEN 'PASS' ELSE 'FAIL' END);
  END chk_round;
BEGIN
  chk_grade(95,   'A');
  chk_grade(90,   'A');
  chk_grade(85,   'B');
  chk_grade(75,   'C');
  chk_grade(65,   'D');
  chk_grade(60,   'D');
  chk_grade(59.5, 'F');
  chk_round(87.3, 87.5);
  chk_round(87.2, 87);
  chk_round(87.25, 87.5);
  chk_round(100,  100);
END;
/

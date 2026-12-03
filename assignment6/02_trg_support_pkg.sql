-- ===========================================
-- PACKAGE : trg_support_pkg   (Phase 1)
-- Purpose : shared logic for every trigger: the error codes, one
--           standard error message format, and maintenance mode (R10)
-- Public  : c_err_... error-code constants, status constants,
--           raise_error, set_maintenance_mode, is_maintenance_mode
-- Private : error_text (standard message per code),
--           g_maintenance (the maintenance flag, FALSE at start)
-- Author  : Rwigamba Irakoze Corban 20251sen254
-- ===========================================
CREATE OR REPLACE PACKAGE trg_support_pkg IS

  -- Error codes (one per error in the rules table)
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;   -- R1
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;   -- R3
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;   -- R4
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;   -- R5
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;   -- R6
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;   -- R9
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;   -- R9
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;   -- R10
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;   -- R11

  -- Status values used by the triggers ('Active' comes from reg_constants_pkg)
  c_status_inactive        CONSTANT VARCHAR2(20) := 'Inactive';
  c_status_suspended       CONSTANT VARCHAR2(20) := 'Suspended';
  c_status_graduated       CONSTANT VARCHAR2(20) := 'Graduated';
  c_enroll_dropped         CONSTANT VARCHAR2(20) := 'Dropped';

  -- Raise an error with the standard message for p_code plus a detail
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL);

  -- Switch maintenance mode on or off (R10)
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);

  -- Is maintenance mode on?
  FUNCTION is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/
SHOW ERRORS PACKAGE trg_support_pkg

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

  -- Private flag: can only be changed through set_maintenance_mode
  g_maintenance BOOLEAN := FALSE;

  -- -------------------------------------------
  -- error_text (private)
  -- Purpose : the standard text for each error code
  -- -------------------------------------------
  FUNCTION error_text(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
             WHEN c_err_invalid_student    THEN 'Invalid student data'
             WHEN c_err_student_not_active THEN 'Student is not active'
             WHEN c_err_course_full        THEN 'Course is full'
             WHEN c_err_invalid_score      THEN 'Invalid score'
             WHEN c_err_grade_change       THEN 'A grade can only change through its score'
             WHEN c_err_course_in_use      THEN 'Course is still in use'
             WHEN c_err_capacity_too_low   THEN 'Capacity too low'
             WHEN c_err_maintenance_mode   THEN 'Enrollments are in maintenance mode'
             WHEN c_err_gpa_too_low        THEN 'GPA too low for a 500-level course'
             ELSE 'Registrar error'
           END;
  END error_text;

  -- -------------------------------------------
  -- raise_error
  -- Purpose : RAISE_APPLICATION_ERROR with the standard message,
  --           e.g. 'ORA-20103: Course is full: ENG101 has 4 of 3 seats taken'
  -- -------------------------------------------
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    IF p_detail IS NULL THEN
      RAISE_APPLICATION_ERROR(p_code, error_text(p_code));
    ELSE
      RAISE_APPLICATION_ERROR(p_code, error_text(p_code) || ': ' || p_detail);
    END IF;
  END raise_error;

  -- -------------------------------------------
  -- set_maintenance_mode / is_maintenance_mode (R10)
  -- -------------------------------------------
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
SHOW ERRORS PACKAGE BODY trg_support_pkg

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'TRG_SUPPORT_PKG'
ORDER  BY object_type;

-- -------------------------------------------
-- Test the package before any trigger exists
-- -------------------------------------------
SET SERVEROUTPUT ON
BEGIN
  -- Test 1: course full
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'CS202 has 25 of 25 seats taken');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | ' || SQLERRM);
      DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_course_full
                                THEN 'PASS: SQLCODE equals c_err_course_full'
                                ELSE 'FAIL' END);
  END;

  -- Test 2: GPA too low
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
                                'student 1016 has GPA 2.7, CS501 needs 3.0');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | ' || SQLERRM);
      DBMS_OUTPUT.PUT_LINE(CASE WHEN SQLCODE = trg_support_pkg.c_err_gpa_too_low
                                THEN 'PASS: SQLCODE equals c_err_gpa_too_low'
                                ELSE 'FAIL' END);
  END;

  -- Test 3: maintenance mode switch
  trg_support_pkg.set_maintenance_mode(TRUE);
  DBMS_OUTPUT.PUT_LINE('Maintenance on  : '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);
  trg_support_pkg.set_maintenance_mode(FALSE);
  DBMS_OUTPUT.PUT_LINE('Maintenance off : '
    || CASE WHEN trg_support_pkg.is_maintenance_mode THEN 'TRUE' ELSE 'FALSE' END);

  -- Test 4: the Assignment 5 helpers still work
  DBMS_OUTPUT.PUT_LINE('round_score(87.3)   = ' || reg_util_pkg.round_score(87.3));   -- 87.5
  DBMS_OUTPUT.PUT_LINE('round_score(78.74)  = ' || reg_util_pkg.round_score(78.74));  -- 78.5
  DBMS_OUTPUT.PUT_LINE('letter_grade(87.5)  = ' || reg_util_pkg.letter_grade(87.5));  -- B
  DBMS_OUTPUT.PUT_LINE('letter_grade(90)    = ' || reg_util_pkg.letter_grade(90));    -- A
  DBMS_OUTPUT.PUT_LINE('letter_grade(59.5)  = ' || reg_util_pkg.letter_grade(59.5));  -- F
  DBMS_OUTPUT.PUT_LINE('letter_grade(NULL)  = ' || NVL(reg_util_pkg.letter_grade(NULL), 'NULL'));
END;
/

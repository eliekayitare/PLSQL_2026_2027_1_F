-- =====================================================
-- 02_trg_support_pkg.sql  |  Phase 1
-- Error codes, error messages and maintenance mode
-- Author: Sharangabo Marvin Joseph | ID: 29729
-- =====================================================
SET SERVEROUTPUT ON

-- ============ PACKAGE SPEC (what others can see) ============
CREATE OR REPLACE PACKAGE trg_support_pkg IS

  -- Error codes (one per rule)
  c_err_invalid_student    CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full        CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score      CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change       CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use      CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low   CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode   CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low        CONSTANT PLS_INTEGER := -20109;

  -- Raise an error with a standard message
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL);

  -- Turn maintenance mode on/off and check it
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION  is_maintenance_mode RETURN BOOLEAN;

END trg_support_pkg;
/

-- ============ PACKAGE BODY (the actual code) ============
CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

  -- Private flag, starts as FALSE (off)
  g_maintenance BOOLEAN := FALSE;

  -- Private function: gives the message for each code
  FUNCTION get_message(p_code IN PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    IF    p_code = c_err_invalid_student    THEN RETURN 'Invalid student data';
    ELSIF p_code = c_err_student_not_active THEN RETURN 'Student is not active';
    ELSIF p_code = c_err_course_full        THEN RETURN 'Course is full';
    ELSIF p_code = c_err_invalid_score      THEN RETURN 'Invalid score';
    ELSIF p_code = c_err_grade_change       THEN RETURN 'Grade can only change through the score';
    ELSIF p_code = c_err_course_in_use      THEN RETURN 'Course still has enrollments';
    ELSIF p_code = c_err_capacity_too_low   THEN RETURN 'Capacity too low';
    ELSIF p_code = c_err_maintenance_mode   THEN RETURN 'Maintenance mode is on';
    ELSIF p_code = c_err_gpa_too_low        THEN RETURN 'GPA too low';
    ELSE  RETURN 'Unknown error';
    END IF;
  END get_message;

  -- Build the message and raise the error
  PROCEDURE raise_error(p_code   IN PLS_INTEGER,
                        p_detail IN VARCHAR2 DEFAULT NULL) IS
    v_msg VARCHAR2(2000);
  BEGIN
    v_msg := get_message(p_code);

    -- add the detail if there is one
    IF p_detail IS NOT NULL THEN
      v_msg := v_msg || ': ' || p_detail;
    END IF;

    RAISE_APPLICATION_ERROR(p_code, v_msg);
  END raise_error;

  -- Change the flag
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
  BEGIN
    g_maintenance := p_on;
  END set_maintenance_mode;

  -- Read the flag
  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance;
  END is_maintenance_mode;

END trg_support_pkg;
/

SHOW ERRORS

-- ============ TESTS ============
BEGIN
  -- Test 1: course full (with detail)
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                'CS202 has 25 of 25 seats taken');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | ' || SQLERRM);
      IF SQLCODE = trg_support_pkg.c_err_course_full THEN
        DBMS_OUTPUT.PUT_LINE('PASS');
      ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL');
      END IF;
  END;

  -- Test 2: GPA too low (no detail)
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low);
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE || ' | ' || SQLERRM);
      IF SQLCODE = trg_support_pkg.c_err_gpa_too_low THEN
        DBMS_OUTPUT.PUT_LINE('PASS');
      ELSE
        DBMS_OUTPUT.PUT_LINE('FAIL');
      END IF;
  END;

  -- Test 3: maintenance mode
  trg_support_pkg.set_maintenance_mode(TRUE);
  IF trg_support_pkg.is_maintenance_mode THEN
    DBMS_OUTPUT.PUT_LINE('Maintenance ON  -> PASS');
  END IF;

  trg_support_pkg.set_maintenance_mode(FALSE);
  IF NOT trg_support_pkg.is_maintenance_mode THEN
    DBMS_OUTPUT.PUT_LINE('Maintenance OFF -> PASS');
  END IF;

  -- Test 4: Assignment 5 functions still work
  DBMS_OUTPUT.PUT_LINE('round_score(87.3)  = ' || reg_util_pkg.round_score(87.3));
  DBMS_OUTPUT.PUT_LINE('round_score(87.2)  = ' || reg_util_pkg.round_score(87.2));
  DBMS_OUTPUT.PUT_LINE('letter_grade(87.5) = ' || reg_util_pkg.letter_grade(87.5));
  DBMS_OUTPUT.PUT_LINE('letter_grade(90)   = ' || reg_util_pkg.letter_grade(90));
  DBMS_OUTPUT.PUT_LINE('letter_grade(59.5) = ' || reg_util_pkg.letter_grade(59.5));
END;
/

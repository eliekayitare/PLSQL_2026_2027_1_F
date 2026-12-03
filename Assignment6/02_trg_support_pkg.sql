-- ===========================================================
-- Author : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- Project: Assignment 6 - Guarding the Registrar Data (Triggers)
-- ===========================================================

-- PHASE 1: SHARED ERROR CODES AND MAINTENANCE MODE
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
  PROCEDURE raise_error(p_code IN PLS_INTEGER,p_detail IN VARCHAR2 DEFAULT NULL);
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg AS
  g_maintenance_mode BOOLEAN := FALSE;

  FUNCTION error_text(p_code PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    CASE p_code
      WHEN c_err_invalid_student THEN RETURN 'Invalid student data';
      WHEN c_err_student_not_active THEN RETURN 'Student is not Active';
      WHEN c_err_course_full THEN RETURN 'Course is full';
      WHEN c_err_invalid_score THEN RETURN 'Score must be between 0 and 100';
      WHEN c_err_grade_change THEN RETURN 'Grade cannot change without score';
      WHEN c_err_course_in_use THEN RETURN 'Course has enrollments and cannot be deleted';
      WHEN c_err_capacity_too_low THEN RETURN 'Capacity is below Active enrollments';
      WHEN c_err_maintenance_mode THEN RETURN 'Registrar maintenance mode is ON';
      WHEN c_err_gpa_too_low THEN RETURN 'GPA below 3.0 for a 500-level course';
      ELSE RETURN 'Registrar validation error';
    END CASE;
  END;

  PROCEDURE raise_error(p_code IN PLS_INTEGER,p_detail IN VARCHAR2 DEFAULT NULL) IS
    l_msg VARCHAR2(2000);
  BEGIN
    l_msg := 'ORA' || TO_CHAR(p_code) || ': ' || error_text(p_code);
    IF p_detail IS NOT NULL THEN l_msg := l_msg || ': ' || p_detail; END IF;
    RAISE_APPLICATION_ERROR(p_code,SUBSTR(l_msg,1,2000));
  END;

  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
  BEGIN g_maintenance_mode := NVL(p_on,FALSE); END;

  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN RETURN g_maintenance_mode; END;
END trg_support_pkg;
/

-- Two isolated error-code tests plus Assignment 5 utility checks.
BEGIN
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_invalid_student,'test');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Expected -20101, got '||SQLCODE||' '||SQLERRM);
    IF SQLCODE=trg_support_pkg.c_err_invalid_student THEN DBMS_OUTPUT.PUT_LINE('PASS'); ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
  END;
  BEGIN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,'test');
  EXCEPTION WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('Expected -20103, got '||SQLCODE||' '||SQLERRM);
    IF SQLCODE=trg_support_pkg.c_err_course_full THEN DBMS_OUTPUT.PUT_LINE('PASS'); ELSE DBMS_OUTPUT.PUT_LINE('FAIL'); END IF;
  END;
  DBMS_OUTPUT.PUT_LINE('Grade 91: '||reg_util_pkg.letter_grade(91));
  DBMS_OUTPUT.PUT_LINE('Rounded 87.3: '||reg_util_pkg.round_score(87.3));
END;
/

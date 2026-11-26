---Phase 1 – 02_trg_support_pkg.sql----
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
  g_maintenance BOOLEAN := FALSE;          -- private flag

  FUNCTION std_text(p_code PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
      WHEN c_err_invalid_student    THEN 'Invalid student data'
      WHEN c_err_student_not_active THEN 'Student is not active'
      WHEN c_err_course_full        THEN 'Course is full'
      WHEN c_err_invalid_score      THEN 'Invalid score'
      WHEN c_err_grade_change       THEN 'Grade cannot be changed directly'
      WHEN c_err_course_in_use      THEN 'Course still has enrollments'
      WHEN c_err_capacity_too_low   THEN 'Capacity is below current enrollments'
      WHEN c_err_maintenance_mode   THEN 'Maintenance mode: changes are blocked'
      WHEN c_err_gpa_too_low        THEN 'GPA too low for this course'
      ELSE 'Unknown error' END;
  END;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    RAISE_APPLICATION_ERROR(p_code,
      'ORA' || p_code || ': ' || std_text(p_code) ||
      CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail END);
  END;

  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
  BEGIN g_maintenance := p_on; END;

  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN RETURN g_maintenance; END;
END trg_support_pkg;
/
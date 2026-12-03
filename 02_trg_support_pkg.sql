
 PACKAGE : trg_support_pkg
 Purpose : Phase 1 - Error codes, messages and maintenance mode
 Author  : Uwase Quesie 
 ID: 29208

CREATE OR REPLACE PACKAGE trg_support_pkg IS
  -- Error Code Constants (R1 - R11)
  c_err_invalid_student   CONSTANT PLS_INTEGER := -20101;
  c_err_student_not_active CONSTANT PLS_INTEGER := -20102;
  c_err_course_full       CONSTANT PLS_INTEGER := -20103;
  c_err_invalid_score     CONSTANT PLS_INTEGER := -20104;
  c_err_grade_change      CONSTANT PLS_INTEGER := -20105;
  c_err_course_in_use     CONSTANT PLS_INTEGER := -20106;
  c_err_capacity_too_low  CONSTANT PLS_INTEGER := -20107;
  c_err_maintenance_mode  CONSTANT PLS_INTEGER := -20108;
  c_err_gpa_too_low       CONSTANT PLS_INTEGER := -20109;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL);
  
  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN);
  FUNCTION is_maintenance_mode RETURN BOOLEAN;
END trg_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY trg_support_pkg IS

  -- Private variable for maintenance mode (initialized to FALSE)
  g_maintenance_mode BOOLEAN := FALSE;

  -- Private function to map error codes to standard messages
  FUNCTION get_error_msg(p_code PLS_INTEGER) RETURN VARCHAR2 IS
  BEGIN
    CASE p_code
      WHEN c_err_invalid_student   THEN RETURN 'Invalid student data';
      WHEN c_err_student_not_active THEN RETURN 'Student is not active';
      WHEN c_err_course_full       THEN RETURN 'Course is full';
      WHEN c_err_invalid_score     THEN RETURN 'Invalid score';
      WHEN c_err_grade_change      THEN RETURN 'Cannot change grade without changing score';
      WHEN c_err_course_in_use     THEN RETURN 'Course still has enrollments';
      WHEN c_err_capacity_too_low  THEN RETURN 'New capacity is lower than active enrollments';
      WHEN c_err_maintenance_mode  THEN RETURN 'Database is in maintenance mode';
      WHEN c_err_gpa_too_low       THEN RETURN 'GPA is too low for 500-level course';
      ELSE RETURN 'Unknown error';
    END CASE;
  END get_error_msg;

  PROCEDURE raise_error(p_code IN PLS_INTEGER, p_detail IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    RAISE_APPLICATION_ERROR(p_code, get_error_msg(p_code) || CASE WHEN p_detail IS NOT NULL THEN ': ' || p_detail ELSE '' END);
  END raise_error;

  PROCEDURE set_maintenance_mode(p_on IN BOOLEAN) IS
  BEGIN
    g_maintenance_mode := p_on;
  END set_maintenance_mode;

  FUNCTION is_maintenance_mode RETURN BOOLEAN IS
  BEGIN
    RETURN g_maintenance_mode;
  END is_maintenance_mode;

END trg_support_pkg;
/
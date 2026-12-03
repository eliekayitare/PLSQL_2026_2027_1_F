NAMES:UWASE QUESIE
ID:29208

-- ===================================
-- PACKAGE : reg_util_pkg
-- Purpose : Phase 2 - Shared helper functions and overloading
-- Public  : letter_grade, round_score, student_name (x2), 
--           seats_left (x2), format_rwf
-- Author  : [Your Name] | ID: [Your ID]
-- ===================================

CREATE OR REPLACE PACKAGE reg_util_pkg IS
  FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2;
  FUNCTION round_score(p_score NUMBER) RETURN NUMBER;

  FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2;
  FUNCTION student_name(p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;

  FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER;
  FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

  FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_score IS NULL THEN RETURN NULL; END IF;
    IF p_score >= reg_constants_pkg.c_grade_a_lower THEN RETURN 'A';
    ELSIF p_score >= reg_constants_pkg.c_grade_b_lower THEN RETURN 'B';
    ELSIF p_score >= reg_constants_pkg.c_grade_c_lower THEN RETURN 'C';
    ELSIF p_score >= reg_constants_pkg.c_grade_d_lower THEN RETURN 'D';
    ELSE RETURN 'F';
    END IF;
  END letter_grade;

  FUNCTION round_score(p_score NUMBER) RETURN NUMBER IS
  BEGIN
    IF p_score IS NULL THEN RETURN NULL; END IF;
    RETURN ROUND(p_score / reg_constants_pkg.c_score_round_step) * reg_constants_pkg.c_score_round_step;
  END round_score;

  FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(200);
  BEGIN
    SELECT INITCAP(TRIM(first_name || ' ' || last_name))
      INTO v_name
      FROM students
     WHERE student_id = p_student_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
  END student_name;

  FUNCTION student_name(p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(NVL(p_first_name,'') || ' ' || NVL(p_last_name,'')));
  END student_name;

  FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER IS
    v_max    NUMBER;
    v_active NUMBER;
  BEGIN
    SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
    SELECT COUNT(*) INTO v_active
      FROM enrollments
     WHERE course_id = p_course_id AND status = reg_constants_pkg.c_status_active;
    RETURN v_max - v_active;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER IS
    v_course_id NUMBER;
  BEGIN
    SELECT course_id INTO v_course_id
      FROM courses WHERE course_code = UPPER(p_course_code);
    RETURN seats_left(v_course_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/
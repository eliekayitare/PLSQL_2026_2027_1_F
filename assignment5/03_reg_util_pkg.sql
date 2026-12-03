-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared read-only functions and overloading (R5, R6, R10)
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : [Umuhire Kevine] | ID: [28877]
-- ===========================================

CREATE OR REPLACE PACKAGE reg_util_pkg IS
   FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
   FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;
   FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;
   FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2;
   FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;
   FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;
   FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
SHOW ERRORS PACKAGE reg_util_pkg

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

   FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
   BEGIN
      IF p_score IS NULL THEN
         RETURN NULL;
      ELSIF p_score >= reg_constants_pkg.c_grade_a_min THEN
         RETURN 'A';
      ELSIF p_score >= reg_constants_pkg.c_grade_b_min THEN
         RETURN 'B';
      ELSIF p_score >= reg_constants_pkg.c_grade_c_min THEN
         RETURN 'C';
      ELSIF p_score >= reg_constants_pkg.c_grade_d_min THEN
         RETURN 'D';
      ELSE
         RETURN 'F';
      END IF;
   END letter_grade;

   FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
      v_step CONSTANT NUMBER := reg_constants_pkg.c_score_step;
   BEGIN
      IF p_score IS NULL THEN
         RETURN NULL;
      END IF;
      RETURN ROUND(p_score / v_step) * v_step;
   END round_score;

   FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
      v_full VARCHAR2(240);
   BEGIN
      SELECT TRIM(first_name) || ' ' || TRIM(last_name)
        INTO v_full
        FROM students
       WHERE student_id = p_student_id;
      RETURN v_full;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN 'Unknown student';
   END student_name;

   FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2)
      RETURN VARCHAR2 IS
      v_first VARCHAR2(120) := INITCAP(TRIM(p_first_name));
      v_last  VARCHAR2(120) := INITCAP(TRIM(p_last_name));
   BEGIN
      RETURN TRIM(v_first || ' ' || v_last);
   END student_name;

   FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
      v_capacity courses.max_students%TYPE;
      v_taken    NUMBER;
   BEGIN
      SELECT max_students
        INTO v_capacity
        FROM courses
       WHERE course_id = p_course_id;

      SELECT COUNT(*)
        INTO v_taken
        FROM enrollments
       WHERE course_id = p_course_id
         AND status = reg_constants_pkg.c_status_active;

      RETURN NVL(v_capacity, 0) - NVL(v_taken, 0);
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;
   END seats_left;

   FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
      v_cid courses.course_id%TYPE;
   BEGIN
      SELECT course_id
        INTO v_cid
        FROM courses
       WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

      RETURN seats_left(v_cid);
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;
   END seats_left;

   FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
      v_val NUMBER := NVL(p_amount, 0);
   BEGIN
      RETURN 'RWF ' || TO_CHAR(v_val, 'FM999,999,999,990');
   END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE BODY reg_util_pkg

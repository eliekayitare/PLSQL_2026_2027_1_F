-- ===================================
-- PACKAGE : reg_util_pkg
-- Purpose : pure/shared helper functions (no DML)
-- Public  : letter_grade, round_score, student_name (x2),
--           seats_left (x2), format_rwf
-- ===================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

   -- R6: letter grade from a score; NULL in -> NULL out
   FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2;

   -- R5: round to nearest 0.5
   FUNCTION round_score(p_score NUMBER) RETURN NUMBER;

   -- V1: lookup name by ID
   FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2;

   -- V2: build name from parts
   FUNCTION student_name(p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;

   -- V1: seats remaining by course id
   FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER;

   -- V2: seats remaining by course code (delegates to V1)
   FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER;

   -- format number as 'RWF 1,500,000'
   FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

   -- ===================================
   -- PUBLIC: letter_grade
   -- Returns the letter grade based on the score
   -- ===================================
   FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2 IS
   BEGIN
      IF p_score IS NULL THEN
         RETURN NULL;
      END IF;
      RETURN CASE
         WHEN p_score >= reg_constants_pkg.c_grade_a THEN 'A'
         WHEN p_score >= reg_constants_pkg.c_grade_b THEN 'B'
         WHEN p_score >= reg_constants_pkg.c_grade_c THEN 'C'
         WHEN p_score >= reg_constants_pkg.c_grade_d THEN 'D'
         ELSE 'F'
      END;
   END letter_grade;

   -- ===================================
   -- PUBLIC: round_score
   -- Rounds to nearest 0.5
   -- ===================================
   FUNCTION round_score(p_score NUMBER) RETURN NUMBER IS
   BEGIN
      IF p_score IS NULL THEN RETURN NULL; END IF;
      RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
             * reg_constants_pkg.c_round_step;
   END round_score;

   -- ===================================
   -- PUBLIC: student_name (Version 1)
   -- Find by ID
   -- ===================================
   FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2 IS
      v_name VARCHAR2(120);
   BEGIN
      SELECT INITCAP(first_name) || ' ' || INITCAP(last_name)
        INTO v_name
        FROM students
       WHERE student_id = p_student_id;
      RETURN v_name;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN 'Unknown student';
   END student_name;

   -- ===================================
   -- PUBLIC: student_name (Version 2)
   -- Build from two parts
   -- ===================================
   FUNCTION student_name(p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
   BEGIN
      RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
   END student_name;

   -- ===================================
   -- PUBLIC: seats_left (Version 1)
   -- Find by course ID
   -- ===================================
   FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER IS
      v_max   NUMBER;
      v_count NUMBER;
   BEGIN
      SELECT max_students INTO v_max
        FROM courses WHERE course_id = p_course_id;
      SELECT COUNT(*) INTO v_count
        FROM enrollments
       WHERE course_id = p_course_id
         AND status = reg_constants_pkg.c_status_active;
      RETURN v_max - v_count;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;   -- course does not exist
   END seats_left;

   -- ===================================
   -- PUBLIC: seats_left (Version 2)
   -- Find by course code (calls Version 1)
   -- ===================================
   FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER IS
      v_course_id NUMBER;
   BEGIN
      SELECT course_id INTO v_course_id
        FROM courses WHERE course_code = p_course_code;
      RETURN seats_left(v_course_id);   -- delegate to V1
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;
   END seats_left;

   -- ===================================
   -- PUBLIC: format_rwf
   -- Format as RWF 1,500,000
   -- ===================================
   FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2 IS
   BEGIN
      RETURN 'RWF ' || TO_CHAR(NVL(p_amount,0), 'FM999,999,999,990');
   END format_rwf;

END reg_util_pkg;
/
SELECT reg_util_pkg.letter_grade(87.3)         AS grade,
       reg_util_pkg.round_score(87.3)          AS rounded,
       reg_util_pkg.student_name(1001)         AS name_by_id,
       reg_util_pkg.student_name('john','doe') AS name_built,
       reg_util_pkg.seats_left(103)            AS seats_by_id,
       reg_util_pkg.seats_left('CS101')        AS seats_by_code,
       reg_util_pkg.format_rwf(1500000)        AS formatted
  FROM dual;
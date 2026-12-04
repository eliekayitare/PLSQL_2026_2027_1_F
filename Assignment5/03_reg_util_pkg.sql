-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared read-only helper functions (R5, R6, R3)
--           Safe to call from SQL: none of them change data.
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : Melissa Fred | ID: 20251SEN184
-- ===========================================
-- OVERLOADING NOTE (rewrite this in your own words):
-- Oracle chooses the version at compile time by comparing the number,
-- order and datatype of the arguments in the call with each declaration.
-- student_name(1001) matches the NUMBER version, student_name('Ann','Lee')
-- matches the two VARCHAR2 version. Two versions that both take one NUMBER
-- would have identical signatures, so Oracle could not tell them apart
-- (the call would be ambiguous, and the second declaration fails to compile).
-- Parameter names and return types are not part of the signature.
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg AS

  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2;
  FUNCTION round_score  (p_score NUMBER) RETURN NUMBER;

  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name VARCHAR2,
                         p_last_name  VARCHAR2) RETURN VARCHAR2;

  FUNCTION seats_left (p_course_id   NUMBER)   RETURN NUMBER;
  FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE reg_util_pkg

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  -- -----------------------------------------
  -- letter_grade
  -- Purpose : convert a score to a letter grade
  -- Param   : p_score - score 0..100 (NULL allowed)
  -- Rule    : R6; NULL score returns NULL
  -- -----------------------------------------
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score IS NULL                              THEN NULL
             WHEN p_score >= reg_constants_pkg.c_grade_a_min   THEN 'A'
             WHEN p_score >= reg_constants_pkg.c_grade_b_min   THEN 'B'
             WHEN p_score >= reg_constants_pkg.c_grade_c_min   THEN 'C'
             WHEN p_score >= reg_constants_pkg.c_grade_d_min   THEN 'D'
             ELSE 'F'
           END;
  END letter_grade;

  -- -----------------------------------------
  -- round_score
  -- Purpose : round a score to the nearest step (0.5)
  -- Param   : p_score - raw score
  -- Rule    : R5
  -- -----------------------------------------
  FUNCTION round_score (p_score NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
           * reg_constants_pkg.c_round_step;
  END round_score;

  -- -----------------------------------------
  -- student_name (version 1)
  -- Purpose : full name of a student from the table
  -- Param   : p_student_id
  -- Returns : 'First Last' or 'Unknown student'
  -- -----------------------------------------
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(200);
  BEGIN
    SELECT first_name || ' ' || last_name
    INTO   v_name
    FROM   students
    WHERE  student_id = p_student_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'Unknown student';
  END student_name;

  -- -----------------------------------------
  -- student_name (version 2)
  -- Purpose : build a clean name from two parts
  -- Params  : p_first_name, p_last_name
  -- Returns : trimmed, proper-case 'First Last'
  -- -----------------------------------------
  FUNCTION student_name (p_first_name VARCHAR2,
                         p_last_name  VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- -----------------------------------------
  -- seats_left (version 1)
  -- Purpose : free seats in a course
  -- Param   : p_course_id
  -- Rule    : R3; NULL if the course does not exist
  -- -----------------------------------------
  FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER IS
    v_max    courses.max_students%TYPE;
    v_active NUMBER;
  BEGIN
    SELECT max_students
    INTO   v_max
    FROM   courses
    WHERE  course_id = p_course_id;

    SELECT COUNT(*)
    INTO   v_active
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status    = reg_constants_pkg.c_enrollment_active;

    RETURN v_max - v_active;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- -----------------------------------------
  -- seats_left (version 2)
  -- Purpose : same as version 1, found by course code
  -- Param   : p_course_code (e.g. 'CS202')
  -- Rule    : R3; calls version 1, no repeated calculation
  -- -----------------------------------------
  FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id
    INTO   v_course_id
    FROM   courses
    WHERE  course_code = p_course_code;

    RETURN seats_left(v_course_id);   -- NUMBER argument: version 1
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- -----------------------------------------
  -- format_rwf
  -- Purpose : amount as text, e.g. 'RWF 1,500,000'
  -- Param   : p_amount
  -- -----------------------------------------
  FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE BODY reg_util_pkg
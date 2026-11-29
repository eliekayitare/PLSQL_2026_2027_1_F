-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, read-only helper functions (R5, R6)
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;
  FUNCTION round_score  (p_score IN NUMBER) RETURN NUMBER;

  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2;

  FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER;
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
SHOW ERRORS

-- ---------------------------------------------------------------
-- OVERLOADING EXPLANATION
-- Oracle chooses the version to run at compile time by comparing the
-- number, order and data types of the actual parameters with the
-- formal parameters of every routine with that name.
--   student_name(1001)             -> one NUMBER      -> version 1
--   student_name('Ann', 'Uwase')   -> two VARCHAR2    -> version 2
--   seats_left(103)                -> NUMBER          -> version 1
--   seats_left('CS202')            -> VARCHAR2        -> version 2
-- Two versions that both take ONE NUMBER parameter would have identical
-- signatures. Oracle could not tell them apart (the parameter NAME and the
-- RETURN type are not part of the signature), so the call would be
-- ambiguous and the package would fail to compile or to be called.
-- ---------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

  -- ---------------------------------------------------------------
  -- letter_grade
  -- Purpose : letter grade for a score; bounds come from reg_constants_pkg
  -- Params  : p_score IN NUMBER
  -- Returns : VARCHAR2 (A-F), NULL when p_score is NULL
  -- Rules   : R6
  -- ---------------------------------------------------------------
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score IS NULL                            THEN NULL
             WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
             WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
             WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
             WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
             ELSE 'F'
           END;
  END letter_grade;

  -- ---------------------------------------------------------------
  -- round_score
  -- Purpose : rounds a score to the nearest step (0.5)
  -- Params  : p_score IN NUMBER
  -- Returns : NUMBER, NULL when p_score is NULL
  -- Rules   : R5
  -- ---------------------------------------------------------------
  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
           * reg_constants_pkg.c_score_step;
  END round_score;

  -- ---------------------------------------------------------------
  -- student_name (version 2)
  -- Purpose : name built from two parts, trimmed, proper case
  -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
  -- Returns : VARCHAR2 (first and last name)
  -- Rules   : none (formatting only)
  -- ---------------------------------------------------------------
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- ---------------------------------------------------------------
  -- student_name (version 1)
  -- Purpose : name of a student by id; calls version 2 so formatting exists once
  -- Params  : p_student_id IN NUMBER
  -- Returns : VARCHAR2, 'Unknown student' if the id does not exist
  -- Rules   : none (read-only)
  -- ---------------------------------------------------------------
  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_first students.first_name%TYPE;
    v_last  students.last_name%TYPE;
  BEGIN
    SELECT first_name, last_name INTO v_first, v_last
    FROM   students
    WHERE  student_id = p_student_id;
    RETURN student_name(v_first, v_last);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'Unknown student';
  END student_name;

  -- ---------------------------------------------------------------
  -- seats_left (version 1)
  -- Purpose : max_students minus Active enrollments of the course
  -- Params  : p_course_id IN NUMBER
  -- Returns : NUMBER, NULL if the course does not exist
  -- Rules   : R3
  -- ---------------------------------------------------------------
  FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
    v_max   courses.max_students%TYPE;
    v_taken NUMBER;
  BEGIN
    SELECT max_students INTO v_max
    FROM   courses
    WHERE  course_id = p_course_id;

    SELECT COUNT(*) INTO v_taken
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status    = reg_constants_pkg.c_enroll_active;

    RETURN v_max - v_taken;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- ---------------------------------------------------------------
  -- seats_left (version 2)
  -- Purpose : finds the course by code, then calls version 1
  -- Params  : p_course_code IN VARCHAR2
  -- Returns : NUMBER, NULL if the course does not exist
  -- Rules   : R3
  -- ---------------------------------------------------------------
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_course_id
    FROM   courses
    WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));
    RETURN seats_left(v_course_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- ---------------------------------------------------------------
  -- format_rwf
  -- Purpose : formats an amount as text, e.g. 1500000 -> 'RWF 1,500,000'
  -- Params  : p_amount IN NUMBER
  -- Returns : VARCHAR2, NULL when p_amount is NULL
  -- Rules   : R10 (display of tuition)
  -- ---------------------------------------------------------------
  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS

SET LINESIZE 250
SET PAGESIZE 100
COLUMN enrollment_id  FORMAT 999
COLUMN name1          FORMAT A16
COLUMN name2          FORMAT A16
COLUMN course_code    FORMAT A10
COLUMN score          FORMAT 990.0
COLUMN rounded        FORMAT 990.0
COLUMN grade          FORMAT A5
COLUMN seats_by_id    FORMAT 999
COLUMN seats_by_code  FORMAT 999
COLUMN fee            FORMAT A14

SELECT e.enrollment_id,
       reg_util_pkg.student_name(s.student_id)               AS name1,
       reg_util_pkg.student_name(s.first_name, s.last_name)  AS name2,
       c.course_code,
       e.score,
       reg_util_pkg.round_score(e.score)                     AS rounded,
       reg_util_pkg.letter_grade(e.score)                    AS grade,
       reg_util_pkg.seats_left(c.course_id)                  AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)           AS fee
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  ROWNUM <= 10;

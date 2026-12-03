-- =====================================================================
-- PACKAGE: reg_util_pkg
-- Purpose: shared, read-only helper functions (grades, rounding, names,
--          seats, money formatting). Usable inside SELECT statements.
-- Public : letter_grade, round_score, student_name (2 versions),
--          seats_left (2 versions), format_rwf
-- Author : isingizwe hugue christopher ID: 28541
-- =====================================================================
CREATE OR REPLACE PACKAGE reg_util_pkg AS

  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;

  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER;

  -- Overloaded: by student id / by first and last name
  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2;

  -- Overloaded: by course id / by course code
  FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER;
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/

/* ---------------------------------------------------------------------
   HOW ORACLE CHOOSES AN OVERLOADED VERSION
   At compile time Oracle compares the actual parameters of the call with
   each version's signature: the NUMBER of parameters, their ORDER and
   their DATATYPE FAMILY.
     - student_name(1001)              -> 1 NUMBER      -> version 1
     - student_name('Ann','Uwase')     -> 2 VARCHAR2    -> version 2
     - seats_left(103)                 -> NUMBER        -> version 1
     - seats_left('CS202')             -> VARCHAR2      -> version 2
   Two versions that both take a single NUMBER would have the SAME
   signature, so Oracle could not tell which to run and the second
   declaration is rejected (PLS-00305 / ambiguous call). Differences in
   parameter NAMES or in the RETURN type alone are not enough.
   --------------------------------------------------------------------- */

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  ---------------------------------------------------------------------
  -- letter_grade
  -- Purpose : convert a score into a letter grade
  -- Params  : p_score (IN) score; NULL gives NULL
  -- Rules   : R6 (boundaries come from reg_constants_pkg)
  ---------------------------------------------------------------------
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score IS NULL                           THEN NULL
             WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
             WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
             WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
             WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
             ELSE 'F'
           END;
  END letter_grade;

  ---------------------------------------------------------------------
  -- round_score
  -- Purpose : round a score to the nearest rounding step (0.5)
  -- Params  : p_score (IN) score; NULL gives NULL
  -- Rules   : R5 (step comes from reg_constants_pkg)
  ---------------------------------------------------------------------
  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    IF p_score IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
           * reg_constants_pkg.c_score_step;
  END round_score;

  ---------------------------------------------------------------------
  -- student_name (version 2: from first and last name)
  -- Purpose : trimmed, proper-case full name
  -- Params  : p_first_name, p_last_name (IN)
  ---------------------------------------------------------------------
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(TRIM(p_first_name) || ' ' || TRIM(p_last_name)));
  END student_name;

  ---------------------------------------------------------------------
  -- student_name (version 1: from student id)
  -- Purpose : full name of a student, or 'Unknown student'
  -- Params  : p_student_id (IN)
  -- Note    : reuses version 2 so the name format exists only once
  ---------------------------------------------------------------------
  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_first students.first_name%TYPE;
    v_last  students.last_name%TYPE;
  BEGIN
    SELECT first_name, last_name
    INTO   v_first, v_last
    FROM   students
    WHERE  student_id = p_student_id;

    RETURN student_name(v_first, v_last);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'Unknown student';
  END student_name;

  ---------------------------------------------------------------------
  -- seats_left (version 1: by course id)
  -- Purpose : max_students minus Active enrollments
  -- Params  : p_course_id (IN); NULL result if the course does not exist
  -- Rules   : R3 (status value comes from reg_constants_pkg)
  ---------------------------------------------------------------------
  FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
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

  ---------------------------------------------------------------------
  -- seats_left (version 2: by course code)
  -- Purpose : same as version 1, found by course code
  -- Params  : p_course_code (IN); NULL result if the code does not exist
  -- Note    : calls version 1, the calculation is not repeated
  ---------------------------------------------------------------------
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id
    INTO   v_course_id
    FROM   courses
    WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));

    RETURN seats_left(v_course_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  ---------------------------------------------------------------------
  -- format_rwf
  -- Purpose : amount as text, e.g. 'RWF 1,500,000'
  -- Params  : p_amount (IN); NULL gives NULL
  ---------------------------------------------------------------------
  FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN 'RWF ' || TO_CHAR(ROUND(p_amount), 'FM999,999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/

SHOW ERRORS PACKAGE reg_util_pkg
SHOW ERRORS PACKAGE BODY reg_util_pkg


-- Verification 1: both parts are VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_UTIL_PKG'
ORDER  BY object_type;

-- Verification 2: ONE query calling every function on real rows
-- (150000 is typed here only because this is a test query, not package code)
SELECT e.enrollment_id,
       e.score,
       reg_util_pkg.round_score(e.score)                    AS rounded,
       reg_util_pkg.letter_grade(e.score)                   AS grade,
       reg_util_pkg.student_name(s.student_id)              AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
       reg_util_pkg.seats_left(c.course_id)                 AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)               AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)          AS course_fee
FROM   enrollments e
       JOIN students s ON s.student_id = e.student_id
       JOIN courses  c ON c.course_id  = e.course_id
WHERE  e.student_id BETWEEN 1001 AND 1005
ORDER  BY e.enrollment_id;

-- Verification 3: edge cases
SELECT reg_util_pkg.student_name(99999)                     AS unknown_student,
       reg_util_pkg.student_name('  aNNE ', ' mUGISHA ')    AS proper_case,
       reg_util_pkg.seats_left(99999)                       AS no_such_course,
       reg_util_pkg.seats_left('XX999')                     AS no_such_code,
       reg_util_pkg.round_score(87.3)                       AS round_87_3,
       reg_util_pkg.letter_grade(NULL)                      AS null_grade,
       reg_util_pkg.format_rwf(1500000)                     AS formatted
FROM   dual;
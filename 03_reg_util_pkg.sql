-- ===========================================
-- PACKAGE : reg_util_pkg   Phase 2
-- Purpose : shared, read-only helper functions (usable inside SELECT)
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : [uwase cathy] | ID: [29078]
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED


CREATE OR REPLACE PACKAGE reg_util_pkg IS
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;

  FUNCTION round_score  (p_score IN NUMBER) RETURN NUMBER;

  -- Overloaded: by student id ...
  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
  -- ... or by the two name parts
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2;

  -- Overloaded: by course id ...
  FUNCTION seats_left   (p_course_id   IN NUMBER)   RETURN NUMBER;
  -- ... or by course code
  FUNCTION seats_left   (p_course_code IN VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf   (p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
SHOW ERRORS

-- HOW ORACLE CHOOSES BETWEEN OVERLOADED VERSIONS
-- Oracle decides at COMPILE time by comparing the actual arguments of the call
-- with every version of the name: the NUMBER of arguments, their ORDER and the
-- DATA-TYPE FAMILY of each one (number, character, date ...).
--   student_name(1001)               -> one NUMBER           -> version 1 (by id)
--   student_name('Alice','Johnson')  -> two VARCHAR2 values  -> version 2 (by parts)
--   seats_left(103)                  -> a NUMBER             -> version 1 (by id)
--   seats_left('CS202')              -> a VARCHAR2           -> version 2 (by code)
-- Two versions that both take a SINGLE NUMBER would not work: the call
-- seats_left(103) would match both of them equally well, and Oracle raises
-- PLS-00307 (too many declarations match this call). Parameter NAMES are not
-- part of the signature, so p_course_id versus p_student_id would not help;
-- the versions must differ in number, order or type family of parameters.

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

  -- -----------------------------------------------------------------
  -- letter_grade : letter grade of a score (R6). NULL score -> NULL.
  -- Parameters   : p_score (IN NUMBER)
  -- Rules        : R6 (boundaries come from reg_constants_pkg)
  -- -----------------------------------------------------------------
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

  -- -----------------------------------------------------------------
  -- round_score : rounds a score to the nearest rounding step (0.5).
  -- Parameters  : p_score (IN NUMBER)
  -- Rules       : R5
  -- -----------------------------------------------------------------
  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    IF p_score IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
           * reg_constants_pkg.c_round_step;
  END round_score;

  -- -----------------------------------------------------------------
  -- student_name (version 1) : full name found by student id.
  -- Parameters : p_student_id (IN NUMBER)
  -- Returns    : 'First Last' or 'Unknown student'
  -- -----------------------------------------------------------------
  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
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

  -- -----------------------------------------------------------------
  -- student_name (version 2) : name built from two parts, trimmed and in
  --                            proper case. Does not touch the database.
  -- Parameters : p_first_name, p_last_name (IN VARCHAR2)
  -- -----------------------------------------------------------------
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name)));
  END student_name;

  -- -----------------------------------------------------------------
  -- seats_left (version 1) : max_students minus Active enrollments.
  -- Parameters : p_course_id (IN NUMBER)
  -- Returns    : free seats, or NULL when the course does not exist
  -- Rules      : R3
  -- -----------------------------------------------------------------
  FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER IS
    v_max    courses.max_students%TYPE;
    v_active NUMBER;
  BEGIN
    SELECT max_students INTO v_max
    FROM   courses
    WHERE  course_id = p_course_id;

    SELECT COUNT(*) INTO v_active
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status    = reg_constants_pkg.c_enrollment_active;

    RETURN v_max - v_active;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;                 -- the course does not exist
  END seats_left;

  -- -----------------------------------------------------------------
  -- seats_left (version 2) : same answer, found by course code.
  -- It only finds the course id and then CALLS version 1, so the seat
  -- calculation exists in one place.
  -- Parameters : p_course_code (IN VARCHAR2), e.g. 'CS202'
  -- -----------------------------------------------------------------
  FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_course_id
    FROM   courses
    WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));

    RETURN seats_left(v_course_id);   -- NUMBER argument -> version 1
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- -----------------------------------------------------------------
  -- format_rwf : amount as text, e.g. 'RWF 1,500,000'.
  -- Parameters : p_amount (IN NUMBER)
  -- -----------------------------------------------------------------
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

PROMPT --- Proof: every function used inside ONE SELECT on real rows ---
SELECT e.enrollment_id,
       reg_util_pkg.student_name(s.student_id)               AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name)  AS name_by_parts,
       c.course_code,
       e.score,
       reg_util_pkg.round_score(e.score)                     AS rounded_score,
       reg_util_pkg.letter_grade(e.score)                    AS letter,
       reg_util_pkg.seats_left(c.course_id)                  AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                AS seats_by_code,
       reg_util_pkg.format_rwf(d.budget)                     AS dept_budget
FROM   enrollments e
       JOIN students    s ON s.student_id      = e.student_id
       JOIN courses     c ON c.course_id       = e.course_id
       JOIN departments d ON d.department_name = c.department
WHERE  s.student_id BETWEEN 1001 AND 1005
ORDER  BY e.enrollment_id;

-- Edge cases (unknown student, NULL score, unknown course, unknown code)
SELECT reg_util_pkg.student_name(9999)         AS unknown_student,
       reg_util_pkg.letter_grade(NULL)         AS null_grade,
       reg_util_pkg.seats_left(9999)           AS unknown_course_id,
       reg_util_pkg.seats_left('XX999')        AS unknown_course_code,
       reg_util_pkg.student_name('  aLICE ', ' joHNSON') AS proper_case
FROM   dual;


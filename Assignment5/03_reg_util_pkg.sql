-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared helper functions (no DML, usable in SELECT)
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Rules   : R5, R6, R3 (seats), constants from reg_constants_pkg
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

   -- R6: letter grade from a score; NULL in -> NULL out
   FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2;

   -- R5: round to nearest 0.5
   FUNCTION round_score(p_score NUMBER) RETURN NUMBER;

   -- Version 1: name looked up by student ID
   FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2;

   -- Version 2: name built from two parts
   FUNCTION student_name(p_first_name VARCHAR2,
                         p_last_name  VARCHAR2) RETURN VARCHAR2;

   -- Version 1: seats left by course ID
   FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER;

   -- Version 2: seats left by course code (calls version 1)
   FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER;

   -- Amount as text, e.g. 'RWF 1,500,000'
   FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE reg_util_pkg

-- OVERLOADING (explain in your own words, based on these points):
-- * Oracle chooses the version at compile time from the number,
--   order and DATATYPE FAMILY of the actual arguments.
-- * student_name(1001) -> one NUMBER -> version 1;
--   student_name('john','doe') -> two VARCHAR2 -> version 2.
-- * seats_left(103) -> NUMBER -> version 1;
--   seats_left('CS202') -> VARCHAR2 -> version 2.
-- * Two versions that both take ONE NUMBER would have identical
--   signatures: the call student_name(1001) could match both, so
--   Oracle cannot choose and the package would not compile/call.
--   Parameter NAMES and the RETURN type are not part of the signature.

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

   -- -----------------------------------------
   -- letter_grade
   -- Purpose : convert a score to a letter grade
   -- Params  : p_score (IN) - score 0-100, may be NULL
   -- Rules   : R6 (boundaries from reg_constants_pkg)
   -- -----------------------------------------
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

   -- -----------------------------------------
   -- round_score
   -- Purpose : round a score to the nearest step (0.5)
   -- Params  : p_score (IN) - raw score, may be NULL
   -- Rules   : R5 (step from reg_constants_pkg)
   -- -----------------------------------------
   FUNCTION round_score(p_score NUMBER) RETURN NUMBER IS
   BEGIN
      IF p_score IS NULL THEN
         RETURN NULL;
      END IF;
      RETURN ROUND(p_score / reg_constants_pkg.c_round_step)
             * reg_constants_pkg.c_round_step;
   END round_score;

   -- -----------------------------------------
   -- student_name (version 1)
   -- Purpose : full name of a student found by ID
   -- Params  : p_student_id (IN)
   -- Returns : 'First Last' or 'Unknown student'
   -- -----------------------------------------
   FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2 IS
      v_name VARCHAR2(120);
   BEGIN
      SELECT first_name || ' ' || last_name
        INTO v_name
        FROM students
       WHERE student_id = p_student_id;
      RETURN v_name;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN 'Unknown student';
   END student_name;

   -- -----------------------------------------
   -- student_name (version 2)
   -- Purpose : build a trimmed, proper-case name from two parts
   -- Params  : p_first_name, p_last_name (IN)
   -- -----------------------------------------
   FUNCTION student_name(p_first_name VARCHAR2,
                         p_last_name  VARCHAR2) RETURN VARCHAR2 IS
   BEGIN
      RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' ||
                  INITCAP(TRIM(p_last_name)));
   END student_name;

   -- -----------------------------------------
   -- seats_left (version 1)
   -- Purpose : free seats in a course
   -- Params  : p_course_id (IN)
   -- Returns : max_students - Active enrollments; NULL if no course
   -- Rules   : R3 (status from reg_constants_pkg)
   -- -----------------------------------------
   FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER IS
      v_max   NUMBER;
      v_count NUMBER;
   BEGIN
      SELECT max_students INTO v_max
        FROM courses
       WHERE course_id = p_course_id;

      SELECT COUNT(*) INTO v_count
        FROM enrollments
       WHERE course_id = p_course_id
         AND status    = reg_constants_pkg.c_status_active;

      RETURN v_max - v_count;
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;
   END seats_left;

   -- -----------------------------------------
   -- seats_left (version 2)
   -- Purpose : free seats found by course code
   -- Params  : p_course_code (IN)
   -- Notes   : calls version 1, no repeated calculation
   -- -----------------------------------------
   FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER IS
      v_course_id NUMBER;
   BEGIN
      SELECT course_id INTO v_course_id
        FROM courses
       WHERE course_code = p_course_code;
      RETURN seats_left(v_course_id);
   EXCEPTION
      WHEN NO_DATA_FOUND THEN
         RETURN NULL;
   END seats_left;

   -- -----------------------------------------
   -- format_rwf
   -- Purpose : format an amount as 'RWF 1,500,000'
   -- Params  : p_amount (IN)
   -- -----------------------------------------
   FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2 IS
   BEGIN
      RETURN 'RWF ' || TO_CHAR(NVL(p_amount, 0), 'FM999,999,999,990');
   END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE BODY reg_util_pkg

-- Proof: every function called inside one SELECT on real rows
PROMPT ===== reg_util_pkg IN A SELECT (real rows) =====
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)                 AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name)    AS name_built,
       c.course_code,
       reg_util_pkg.seats_left(c.course_id)                    AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                  AS seats_by_code,
       e.score,
       reg_util_pkg.round_score(e.score)                       AS rounded,
       reg_util_pkg.letter_grade(e.score)                      AS grade,
       reg_util_pkg.format_rwf(c.credits * 150000)             AS course_fee
  FROM enrollments e
  JOIN students s ON s.student_id = e.student_id
  JOIN courses  c ON c.course_id  = e.course_id
 WHERE s.student_id BETWEEN 1001 AND 1005
 ORDER BY s.student_id, c.course_code;
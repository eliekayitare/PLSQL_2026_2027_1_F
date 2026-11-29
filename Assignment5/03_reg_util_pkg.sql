-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, read-only helper functions (usable in SELECT)
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  :Uwera Justine | ID:28866
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2;
  FUNCTION round_score  (p_score NUMBER) RETURN NUMBER;
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;
  FUNCTION seats_left   (p_course_id NUMBER) RETURN NUMBER;
  FUNCTION seats_left   (p_course_code VARCHAR2) RETURN NUMBER;
  FUNCTION format_rwf   (p_amount NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
SHOW ERRORS

-- OVERLOADING NOTE:
-- Oracle chooses the version at compile time by matching the number, order and
-- DATATYPE FAMILY of the actual parameters with the declared formal parameters.
-- student_name(1001) matches (NUMBER); student_name('Ann','Lee') matches
-- (VARCHAR2, VARCHAR2); seats_left(103) matches NUMBER, seats_left('CS202')
-- matches VARCHAR2. Two versions that both take ONE NUMBER parameter would be
-- indistinguishable (same signature): the call seats_left(103) would be
-- ambiguous, so Oracle raises PLS-00307 (too many declarations) at the call.
-- Parameter NAMES or the return type alone cannot tell overloads apart.

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

  -- letter_grade: purpose R6 mapping; param p_score; rule R6; NULL -> NULL
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score IS NULL                          THEN NULL
             WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
             WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
             WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
             WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
             ELSE 'F'
           END;
  END letter_grade;

  -- round_score: purpose round to nearest step (0.5); rule R5
  FUNCTION round_score (p_score NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step) * reg_constants_pkg.c_score_step;
  END round_score;

  -- student_name v1: name by id, 'Unknown student' if missing
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(200);
  BEGIN
    SELECT first_name || ' ' || last_name INTO v_name
    FROM   students WHERE student_id = p_student_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
  END student_name;

  -- student_name v2: build the name from two parts, trimmed, proper case
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- seats_left v1: max_students - Active enrollments; NULL if no such course
  FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER IS
    v_seats NUMBER;
  BEGIN
    SELECT c.max_students -
           (SELECT COUNT(*) FROM enrollments e
             WHERE e.course_id = c.course_id
               AND e.status = reg_constants_pkg.c_enr_active)
    INTO   v_seats
    FROM   courses c
    WHERE  c.course_id = p_course_id;
    RETURN v_seats;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- seats_left v2: finds the course id by code and CALLS version 1
  FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER IS
    v_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_id FROM courses WHERE course_code = p_course_code;
    RETURN seats_left(v_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- format_rwf: 1500000 -> 'RWF 1,500,000'
  FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'RWF ' || TO_CHAR(NVL(p_amount, 0), 'FM999,999,999,990');
  END format_rwf;

END reg_util_pkg;

SHOW ERRORS

-- Proof that every function works inside SELECT
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)                 AS name_v1,
       reg_util_pkg.student_name('  ' || LOWER(s.first_name), UPPER(s.last_name)) AS name_v2,
       e.score,
       reg_util_pkg.round_score(e.score)                       AS rounded,
       reg_util_pkg.letter_grade(e.score)                      AS grade,
       reg_util_pkg.seats_left(c.course_id)                    AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                  AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)             AS amount
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
JOIN   courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1005;

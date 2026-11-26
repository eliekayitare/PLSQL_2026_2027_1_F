-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, side-effect-free helper functions (R5, R6)
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : [Your Name] | ID: [Your ID]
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
--- body reg_util_pkg__
CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS
  -- letter_grade
  -- Purpose: convert a score to a letter grade
  -- Params : p_score (IN) score 0-100, may be NULL
  -- Rule   : R6; returns NULL for a NULL score
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score IS NULL THEN NULL
             WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
             WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
             WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
             WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
             ELSE 'F'
           END;
  END letter_grade;

  -- round_score
  -- Purpose: round a score to the nearest step (0.5)
  -- Params : p_score (IN)
  -- Rule   : R5
  FUNCTION round_score (p_score NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
           * reg_constants_pkg.c_score_step;
  END round_score;

  -- student_name (version 1)
  -- Purpose: full name of a student found by ID
  -- Params : p_student_id (IN)
  -- Returns: 'Unknown student' if not found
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

  -- student_name (version 2)
  -- Purpose: build a name from two parts, trimmed, proper case
  -- Params : p_first_name, p_last_name (IN)
  FUNCTION student_name (p_first_name VARCHAR2,
                         p_last_name  VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- seats_left (version 1)
  -- Purpose: max_students minus Active enrollments
  -- Params : p_course_id (IN)
  -- Returns: NULL if the course does not exist
  -- Rule   : R3
  FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER IS
    v_max    courses.max_students%TYPE;
    v_active NUMBER;
  BEGIN
    SELECT max_students INTO v_max
    FROM   courses
    WHERE  course_id = p_course_id;

    SELECT COUNT(*) INTO v_active
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status = reg_constants_pkg.c_enroll_active;

    RETURN v_max - v_active;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- seats_left (version 2)
  -- Purpose: same as version 1, found by course code
  -- Params : p_course_code (IN)
  -- Note   : calls version 1, no repeated calculation
  FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER IS
    v_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_id
    FROM   courses
    WHERE  course_code = p_course_code;

    RETURN seats_left(v_id);   -- v_id is a NUMBER, so version 1 is chosen
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- format_rwf
  -- Purpose: format an amount as text, e.g. 'RWF 1,500,000'
  -- Params : p_amount (IN)
  FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999');
  END format_rwf;

END reg_util_pkg;
/
SELECT
    OBJECT_NAME,
    OBJECT_TYPE,
    STATUS
FROM USER_OBJECTS
WHERE OBJECT_NAME = 'REG_UTIL_PKG'
ORDER BY OBJECT_TYPE;
--- Proof query----
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)               AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name)  AS name_by_parts,
       reg_util_pkg.letter_grade(e.score)                    AS grade,
       reg_util_pkg.round_score(e.score)                     AS rounded,
       reg_util_pkg.seats_left(e.course_id)                  AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)           AS fee
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
JOIN   courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
ORDER BY s.student_id;
--test individual function---
SELECT reg_util_pkg.letter_grade(NULL)    FROM dual;  -- NULL
SELECT reg_util_pkg.letter_grade(89.5)    FROM dual;  -- B
SELECT reg_util_pkg.round_score(87.3)     FROM dual;  -- 87.5
SELECT reg_util_pkg.student_name(999999)  FROM dual;  -- Unknown student
SELECT reg_util_pkg.seats_left(999999)    FROM dual;  -- NULL
SELECT reg_util_pkg.seats_left('XX999')   FROM dual;  -- NULL
SELECT reg_util_pkg.format_rwf(1500000)   FROM dual;  -- RWF 1,500,000
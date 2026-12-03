-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, read-only helper functions (usable inside SELECT)
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : Ingabire Alicia| ID: 20251SEN126
-- ===========================================

-- ===========================================
-- OVERLOADING: HOW ORACLE KNOWS WHICH VERSION TO RUN
-- Overloading means two or more functions share one name inside a package
-- but have different parameter lists: student_name and seats_left each
-- have two versions.
-- When a call is compiled, Oracle compares the arguments of the call with
-- every declared version. It looks at:
--   1. the number of arguments,
--   2. the datatype family of each argument (NUMBER, VARCHAR2, DATE ...),
--   3. the order of the arguments.
-- Examples:
--   student_name(1001)             -> 1 NUMBER argument    -> version 1 (by id)
--   student_name('john', 'doe')    -> 2 VARCHAR2 arguments -> version 2 (by parts)
--   seats_left(103)                -> NUMBER               -> version 1 (by course id)
--   seats_left('CS202')            -> VARCHAR2             -> version 2 (by course code)
-- This choice is made at compile time, before the code runs.
-- WHY TWO VERSIONS WITH ONE NUMBER PARAMETER WOULD NOT WORK:
-- seats_left(p_course_id NUMBER) and another seats_left(p_x NUMBER) have the
-- same signature. A call such as seats_left(103) could match both, so Oracle
-- cannot choose. Parameter names and the RETURN type are NOT used to tell
-- versions apart, so such a second declaration is rejected as ambiguous.
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg AS
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2;
  FUNCTION round_score  (p_score NUMBER) RETURN NUMBER;

  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;

  FUNCTION seats_left   (p_course_id NUMBER)     RETURN NUMBER;
  FUNCTION seats_left   (p_course_code VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf   (p_amount NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  -- ---------------------------------------------------------
  -- letter_grade | Purpose: score -> letter | Param: p_score | Rule: R6
  -- ---------------------------------------------------------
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

  -- ---------------------------------------------------------
  -- round_score | Purpose: round to nearest 0.5 | Param: p_score | Rule: R5
  -- ---------------------------------------------------------
  FUNCTION round_score (p_score NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
           * reg_constants_pkg.c_score_step;
  END round_score;

  -- ---------------------------------------------------------
  -- student_name (v1) | Purpose: name from student id | Param: p_student_id
  -- ---------------------------------------------------------
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(101);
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

  -- ---------------------------------------------------------
  -- student_name (v2) | Purpose: build name from parts | Params: first, last
  -- ---------------------------------------------------------
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;

  -- ---------------------------------------------------------
  -- seats_left (v1) | Purpose: max_students - Active enrollments
  -- Param: p_course_id | Rule: R3 | NULL if course does not exist
  -- ---------------------------------------------------------
  FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER IS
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

  -- ---------------------------------------------------------
  -- seats_left (v2) | Purpose: same, found by course code
  -- Param: p_course_code | Calls version 1 (no repeated calculation)
  -- ---------------------------------------------------------
  FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_course_id
    FROM   courses
    WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));

    RETURN seats_left(v_course_id);   -- v_course_id is NUMBER -> version 1
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- ---------------------------------------------------------
  -- format_rwf | Purpose: 1500000 -> 'RWF 1,500,000' | Param: p_amount
  -- ---------------------------------------------------------
  FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,990');
  END format_rwf;

END reg_util_pkg;
/

SHOW ERRORS PACKAGE BODY reg_util_pkg

-- Proof that every function works inside a SELECT, on real rows
SELECT e.enrollment_id,
       reg_util_pkg.student_name(e.student_id)                 AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name)    AS name_by_parts,
       e.score,
       reg_util_pkg.round_score(e.score)                       AS rounded,
       reg_util_pkg.letter_grade(e.score)                      AS grade,
       reg_util_pkg.seats_left(e.course_id)                    AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                  AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)             AS tuition_text
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  ROWNUM <= 10;
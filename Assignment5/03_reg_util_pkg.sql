SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================================
-- PACKAGE : reg_util_pkg
-- Purpose : small read-only helpers shared by the other packages
-- Public  : letter_grade (1), round_score (1), student_name (2
--           overloads), seats_left (2 overloads), format_rwf (1)
-- Private : none - every routine is useful to more than one
--           package, and none of them changes data
-- Rules   : R3, R5, R6 (all fixed values come from reg_constants_pkg)
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================================

-- How overloading works here: Oracle picks the version whose
-- parameter list matches the call. student_name(1010) has one
-- NUMBER argument, so it runs the ID version; student_name('John',
-- 'Doe') has two VARCHAR2 arguments, so it runs the name-parts
-- version. seats_left(103) and seats_left('CS202') are chosen in
-- the same way. Two versions that both took one NUMBER parameter
-- could not work: at a call such as seats_left(103) Oracle would
-- have two equally good candidates and no way to tell them apart,
-- so the specification itself would be rejected as ambiguous.
CREATE OR REPLACE PACKAGE reg_util_pkg AS

  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;

  FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;

  FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;

  FUNCTION student_name(p_first_name IN VARCHAR2,
                        p_last_name  IN VARCHAR2) RETURN VARCHAR2;

  FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;

  FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;

  FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  -- =========================================================
  -- FUNCTION: letter_grade
  -- Purpose : convert a score into its letter grade
  -- Params  : p_score IN NUMBER - the score to classify
  -- Returns : c_letter_a .. c_letter_f, NULL when score is NULL
  -- Rules   : R6, boundaries read from reg_constants_pkg
  -- =========================================================
  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
             WHEN p_score IS NULL THEN NULL
             WHEN p_score >= reg_constants_pkg.c_grade_a THEN reg_constants_pkg.c_letter_a
             WHEN p_score >= reg_constants_pkg.c_grade_b THEN reg_constants_pkg.c_letter_b
             WHEN p_score >= reg_constants_pkg.c_grade_c THEN reg_constants_pkg.c_letter_c
             WHEN p_score >= reg_constants_pkg.c_grade_d THEN reg_constants_pkg.c_letter_d
             ELSE reg_constants_pkg.c_letter_f
           END;
  END letter_grade;

  -- =========================================================
  -- FUNCTION: round_score
  -- Purpose : round a score to the nearest allowed step
  -- Params  : p_score IN NUMBER - the raw score
  -- Returns : NUMBER rounded to c_round_step, NULL for NULL
  -- Rules   : R5
  -- =========================================================
  FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_round_step) *
           reg_constants_pkg.c_round_step;
  END round_score;

  -- =========================================================
  -- FUNCTION: student_name (version 1)
  -- Purpose : look up a student's first and last name
  -- Params  : p_student_id IN NUMBER - the student ID
  -- Returns : VARCHAR2, c_unknown_student when the ID is missing
  -- Rules   : none (read-only helper)
  -- =========================================================
  FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_name VARCHAR2(120);
  BEGIN
    SELECT first_name || ' ' || last_name
    INTO   v_name
    FROM   students
    WHERE  student_id = p_student_id;

    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN reg_constants_pkg.c_unknown_student;
  END student_name;

  -- =========================================================
  -- FUNCTION: student_name (version 2)
  -- Purpose : build the same name from two separate parts
  -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
  -- Returns : trimmed name in proper case
  -- Rules   : none (read-only helper)
  -- =========================================================
  FUNCTION student_name(p_first_name IN VARCHAR2,
                        p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' ||
                INITCAP(TRIM(p_last_name)));
  END student_name;

  -- =========================================================
  -- FUNCTION: seats_left (version 1)
  -- Purpose : count free seats in one course
  -- Params  : p_course_id IN NUMBER - the course ID
  -- Returns : max_students minus Active enrollments, NULL when
  --           the course does not exist
  -- Rules   : R3
  -- =========================================================
  FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
    v_seats NUMBER;
  BEGIN
    SELECT c.max_students - COUNT(e.enrollment_id)
    INTO   v_seats
    FROM   courses c
    LEFT   JOIN enrollments e
           ON  e.course_id = c.course_id
           AND e.status = reg_constants_pkg.c_enrollment_status_active
    WHERE  c.course_id = p_course_id
    GROUP  BY c.max_students;

    RETURN v_seats;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- =========================================================
  -- FUNCTION: seats_left (version 2)
  -- Purpose : count free seats when only the paper code is known
  -- Params  : p_course_code IN VARCHAR2 - e.g. 'CS202'
  -- Returns : the same value as version 1, NULL if no course has
  --           that code
  -- Rules   : R3; deliberately calls version 1 instead of
  --           repeating the calculation
  -- =========================================================
  FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id
    INTO   v_course_id
    FROM   courses
    WHERE  course_code = p_course_code;

    RETURN seats_left(v_course_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  -- =========================================================
  -- FUNCTION: format_rwf
  -- Purpose : display an amount as a Rwandan-franc text value
  -- Params  : p_amount IN NUMBER - the amount
  -- Returns : VARCHAR2, for example 'RWF 1,500,000'
  -- Rules   : R10 (label from reg_constants_pkg)
  -- =========================================================
  FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN reg_constants_pkg.c_rwf_label ||
           TO_CHAR(NVL(p_amount, reg_constants_pkg.c_zero),
                   'FM999G999G999G990');
  END format_rwf;

END reg_util_pkg;
/

-- One query that proves every public function can be called from
-- SQL. It reads real rows and performs no DML.
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id)            AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
       reg_util_pkg.letter_grade(e.score)                 AS letter,
       reg_util_pkg.round_score(e.score)                  AS rounded_score,
       reg_util_pkg.seats_left(c.course_id)               AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)             AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)        AS fee_text
FROM   students s
JOIN   enrollments e ON e.student_id = s.student_id
JOIN   courses c     ON c.course_id = e.course_id
WHERE  s.student_id = 1001
ORDER  BY c.course_code;

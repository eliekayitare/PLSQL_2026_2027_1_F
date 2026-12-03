-- ===========================================
-- PACKAGE : reg_util_pkg   (Phase 2)
-- Purpose : shared read-only helper functions used by registrar_pkg,
--           report_pkg and by plain SQL (none of them change data)
-- Public  : letter_grade, round_score, student_name (2 versions), seats_left (2 versions),format_rwf
-- Uses    : reg_constants_pkg
-- Author  : Rwigamba Irakoze Corban | 20251SEN254
-- ===========================================
-- Oracle picks the right version by looking at what you pass in:
-- how many values and what type they are. student_name(1001) gets one
-- number so it runs the ID version; student_name jean,MUGISHA gets
-- two texts so it runs the name version. The same goes for
-- seats_left(103) and seats_left('CS202'). Two versions that both take a
-- single NUMBER would not work: a call like seats_left(103) would match
-- both, so Oracle cannot choose and fails with PLS-00307.
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2;
FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER;
FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2;
FUNCTION student_name (p_first_name IN VARCHAR2,

p_last_name  IN VARCHAR2) RETURN VARCHAR2;

FUNCTION seats_left (p_course_id IN NUMBER) RETURN NUMBER;
FUNCTION seats_left (p_course_code IN VARCHAR2) RETURN NUMBER;
FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE reg_util_pkg

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

  -- -------------------------------------------
  -- letter_grade
  -- Purpose : letter grade for a score
  -- Params  : p_score IN - score 0..100
  -- Rules   : R6 (NULL for a NULL score)
  -- -------------------------------------------
  FUNCTION letter_grade (p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE
    WHEN p_score IS NULL   THEN NULL
    WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN reg_constants_pkg.c_grade_a
    WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN reg_constants_pkg.c_grade_b
     WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN reg_constants_pkg.c_grade_c
    WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN reg_constants_pkg.c_grade_d
    ELSE reg_constants_pkg.c_grade_f
 END;
  END letter_grade;

  -- -------------------------------------------
  -- round_score
  -- Purpose : round a score to the nearest step (0.5)
  -- Params  : p_score IN - raw score
  -- Rules   : R5 (87.3 -> 87.5)
  -- -------------------------------------------
  FUNCTION round_score (p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
    * reg_constants_pkg.c_score_step;
  END round_score;

  -- -------------------------------------------
  -- student_name (version 1)
  -- Purpose : full name of a student by ID
  -- Params  : p_student_id IN
  -- Rules   : 'Unknown student' when the ID does not exist
  -- -------------------------------------------
  FUNCTION student_name (p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_first students.first_name%TYPE;
    v_last  students.last_name%TYPE;
  BEGIN
    SELECT first_name, last_name
    INTO   v_first, v_last
    FROM   students
    WHERE  student_id = p_student_id;

    RETURN student_name(v_first, v_last);      -- reuse version 2
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'Unknown student';
  END student_name;

  -- -------------------------------------------
  -- student_name (version 2)
  -- Purpose : build a name from its two parts, trimmed, proper case
  -- Params  : p_first_name IN, p_last_name IN
  -- -------------------------------------------
  FUNCTION student_name (p_first_name IN VARCHAR2,
                         p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name)));
  END student_name;

  -- -------------------------------------------
  -- seats_left (version 1)
  -- Purpose : free seats in a course
  -- Params  : p_course_id IN
  -- Rules   : R3 (max_students - Active enrollments), NULL if no course
  -- -------------------------------------------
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

  -- -------------------------------------------
  -- seats_left (version 2)
  -- Purpose : free seats, course found by its code
  -- Params  : p_course_code IN (e.g. 'CS202')
  -- Rules   : R3, calls version 1 (no repeated calculation)
  -- -------------------------------------------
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

  -- -------------------------------------------
  -- format_rwf
  -- Purpose : money as text, e.g. 'RWF 1,500,000'
  -- Params  : p_amount IN
  -- -------------------------------------------
FUNCTION format_rwf (p_amount IN NUMBER) RETURN VARCHAR2 IS
 BEGIN
IF p_amount IS NULL THEN
RETURN NULL;
END IF;
RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,990');
END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE BODY reg_util_pkg

-- -------------------------------------------
-- Proof: every function called inside one SELECT on real rows
-- -------------------------------------------
SELECT e.enrollment_id,
e.score,
reg_util_pkg.round_score(e.score)                    AS rounded,
reg_util_pkg.letter_grade(e.score)                   AS grade,
reg_util_pkg.student_name(e.student_id)              AS name_v1,
reg_util_pkg.student_name(s.first_name, s.last_name) AS name_v2,
c.course_code,
reg_util_pkg.seats_left(c.course_id)                 AS seats_v1,
reg_util_pkg.seats_left(c.course_code)               AS seats_v2,
reg_util_pkg.format_rwf(c.credits * 150000)          AS course_fee
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
ORDER  BY e.enrollment_id
FETCH FIRST 10 ROWS ONLY;

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_UTIL_PKG';

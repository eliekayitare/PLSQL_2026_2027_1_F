-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared, read-only, SQL-callable helpers (R5, R6)
-- Public  : letter_grade, round_score, student_name (2 versions),
-- seats_left (2 versions), format_rwf
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS
  FUNCTION letter_grade (p_score NUMBER) RETURN VARCHAR2;
  FUNCTION round_score (p_score NUMBER) RETURN NUMBER;
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2;
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2;
  FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER;
  FUNCTION seats_left (p_course_code VARCHAR2) RETURN NUMBER;
  FUNCTION format_rwf (p_amount NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS
  -- letter_grade: R6. Param p_score. NULL in, NULL out.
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

  -- round_score: R5. Rounds to nearest step (0.5).
  FUNCTION round_score (p_score NUMBER) RETURN NUMBER IS
  BEGIN
  RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
  * reg_constants_pkg.c_score_step;
  END round_score;
  -- student_name v1: name by ID, 'Unknown student' if missing.
  FUNCTION student_name (p_student_id NUMBER) RETURN VARCHAR2 IS
  v_name VARCHAR2(200);
  BEGIN
    SELECT first_name || ' ' || last_name INTO v_name
    FROM   students WHERE student_id = p_student_id;
    RETURN v_name;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
  END student_name;
  -- student_name v2: name from parts, trimmed, proper case.
  FUNCTION student_name (p_first_name VARCHAR2, p_last_name VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
  RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
  END student_name;
  -- seats_left v1: R3. max_students - Active enrollments; NULL if no course.
  FUNCTION seats_left (p_course_id NUMBER) RETURN NUMBER IS
    v_max NUMBER;
    v_cnt NUMBER;
  BEGIN
    SELECT max_students INTO v_max FROM courses WHERE course_id = p_course_id;
    SELECT COUNT(*) INTO v_cnt FROM enrollments
    WHERE  course_id = p_course_id
    AND status = reg_constants_pkg.c_enroll_active;
    RETURN v_max - v_cnt;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END seats_left;

  -- seats_left v2: by course code; delegates to v1.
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
    IF p_amount IS NULL THEN RETURN NULL; END IF;
    RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999,990');
  END format_rwf;
END reg_util_pkg;
/

-- Proof that every function works inside one SELECT
-- Proof that every function works inside one SELECT
SELECT e.enrollment_id,reg_util_pkg.student_name(s.student_id) AS name_v1,
reg_util_pkg.student_name(s.first_name, s.last_name) AS name_v2,c.course_code,e.score,
reg_util_pkg.round_score(e.score) AS rounded,
reg_util_pkg.letter_grade(e.score) AS grade,
reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
reg_util_pkg.format_rwf(c.credits * 150000) AS course_fee
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE e.student_id BETWEEN 1001 AND 1003
ORDER BY e.enrollment_id;

-- 03_reg_util_pkg.sql
-- Phase 2: reg_util_pkg
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

/*
PACKAGE: reg_util_pkg
Purpose: Shared pure functions and overloading (R3, R5, R6, R9)
Public:  letter_grade, round_score, student_name (2 versions), seats_left (2 versions), format_rwf
Author:  UWAMARIYA HENRIETTE | ID: 29585
*/
CREATE OR REPLACE PACKAGE reg_util_pkg AS
  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
  FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;
  FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2;
  FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;
  FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;
  FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
SHOW ERRORS PACKAGE reg_util_pkg


CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

  /*
  Routine: letter_grade | Params: p_score IN NUMBER | Rules: R6
  Purpose: Maps numeric score to letter grade using constants
  */
  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_score IS NULL THEN
      RETURN NULL;
    ELSIF p_score >= reg_constants_pkg.c_grade_a_min THEN
      RETURN 'A';
    ELSIF p_score >= reg_constants_pkg.c_grade_b_min THEN
      RETURN 'B';
    ELSIF p_score >= reg_constants_pkg.c_grade_c_min THEN
      RETURN 'C';
    ELSIF p_score >= reg_constants_pkg.c_grade_d_min THEN
      RETURN 'D';
    ELSE
      RETURN 'F';
    END IF;
  END letter_grade;

  /*
  Routine: round_score | Params: p_score IN NUMBER | Rules: R5
  Purpose: Rounds a score to the nearest 0.5 (range check is done in record_score)
  */
  FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    IF p_score IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN ROUND(p_score / reg_constants_pkg.c_score_step) * reg_constants_pkg.c_score_step;
  END round_score;

  /*
  Routine: student_name (v1) | Params: p_student_id IN NUMBER | Rules: display only
  Purpose: Gets formatted student name by ID
  */
  FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_first students.first_name%TYPE;
    v_last  students.last_name%TYPE;
  BEGIN
    IF p_student_id IS NULL THEN
      RETURN 'Unknown student';
    END IF;
    SELECT first_name, last_name INTO v_first, v_last
      FROM students WHERE student_id = p_student_id;
    RETURN student_name(v_first, v_last);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN 'Unknown student';
  END student_name;

  /*
  Routine: student_name (v2) | Params: p_first_name IN VARCHAR2, p_last_name IN VARCHAR2 | Rules: display only
  Purpose: Formats trimmed proper-case name from parts
  */
  FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
    v_full VARCHAR2(200);
  BEGIN
    v_full := TRIM(INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name)));
    IF v_full IS NULL THEN
      RETURN 'Unknown student';
    END IF;
    RETURN v_full;
  END student_name;

  /*
  Routine: seats_left (v1) | Params: p_course_id IN NUMBER | Rules: R3
  Purpose: Computes open seats for a course ID (NULL if the course does not exist)
  */
  FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
    v_max_students courses.max_students%TYPE;
    v_active_cnt   NUMBER;
  BEGIN
    IF p_course_id IS NULL THEN
      RETURN NULL;
    END IF;
    SELECT max_students INTO v_max_students
      FROM courses WHERE course_id = p_course_id;
    SELECT COUNT(*) INTO v_active_cnt
      FROM enrollments
     WHERE course_id = p_course_id
       AND status    = reg_constants_pkg.c_enrollment_active;
    RETURN v_max_students - v_active_cnt;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  /*
  Routine: seats_left (v2) | Params: p_course_code IN VARCHAR2 | Rules: R3
  Purpose: Looks up the course ID by code and calls seats_left(NUMBER)
  */
  FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_course_id courses.course_id%TYPE;
  BEGIN
    IF p_course_code IS NULL THEN
      RETURN NULL;
    END IF;
    SELECT course_id INTO v_course_id
      FROM courses
     WHERE UPPER(TRIM(course_code)) = UPPER(TRIM(p_course_code));
    RETURN seats_left(v_course_id);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RETURN NULL;
  END seats_left;

  /*
  Routine: format_rwf | Params: p_amount IN NUMBER | Rules: R10 (display)
  Purpose: Formats an amount as text, e.g. RWF 1,500,000
  */
  FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    IF p_amount IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN 'RWF ' || TRIM(TO_CHAR(ROUND(p_amount), '999,999,999,999'));
  END format_rwf;

END reg_util_pkg;
/
SHOW ERRORS PACKAGE BODY reg_util_pkg

-- Status check: PACKAGE and PACKAGE BODY must both be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_UTIL_PKG'
ORDER BY object_type;

-- Single SELECT proving all functions work on real rows
SELECT
  e.enrollment_id,
  reg_util_pkg.student_name(e.student_id)                      AS student_by_id,
  reg_util_pkg.student_name(s.first_name, s.last_name)         AS student_by_parts,
  c.course_code,
  reg_util_pkg.seats_left(c.course_id)                         AS seats_by_id,
  reg_util_pkg.seats_left(c.course_code)                       AS seats_by_code,
  e.score                                                      AS raw_score,
  reg_util_pkg.round_score(e.score)                            AS rounded_score,
  reg_util_pkg.letter_grade(reg_util_pkg.round_score(e.score)) AS calc_grade,
  reg_util_pkg.format_rwf(c.credits * 150000)                  AS course_tuition
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c  ON c.course_id  = e.course_id
WHERE ROWNUM <= 5;

-- Edge cases and test P7
SELECT reg_util_pkg.seats_left(103)      AS seats_103_by_id,
       reg_util_pkg.seats_left('CS202')  AS seats_cs202_by_code,
       reg_util_pkg.seats_left(99999)    AS missing_course,
       reg_util_pkg.student_name(99999)  AS missing_student,
       reg_util_pkg.student_name('  jean ', ' MUKAMANA') AS name_v2,
       reg_util_pkg.round_score(87.3)    AS round_87_3,
       reg_util_pkg.letter_grade(NULL)   AS grade_null,
       reg_util_pkg.letter_grade(89.5)   AS grade_89_5,
       reg_util_pkg.format_rwf(1500000)  AS rwf_text
FROM   dual;
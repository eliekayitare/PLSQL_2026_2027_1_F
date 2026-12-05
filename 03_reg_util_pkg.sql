-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : read-only shared helpers (R3, R5, R6)
-- Public  : letter_grade, round_score, student_name (2), seats_left (2), format_rwf
-- Author  : Kenny Niyonshuti | ID: 29367
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS
  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
  FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;
  FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;
  FUNCTION student_name(p_first_name IN VARCHAR2,p_last_name IN VARCHAR2) RETURN VARCHAR2;
  FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;
  FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;
  FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/
CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS
  -- Purpose: convert score to letter; p_score IN; R6.
  FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE WHEN p_score IS NULL THEN NULL
      WHEN p_score >= reg_constants_pkg.c_grade_a THEN 'A'
      WHEN p_score >= reg_constants_pkg.c_grade_b THEN 'B'
      WHEN p_score >= reg_constants_pkg.c_grade_c THEN 'C'
      WHEN p_score >= reg_constants_pkg.c_grade_d THEN 'D' ELSE 'F' END;
  END;

  -- Purpose: round to required increment; p_score IN; R5.
  FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_score/reg_constants_pkg.c_score_step)*reg_constants_pkg.c_score_step;
  END;

  -- Purpose: look up student name; p_student_id IN; no data change.
  FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
    v_first students.first_name%TYPE; v_last students.last_name%TYPE;
  BEGIN
    SELECT first_name,last_name INTO v_first,v_last FROM students WHERE student_id=p_student_id;
    RETURN student_name(v_first,v_last);
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'Unknown student';
  END;

  -- Purpose: normalize two name parts; p_first_name/p_last_name IN; no data change.
  FUNCTION student_name(p_first_name IN VARCHAR2,p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN INITCAP(TRIM(p_first_name || ' ' || p_last_name));
  END;

  -- Purpose: available active seats by ID; p_course_id IN; R3.
  FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
    v_max courses.max_students%TYPE; v_used NUMBER;
  BEGIN
    SELECT max_students INTO v_max FROM courses WHERE course_id=p_course_id;
    SELECT COUNT(*) INTO v_used FROM enrollments
      WHERE course_id=p_course_id AND status=reg_constants_pkg.c_enrollment_active;
    RETURN v_max-v_used;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END;

  -- Purpose: available seats by code; p_course_code IN; R3.
  FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
    v_id courses.course_id%TYPE;
  BEGIN
    SELECT course_id INTO v_id FROM courses WHERE course_code=p_course_code;
    RETURN seats_left(v_id);
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END;

  -- Purpose: format an amount in RWF; p_amount IN; R10 display.
  FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'RWF ' || TO_CHAR(NVL(p_amount,0),'FM999G999G999G990','NLS_NUMERIC_CHARACTERS=''.,''');
  END;
END reg_util_pkg;
/
SHOW ERRORS PACKAGE BODY reg_util_pkg
-- Oracle selects overloads from argument count and datatype. Two one-NUMBER
-- overloads would have identical signatures and could not be distinguished.
SET LINESIZE 180
COLUMN name_by_id FORMAT A20
COLUMN name_by_parts FORMAT A20
COLUMN formatted_amount FORMAT A18
PROMPT === Read-only functions called from SQL ===
SELECT s.student_id,reg_util_pkg.student_name(s.student_id) AS name_by_id,
 reg_util_pkg.student_name(s.first_name,s.last_name) AS name_by_parts,
 c.course_code,reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
 reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
 reg_util_pkg.round_score(e.score) AS rounded_score,
 reg_util_pkg.letter_grade(e.score) AS letter,
 reg_util_pkg.format_rwf(e.score) AS formatted_amount
FROM enrollments e JOIN students s ON s.student_id=e.student_id
JOIN courses c ON c.course_id=e.course_id WHERE ROWNUM<=10;

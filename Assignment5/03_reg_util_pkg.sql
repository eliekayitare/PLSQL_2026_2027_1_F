--======================================
-- PACKAGE: reg_util_pkg
-- Purpose: functions for grades, rounding, names, seats, and RWF formatting (R3, R5, R6, R10)
-- Public : letter_grade, round_score, student_name, seats_left, format_rwf
-- Author : Tuyumvire Elissa  ID: 29736

CREATE OR REPLACE PACKAGE reg_util_pkg IS
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;

    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2;

    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;

    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    -- Overloading note: Oracle resolves overloaded functions using parameter count and data types
    -- (e.g., NUMBER vs VARCHAR2). Two versions taking a single NUMBER parameter fail with PLS-00307.

    -- Purpose: Map score to letter grade | Params: p_score | Rule: R6
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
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

    -- Purpose: Round score to nearest 0.5 | Params: p_score | Rule: R5
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
    END round_score;

    -- Purpose: Get formatted student name by ID | Params: p_student_id | Rule: Display helper
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first students.first_name%TYPE;
        v_last  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
          INTO v_first, v_last
          FROM students
         WHERE student_id = p_student_id;

        RETURN reg_util_pkg.student_name(v_first, v_last);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- Purpose: Trim and title-case first + last name | Params: p_first_name, p_last_name | Rule: Display helper
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name) || ' ' || TRIM(p_last_name));
    END student_name;

    -- Purpose: Remaining open seats by course_id | Params: p_course_id | Rule: R3
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
        v_max    courses.max_students%TYPE;
        v_active NUMBER := 0;
    BEGIN
        SELECT max_students
          INTO v_max
          FROM courses
         WHERE course_id = p_course_id;

        SELECT COUNT(*)
          INTO v_active
          FROM enrollments
         WHERE course_id = p_course_id
           AND status = reg_constants_pkg.c_status_active;

        RETURN v_max - v_active;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- Purpose: Remaining open seats by course_code | Params: p_course_code | Rule: R3
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
          INTO v_course_id
          FROM courses
         WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        RETURN reg_util_pkg.seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- Purpose: Format numeric amount as RWF string | Params: p_amount | Rule: R10
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN 'RWF ' || TO_CHAR(NVL(p_amount, 0), 'FM999,999,999,990');
    END format_rwf;

END reg_util_pkg;
/

-- Check compilation status (and print exact compiler error if any)
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_name = 'REG_UTIL_PKG';

SELECT line, position, text
  FROM user_errors
 WHERE name = 'REG_UTIL_PKG'
 ORDER BY sequence;

-- Proof: Call all 7 functions inside a single SQL SELECT on real rows
SELECT reg_util_pkg.student_name(s.student_id)              AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
       reg_util_pkg.seats_left(c.course_id)                 AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)               AS seats_by_code,
       reg_util_pkg.round_score(e.score)                    AS rounded_score,
       reg_util_pkg.letter_grade(e.score)                   AS grade,
       reg_util_pkg.format_rwf(c.credits * 150000)          AS fee_rwf
  FROM enrollments e
  JOIN students s ON e.student_id = s.student_id
  JOIN courses c  ON e.course_id = c.course_id
 WHERE ROWNUM <= 5;


 
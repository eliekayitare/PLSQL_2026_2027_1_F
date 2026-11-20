-- =============================================================================
-- File: 03_reg_util_pkg.sql
-- Phase 2: reg_util_pkg - Shared Functions and Overloading (INSY 8311 - Assignment 5)
-- PACKAGE: reg_util_pkg
-- Purpose: Pure, SQL-callable utility functions and overloaded lookups (R5, R6, R10)
-- Public : letter_grade, round_score, student_name (2 versions),
--          seats_left (2 versions), format_rwf
-- Author : INEZA ANGE PROMISE  ID: 29803
-- =============================================================================

SET SERVEROUTPUT ON;

CREATE OR REPLACE PACKAGE reg_util_pkg IS
    -- Returns letter grade per R6, or NULL if p_score is NULL
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;

    -- Rounds p_score to nearest 0.5 per R5
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;

    -- Overloaded student_name (Version 1: by student_id)
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;

    -- Overloaded student_name (Version 2: by first_name and last_name)
    FUNCTION student_name(p_first_name IN VARCHAR2,
                          p_last_name  IN VARCHAR2) RETURN VARCHAR2;

    -- Overloaded seats_left (Version 1: by course_id)
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;

    -- Overloaded seats_left (Version 2: by course_code; delegates to Version 1)
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;

    -- Formats a numeric amount as RWF currency text (e.g., 'RWF 1,500,000')
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    -- -------------------------------------------------------------------------
    -- Routine: letter_grade
    -- Purpose: Converts a numeric score into a letter grade (A, B, C, D, F)
    -- Params : p_score (IN NUMBER)
    -- Rules  : R6 (90+ A, 80-<90 B, 70-<80 C, 60-<70 D, <60 F; NULL -> NULL)
    -- -------------------------------------------------------------------------
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN CASE
            WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
            WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
            WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
            WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
            ELSE 'F'
        END;
    END letter_grade;

    -- -------------------------------------------------------------------------
    -- Routine: round_score
    -- Purpose: Rounds a raw score to the nearest 0.5 step
    -- Params : p_score (IN NUMBER)
    -- Rules  : R5 (nearest 0.5 using reg_constants_pkg.c_score_round_step)
    -- -------------------------------------------------------------------------
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(p_score / reg_constants_pkg.c_score_round_step)
               * reg_constants_pkg.c_score_round_step;
    END round_score;

    -- -------------------------------------------------------------------------
    -- Routine: student_name (Version 1 - by ID)
    -- Purpose: Fetches a student's formatted full name from STUDENTS by ID
    -- Params : p_student_id (IN NUMBER)
    -- Rules  : Returns 'Unknown student' if student_id does not exist
    -- -------------------------------------------------------------------------
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first_name students.first_name%TYPE;
        v_last_name  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
          INTO v_first_name, v_last_name
          FROM students
         WHERE student_id = p_student_id;

        RETURN student_name(v_first_name, v_last_name);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- -------------------------------------------------------------------------
    -- Routine: student_name (Version 2 - by first and last name)
    -- Purpose: Trims and converts first and last name into proper case
    -- Params : p_first_name (IN VARCHAR2), p_last_name (IN VARCHAR2)
    -- Rules  : Trimmed and formatted in proper case (INITCAP)
    -- -------------------------------------------------------------------------
    FUNCTION student_name(p_first_name IN VARCHAR2,
                          p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name) || ' ' || TRIM(p_last_name));
    END student_name;

    -- -------------------------------------------------------------------------
    -- Routine: seats_left (Version 1 - by course_id)
    -- Purpose: Calculates remaining seats in a course
    -- Params : p_course_id (IN NUMBER)
    -- Rules  : R3 (max_students minus Active enrollments; NULL if course missing)
    -- -------------------------------------------------------------------------
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
        v_max_students courses.max_students%TYPE;
        v_active_count NUMBER;
    BEGIN
        SELECT max_students
          INTO v_max_students
          FROM courses
         WHERE course_id = p_course_id;

        SELECT COUNT(*)
          INTO v_active_count
          FROM enrollments
         WHERE course_id = p_course_id
           AND status = reg_constants_pkg.c_status_active;

        RETURN v_max_students - v_active_count;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- -------------------------------------------------------------------------
    -- Routine: seats_left (Version 2 - by course_code)
    -- Purpose: Looks up course_id by course_code and delegates to seats_left(NUMBER)
    -- Params : p_course_code (IN VARCHAR2)
    -- Rules  : R3 (delegates to seats_left(p_course_id); NULL if course missing)
    -- -------------------------------------------------------------------------
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
          INTO v_course_id
          FROM courses
         WHERE UPPER(TRIM(course_code)) = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- -------------------------------------------------------------------------
    -- Routine: format_rwf
    -- Purpose: Formats an amount as RWF currency text (e.g., 'RWF 1,500,000')
    -- Params : p_amount (IN NUMBER)
    -- Rules  : R10 display formatting
    -- -------------------------------------------------------------------------
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN 'RWF 0';
        END IF;

        RETURN 'RWF ' || TRIM(TO_CHAR(ROUND(p_amount), '999,999,999,990'));
    END format_rwf;

END reg_util_pkg;
/

-- -----------------------------------------------------------------------------
-- Phase 2 Verification Queries
-- -----------------------------------------------------------------------------

-- 1. Confirm specification and body are VALID with zero compilation errors
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_name = 'REG_UTIL_PKG'
 ORDER BY object_type;

SELECT line,
       position,
       text
  FROM user_errors
 WHERE name = 'REG_UTIL_PKG'
 ORDER BY line, position;

-- 2. Single SQL query calling every public function on real rows
SELECT e.enrollment_id,
       reg_util_pkg.student_name(s.student_id)                 AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name)    AS name_by_parts,
       c.course_code,
       e.score                                                 AS raw_score,
       reg_util_pkg.round_score(e.score)                       AS rounded_score,
       reg_util_pkg.letter_grade(e.score)                      AS calc_grade,
       reg_util_pkg.seats_left(c.course_id)                    AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                  AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * reg_constants_pkg.c_tuition_per_credit) AS course_tuition
  FROM enrollments e
  JOIN students s ON e.student_id = s.student_id
  JOIN courses c  ON e.course_id = c.course_id
 WHERE e.enrollment_id <= 10
 ORDER BY e.enrollment_id;
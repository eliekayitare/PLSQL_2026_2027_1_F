-- ============================================================================
-- SCRIPT  : 03_reg_util_pkg.sql
-- PURPOSE : Phase 2 - Shared Utility Functions and Overloading
-- MODULE  : Registrar Module 2.0
-- ============================================================================
-- ============================================================================
-- PACKAGE : reg_util_pkg
-- Purpose : Provides pure, SQL-callable formatting, lookup, rounding, and
--           capacity helper functions using reg_constants_pkg.
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Rules   : R3, R5, R6, R9, R10
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

    -- Converts numeric score to letter grade (Rule R6); NULL if p_score is NULL
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;

    -- Rounds numeric score to nearest 0.5 step (Rule R5)
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;

    -- Overloaded Version 1: Returns 'First Last' by student_id, or 'Unknown student'
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;

    -- Overloaded Version 2: Trims and formats first and last name in proper case
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2;

    -- Overloaded Version 1: Computes available seats by course_id (Rule R3)
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;

    -- Overloaded Version 2: Computes available seats by course_code (calls Version 1)
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;

    -- Formats numeric amount as currency string, e.g. 'RWF 1,500,000' (Rule R10)
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    /*
    ---------------------------------------------------------------------------
    OVERLOADING RESOLUTION EXPLANATION (Phase 2 Requirement):
    1. How Oracle knows which version to run:
       Oracle's PL/SQL compiler resolves overloaded calls at compile time by
       comparing the actual arguments passed in the call against the formal
       parameter signatures (number of parameters, parameter order, and data
       type family).
       - For student_name: Passing 1 NUMBER argument matches Version 1;
         passing 2 VARCHAR2 arguments matches Version 2.
       - For seats_left: Passing a NUMBER matches Version 1 (p_course_id);
         passing a VARCHAR2 string matches Version 2 (p_course_code).
    2. Why two versions taking a single NUMBER parameter would NOT work:
       Parameter names (e.g., p_course_id vs. p_student_id) are ignored during
       positional overload resolution, and both share the exact same NUMBER
       data type family. If a caller invokes func(101) positionally, Oracle
       cannot distinguish which version is intended and raises compilation/runtime
       error PLS-00307: too many declarations of '...' match this call.
    ---------------------------------------------------------------------------
    */

    -- ========================================================================
    -- FUNCTION: letter_grade
    -- Purpose : Maps a numeric score to A, B, C, D, or F using reg_constants_pkg
    -- Params  : p_score IN NUMBER
    -- Rules   : R6
    -- ========================================================================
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

    -- ========================================================================
    -- FUNCTION: round_score
    -- Purpose : Rounds a score to the nearest rounding step (0.5)
    -- Params  : p_score IN NUMBER
    -- Rules   : R5
    -- ========================================================================
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
        v_factor NUMBER;
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        v_factor := 1 / reg_constants_pkg.c_score_round_step;
        RETURN ROUND(p_score * v_factor) / v_factor;
    END round_score;

    -- ========================================================================
    -- FUNCTION: student_name (Version 1 - by ID)
    -- Purpose : Fetches student full name from STUDENTS; delegates formatting
    --           to Version 2; returns 'Unknown student' if not found.
    -- Params  : p_student_id IN NUMBER
    -- ========================================================================
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first students.first_name%TYPE;
        v_last  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
        INTO v_first, v_last
        FROM students
        WHERE student_id = p_student_id;

        RETURN student_name(v_first, v_last);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- ========================================================================
    -- FUNCTION: student_name (Version 2 - by First & Last Name)
    -- Purpose : Trims whitespace and converts both name parts to proper case
    -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
    -- ========================================================================
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
    END student_name;

    -- ========================================================================
    -- FUNCTION: seats_left (Version 1 - by Course ID)
    -- Purpose : Returns max_students minus Active enrollments; NULL if missing
    -- Params  : p_course_id IN NUMBER
    -- Rules   : R3
    -- ========================================================================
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

    -- ========================================================================
    -- FUNCTION: seats_left (Version 2 - by Course Code)
    -- Purpose : Looks up course_id from course_code and delegates to Version 1
    -- Params  : p_course_code IN VARCHAR2
    -- Rules   : R3
    -- ========================================================================
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ========================================================================
    -- FUNCTION: format_rwf
    -- Purpose : Formats a numeric amount into 'RWF 1,500,000' text
    -- Params  : p_amount IN NUMBER
    -- Rules   : R10
    -- ========================================================================
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN 'RWF 0';
        END IF;

        RETURN 'RWF ' || TRIM(TO_CHAR(ROUND(p_amount), '999,999,999,990'));
    END format_rwf;

END reg_util_pkg;
/

-- ----------------------------------------------------------------------------
-- SQL VERIFICATION QUERY: Proves all 7 overloaded/shared functions work in SQL
-- ----------------------------------------------------------------------------
SELECT 
    e.enrollment_id,
    reg_util_pkg.student_name(e.student_id) AS name_by_id,
    reg_util_pkg.student_name('  alice ', ' johnson ') AS name_by_parts,
    c.course_code,
    reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
    reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
    e.score AS raw_score,
    reg_util_pkg.round_score(87.3) AS rounded_sample,
    reg_util_pkg.letter_grade(e.score) AS computed_grade,
    reg_util_pkg.format_rwf(1500000) AS formatted_sample
FROM enrollments e
JOIN courses c ON e.course_id = c.course_id
WHERE ROWNUM <= 8;
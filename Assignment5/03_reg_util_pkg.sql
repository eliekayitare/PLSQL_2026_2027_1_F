-- ============================================================
-- PACKAGE: reg_util_pkg
-- Purpose: Shared read-only utility functions and overloaded
--          helpers for the AUCA Registrar Module
-- Public : letter_grade, round_score,
--          student_name (2 overloaded versions),
--          seats_left (2 overloaded versions),
--          format_rwf
-- Rules  : R3, R5, R6, R9
-- Author : Mark Rwabuneza | ID: 28750
-- ============================================================

CREATE OR REPLACE PACKAGE reg_util_pkg AS

    -- Converts numeric score to letter grade (Rule R6)
    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2;

    -- Rounds score to the nearest rounding step (Rule R5)
    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER;

    -- Overloaded Version 1: Fetches full student name by student_id
    FUNCTION student_name(
        p_student_id IN students.student_id%TYPE
    ) RETURN VARCHAR2;

    -- Overloaded Version 2: Builds trimmed, proper-case full name from parts
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2;

    -- Overloaded Version 1: Calculates remaining seats by course_id (Rule R3)
    FUNCTION seats_left(
        p_course_id IN courses.course_id%TYPE
    ) RETURN NUMBER;

    -- Overloaded Version 2: Calculates remaining seats by course_code (Rule R3)
    FUNCTION seats_left(
        p_course_code IN courses.course_code%TYPE
    ) RETURN NUMBER;

    -- Formats a numeric amount as Rwandan Franc currency text
    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2;

END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    -- ============================================================
    -- FUNCTION: letter_grade
    -- Purpose : Maps a score to A-F using reg_constants_pkg bounds
    -- Params  : p_score IN NUMBER
    -- Rules   : R6
    -- ============================================================
    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2 IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        ELSIF p_score >= reg_constants_pkg.c_grade_a THEN
            RETURN 'A';
        ELSIF p_score >= reg_constants_pkg.c_grade_b THEN
            RETURN 'B';
        ELSIF p_score >= reg_constants_pkg.c_grade_c THEN
            RETURN 'C';
        ELSIF p_score >= reg_constants_pkg.c_grade_d THEN
            RETURN 'D';
        ELSE
            RETURN 'F';
        END IF;
    END letter_grade;

    -- ============================================================
    -- FUNCTION: round_score
    -- Purpose : Rounds a score to the nearest c_round_step (0.5)
    -- Params  : p_score IN NUMBER
    -- Rules   : R5
    -- ============================================================
    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
    END round_score;

    -- ============================================================
    -- FUNCTION: student_name (Version 1 - By ID)
    -- Purpose : Returns full name from STUDENTS or 'Unknown student'
    -- Params  : p_student_id IN students.student_id%TYPE
    -- Rules   : None
    -- ============================================================
    FUNCTION student_name(
        p_student_id IN students.student_id%TYPE
    ) RETURN VARCHAR2 IS
        v_first students.first_name%TYPE;
        v_last  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
        INTO v_first, v_last
        FROM students
        WHERE student_id = p_student_id;

        -- Reuse Version 2 for consistent trimming and proper casing
        RETURN student_name(v_first, v_last);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- ============================================================
    -- FUNCTION: student_name (Version 2 - By First & Last Name)
    -- Purpose : Trims and formats two name strings in proper case
    -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
    -- Rules   : None
    -- ============================================================
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name) || ' ' || TRIM(p_last_name));
    END student_name;

    -- ============================================================
    -- FUNCTION: seats_left (Version 1 - By Course ID)
    -- Purpose : Computes max_students minus Active enrollments
    -- Params  : p_course_id IN courses.course_id%TYPE
    -- Rules   : R3
    -- ============================================================
    FUNCTION seats_left(
        p_course_id IN courses.course_id%TYPE
    ) RETURN NUMBER IS
        v_max_students       courses.max_students%TYPE;
        v_active_enrollments NUMBER;
    BEGIN
        SELECT max_students
        INTO v_max_students
        FROM courses
        WHERE course_id = p_course_id;

        SELECT COUNT(*)
        INTO v_active_enrollments
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_status_active;

        RETURN (v_max_students - v_active_enrollments);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ============================================================
    -- FUNCTION: seats_left (Version 2 - By Course Code)
    -- Purpose : Looks up course_id by code and delegates to Version 1
    -- Params  : p_course_code IN courses.course_code%TYPE
    -- Rules   : R3
    -- ============================================================
    FUNCTION seats_left(
        p_course_code IN courses.course_code%TYPE
    ) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        -- Delegate calculation to Version 1
        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ============================================================
    -- FUNCTION: format_rwf
    -- Purpose : Formats a numeric amount as 'RWF 1,500,000'
    -- Params  : p_amount IN NUMBER
    -- Rules   : R10
    -- ============================================================
    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN 'RWF 0';
        END IF;

        RETURN 'RWF ' || TRIM(TO_CHAR(p_amount, '999,999,990'));
    END format_rwf;

END reg_util_pkg;
/

-- ------------------------------------------------------------
-- SQL Verification Query & Overloading Explanation
-- ------------------------------------------------------------
-- Explanation of Function Overloading:
-- Oracle resolves overloaded subprograms at compile time by examining
-- their formal parameter signatures (the number of parameters, their order,
-- and their datatype families).
--   * student_name(1001) passes 1 NUMBER -> invokes Version 1.
--   * student_name('alice', 'johnson') passes 2 VARCHAR2s -> invokes Version 2.
--   * seats_left(103) passes 1 NUMBER -> invokes Version 1.
--   * seats_left('CS202') passes 1 VARCHAR2 -> invokes Version 2.
-- Two overloaded versions that both accept a single NUMBER parameter (e.g.,
-- one for student_id and one for course_id) would fail at compile/call time
-- with PLS-00307 (too many declarations match this call) because Oracle
-- cannot distinguish two identical parameter type signatures.

SELECT 
    e.enrollment_id,
    reg_util_pkg.student_name(e.student_id) AS name_by_id,
    reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
    c.course_code,
    reg_util_pkg.seats_left(e.course_id) AS seats_by_id,
    reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
    reg_util_pkg.round_score(87.3) AS sample_rounded,
    reg_util_pkg.letter_grade(e.score) AS grade,
    reg_util_pkg.format_rwf(450000) AS formatted_sample
FROM 
    enrollments e
JOIN 
    students s ON e.student_id = s.student_id
JOIN 
    courses c ON e.course_id = c.course_id
WHERE 
    e.enrollment_id BETWEEN 1 AND 5;
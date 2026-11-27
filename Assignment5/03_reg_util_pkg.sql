-- ============================================================================
-- SCRIPT: 03_reg_util_pkg.sql
-- PHASE : Phase 2 - Shared functions and overloading
-- ============================================================================

-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : small read-only helper functions shared by the other
--           packages; all of them can be used inside a SELECT
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
--
-- Overloading note:
-- student_name and seats_left both exist in two versions with the same name.
-- Oracle picks the version at compile time by looking at the call: the number
-- of arguments and their data type family. student_name(1001) has one NUMBER
-- argument, so it runs version 1; student_name('john', 'doe') has two
-- VARCHAR2 arguments, so it runs version 2. seats_left(103) is a NUMBER and
-- seats_left('CS202') is a VARCHAR2, so again only one version matches.
-- If two versions both took a single NUMBER parameter (for example
-- seats_left(p_course_id NUMBER) and seats_left(p_max NUMBER)), a call such as
-- seats_left(103) would match both, Oracle could not choose, and the call
-- fails with PLS-00307 (too many declarations match this call). Only the
-- parameter names would differ, and names alone are not enough.
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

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

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    -- ========================================================================
    -- FUNCTION: letter_grade
    -- Purpose : converts a score to a letter grade
    -- Params  : p_score IN NUMBER
    -- Returns : 'A' to 'F', or NULL when the score is NULL
    -- Rules   : R6
    -- ========================================================================
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        CASE
            WHEN p_score IS NULL THEN
                RETURN NULL;
            WHEN p_score >= reg_constants_pkg.c_grade_a THEN
                RETURN reg_constants_pkg.c_letter_a;
            WHEN p_score >= reg_constants_pkg.c_grade_b THEN
                RETURN reg_constants_pkg.c_letter_b;
            WHEN p_score >= reg_constants_pkg.c_grade_c THEN
                RETURN reg_constants_pkg.c_letter_c;
            WHEN p_score >= reg_constants_pkg.c_grade_d THEN
                RETURN reg_constants_pkg.c_letter_d;
            ELSE
                RETURN reg_constants_pkg.c_letter_f;
        END CASE;
    END letter_grade;

    -- ========================================================================
    -- FUNCTION: round_score
    -- Purpose : rounds a score to the nearest 0.5 (87.3 -> 87.5)
    -- Params  : p_score IN NUMBER
    -- Returns : the rounded score, or NULL when the score is NULL
    -- Rules   : R5
    -- ========================================================================
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
               * reg_constants_pkg.c_score_step;
    END round_score;

    -- ========================================================================
    -- FUNCTION: student_name (version 1)
    -- Purpose : finds a student and returns the first and last name
    -- Params  : p_student_id IN NUMBER
    -- Returns : the full name, or 'Unknown student'
    -- Rules   : none (helper)
    -- ========================================================================
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first students.first_name%TYPE;
        v_last  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
          INTO v_first, v_last
          FROM students
         WHERE student_id = p_student_id;

        -- reuse version 2 to build the name
        RETURN student_name(v_first, v_last);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- ========================================================================
    -- FUNCTION: student_name (version 2)
    -- Purpose : builds a full name from two parts, trimmed and in proper case
    -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
    -- Returns : 'First Last'
    -- Rules   : none (helper)
    -- ========================================================================
    FUNCTION student_name(p_first_name IN VARCHAR2,
                          p_last_name  IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name)));
    END student_name;

    -- ========================================================================
    -- FUNCTION: seats_left (version 1)
    -- Purpose : max_students minus the Active enrollments of a course
    -- Params  : p_course_id IN NUMBER
    -- Returns : number of free seats, or NULL if the course does not exist
    -- Rules   : R3
    -- ========================================================================
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
        v_max    courses.max_students%TYPE;
        v_active NUMBER;
    BEGIN
        SELECT max_students
          INTO v_max
          FROM courses
         WHERE course_id = p_course_id;

        SELECT COUNT(*)
          INTO v_active
          FROM enrollments
         WHERE course_id = p_course_id
           AND status = reg_constants_pkg.c_enroll_active;

        RETURN v_max - v_active;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ========================================================================
    -- FUNCTION: seats_left (version 2)
    -- Purpose : same as version 1 but the course is found by its code;
    --           calls version 1 so the calculation is written only once
    -- Params  : p_course_code IN VARCHAR2 (e.g. 'CS202')
    -- Returns : number of free seats, or NULL if the code does not exist
    -- Rules   : R3
    -- ========================================================================
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
          INTO v_course_id
          FROM courses
         WHERE course_code = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ========================================================================
    -- FUNCTION: format_rwf
    -- Purpose : formats an amount as text, e.g. 'RWF 1,500,000'
    -- Params  : p_amount IN NUMBER
    -- Returns : the formatted text, or NULL when the amount is NULL
    -- Rules   : R10 (display of tuition)
    -- ========================================================================
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN reg_constants_pkg.c_currency || ' '
               || TO_CHAR(p_amount, 'FM999,999,999,990');
    END format_rwf;

END reg_util_pkg;
/

-- ============================================================================
-- Proof: every function called inside one SELECT on real rows
-- ============================================================================
SELECT
    e.enrollment_id,
    reg_util_pkg.student_name(e.student_id)              AS name_v1,
    reg_util_pkg.student_name(s.first_name, s.last_name) AS name_v2,
    c.course_code,
    e.score,
    reg_util_pkg.round_score(e.score)                    AS rounded,
    reg_util_pkg.letter_grade(e.score)                   AS letter,
    reg_util_pkg.seats_left(c.course_id)                 AS seats_by_id,
    reg_util_pkg.seats_left(c.course_code)               AS seats_by_code,
    reg_util_pkg.format_rwf(c.credits * 150000)          AS course_fee
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE e.enrollment_id <= 8
ORDER BY e.enrollment_id;

-- Edge cases: unknown student, unknown course, NULL score, messy name
SELECT
    reg_util_pkg.student_name(9999)            AS unknown_student,
    reg_util_pkg.seats_left(999)               AS unknown_id,
    reg_util_pkg.seats_left('XX999')           AS unknown_code,
    reg_util_pkg.letter_grade(NULL)            AS null_grade,
    reg_util_pkg.round_score(87.3)             AS round_87_3,
    reg_util_pkg.student_name('  jOHN ', 'doe') AS proper_case
FROM dual;

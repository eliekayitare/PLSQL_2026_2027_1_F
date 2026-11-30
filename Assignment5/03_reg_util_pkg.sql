-- ============================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 2: SHARED UTILITY FUNCTIONS AND OVERLOADING
-- Course: INSY 8311 - Database Development with PL/SQL
-- Author: Umuhire Sangwa Thania
-- ID: 29314
-- ============================================================

-- ============================================================
-- PACKAGE SPECIFICATION
-- PACKAGE: reg_util_pkg
-- Purpose: Provides shared utility functions for the
--          Registrar Module.
--
-- Public:
--   letter_grade
--   round_score
--   student_name (2 overloaded versions)
--   seats_left (2 overloaded versions)
--   format_rwf
--
-- All functions are read-only and can be used in SQL.
-- ============================================================

CREATE OR REPLACE PACKAGE reg_util_pkg AS

    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2;

    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER;

    -- Version 1: Student ID
    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2;

    -- Version 2: First name and last name
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2;

    -- Version 1: Course ID
    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER;

    -- Version 2: Course code
    FUNCTION seats_left(
        p_course_code IN VARCHAR2
    ) RETURN NUMBER;

    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2;

END reg_util_pkg;
/

-- ============================================================
-- PACKAGE BODY
-- ============================================================

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    -- --------------------------------------------------------
    -- FUNCTION: letter_grade
    -- Purpose: Converts a score into a letter grade.
    -- Parameter: p_score - student's score.
    -- Returns: A, B, C, D, F or NULL.
    -- Rule: R6.
    -- --------------------------------------------------------

    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2
    IS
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


    -- --------------------------------------------------------
    -- FUNCTION: round_score
    -- Purpose: Rounds a score to the nearest 0.5.
    -- Parameter: p_score - original score.
    -- Returns: Rounded score or NULL.
    -- Rule: R5.
    -- --------------------------------------------------------

    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(
            p_score / reg_constants_pkg.c_rounding_step
        ) * reg_constants_pkg.c_rounding_step;

    END round_score;


    -- --------------------------------------------------------
    -- FUNCTION: student_name (Version 1)
    -- Purpose: Retrieves a student's full name using ID.
    -- Parameter: p_student_id - student identifier.
    -- Returns: Full name or 'Unknown student'.
    -- --------------------------------------------------------

    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_name VARCHAR2(150);
    BEGIN
        SELECT TRIM(first_name || ' ' || last_name)
        INTO v_name
        FROM students
        WHERE student_id = p_student_id;

        RETURN NVL(v_name, 'Unknown student');

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;


    -- --------------------------------------------------------
    -- FUNCTION: student_name (Version 2)
    -- Purpose: Builds a full name from two name parts.
    -- Parameters: p_first_name, p_last_name.
    -- Returns: Trimmed name in proper case.
    -- --------------------------------------------------------

    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN TRIM(
            INITCAP(TRIM(p_first_name)) || ' ' ||
            INITCAP(TRIM(p_last_name))
        );
    END student_name;


    -- --------------------------------------------------------
    -- FUNCTION: seats_left (Version 1)
    -- Purpose: Calculates available course seats using ID.
    -- Parameter: p_course_id - course identifier.
    -- Returns: Remaining seats or NULL if course is missing.
    -- Rule: R3.
    -- --------------------------------------------------------

    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER
    IS
        v_seats NUMBER;
    BEGIN
        SELECT c.max_students -
               (
                   SELECT COUNT(*)
                   FROM enrollments e
                   WHERE e.course_id = c.course_id
                   AND e.status =
                       reg_constants_pkg.c_enrollment_active
               )
        INTO v_seats
        FROM courses c
        WHERE c.course_id = p_course_id;

        RETURN v_seats;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;


    -- --------------------------------------------------------
    -- FUNCTION: seats_left (Version 2)
    -- Purpose: Calculates available seats using course code.
    -- Parameter: p_course_code - course code.
    -- Returns: Remaining seats or NULL if course is missing.
    -- --------------------------------------------------------

    FUNCTION seats_left(
        p_course_code IN VARCHAR2
    ) RETURN NUMBER
    IS
        v_course_id NUMBER;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        -- Reuse version 1 instead of repeating calculation.
        RETURN seats_left(v_course_id);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;


    -- --------------------------------------------------------
    -- FUNCTION: format_rwf
    -- Purpose: Formats an amount in Rwandan francs.
    -- Parameter: p_amount - numerical amount.
    -- Returns: Formatted RWF text.
    -- --------------------------------------------------------

    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2
    IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN 'RWF ' ||
            TO_CHAR(
                p_amount,
                'FM999G999G999G999G990'
            );

    END format_rwf;

END reg_util_pkg;
/

-- ============================================================
-- CHECK PACKAGE COMPILATION
-- ============================================================

SHOW ERRORS PACKAGE reg_util_pkg;
SHOW ERRORS PACKAGE BODY reg_util_pkg;

SELECT OBJECT_NAME, OBJECT_TYPE, STATUS
FROM USER_OBJECTS
WHERE OBJECT_NAME = 'REG_UTIL_PKG'
ORDER BY OBJECT_TYPE;

-- ============================================================
-- TEST ALL PUBLIC FUNCTIONS USING REAL DATABASE ROWS
-- ============================================================

COLUMN STUDENT_NAME_BY_ID FORMAT A25
COLUMN STUDENT_NAME_BUILT FORMAT A25
COLUMN GRADE FORMAT A8
COLUMN FORMATTED_AMOUNT FORMAT A20

SELECT
    s.student_id,
    reg_util_pkg.student_name(s.student_id) AS student_name,
    COUNT(e.enrollment_id) AS active_courses,
    NVL(SUM(c.credits), 0) AS total_credits,
    reg_util_pkg.format_rwf(
        NVL(SUM(c.credits), 0) * 150000
    ) AS total_tuition
FROM students s
LEFT JOIN enrollments e
    ON s.student_id = e.student_id
   AND e.status = 'Active'
LEFT JOIN courses c
    ON e.course_id = c.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id
ORDER BY s.student_id;

-- ============================================================
-- END OF PHASE 2
-- ============================================================




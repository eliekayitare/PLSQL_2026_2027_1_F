SELECT column_name, data_type
FROM user_tab_columns
WHERE table_name = 'ENROLLMENTS'
ORDER BY column_id;



-- ============================================================
-- Assignment 5: Registrar Module 2.0
-- Phase 2: Utility Package Specification
-- Author: Ismael Mugisha
-- Student ID: 20251SEN180
-- ============================================================

CREATE OR REPLACE PACKAGE reg_util_pkg AS

    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2;

    FUNCTION round_score(
        p_score IN NUMBER
    ) RETURN NUMBER;

    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2;

    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2;

    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER;

    FUNCTION seats_left(
        p_course_code IN VARCHAR2
    ) RETURN NUMBER;

    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2;

END reg_util_pkg;
/

SHOW ERRORS PACKAGE reg_util_pkg;



-------------------


-- ============================================================
-- Assignment 5: Registrar Module 2.0
-- Phase 2: Utility Package Body
-- Author: Ismael Mugisha
-- Student ID: 20251SEN180
-- ============================================================

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    -- --------------------------------------------------------
    -- Function: letter_grade
    -- Purpose: Convert a numeric score into a letter grade.
    -- Parameter: p_score - numeric score.
    -- Returns NULL when the score is NULL.
    -- --------------------------------------------------------
    FUNCTION letter_grade(
        p_score IN NUMBER
    ) RETURN VARCHAR2
    IS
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

    -- --------------------------------------------------------
    -- Function: round_score
    -- Purpose: Round a score to the nearest 0.5.
    -- Parameter: p_score - numeric score.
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
    -- Function: student_name
    -- Purpose: Return a student's full name using student ID.
    -- Parameter: p_student_id - student's ID.
    -- Returns Unknown student when no matching student exists.
    -- --------------------------------------------------------
    FUNCTION student_name(
        p_student_id IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_name VARCHAR2(200);
    BEGIN
        SELECT first_name || ' ' || last_name
        INTO v_name
        FROM students
        WHERE student_id = p_student_id;

        RETURN v_name;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- --------------------------------------------------------
    -- Function: student_name
    -- Purpose: Format a name supplied as first and last name.
    -- Parameters: p_first_name, p_last_name.
    -- --------------------------------------------------------
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name))
               || ' ' ||
               INITCAP(TRIM(p_last_name));
    END student_name;

    -- --------------------------------------------------------
    -- Function: seats_left
    -- Purpose: Calculate remaining seats using course ID.
    -- Parameter: p_course_id - course identifier.
    -- Returns NULL if the course does not exist.
    -- --------------------------------------------------------
    FUNCTION seats_left(
        p_course_id IN NUMBER
    ) RETURN NUMBER
    IS
        v_max_students NUMBER;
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
          AND status = reg_constants_pkg.c_enrollment_status_active;

        RETURN v_max_students - v_active_count;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- --------------------------------------------------------
    -- Function: seats_left
    -- Purpose: Calculate remaining seats using course code.
    -- Parameter: p_course_code - course code.
    -- Delegates calculation to the course ID overload.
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

        RETURN seats_left(v_course_id);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- --------------------------------------------------------
    -- Function: format_rwf
    -- Purpose: Format an amount as Rwandan Francs.
    -- Parameter: p_amount - numeric amount.
    -- Example: RWF 1,500,000
    -- --------------------------------------------------------
    FUNCTION format_rwf(
        p_amount IN NUMBER
    ) RETURN VARCHAR2
    IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN 'RWF ' || TO_CHAR(
            p_amount,
            'FM999G999G999G999G990',
            'NLS_NUMERIC_CHARACTERS = ''.,'''
        );
    END format_rwf;

END reg_util_pkg;
/

SHOW ERRORS PACKAGE BODY reg_util_pkg;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_UTIL_PKG'
ORDER BY object_type;



------------------
SELECT
    reg_util_pkg.letter_grade(95) AS grade_a,
    reg_util_pkg.letter_grade(85) AS grade_b,
    reg_util_pkg.letter_grade(75) AS grade_c,
    reg_util_pkg.letter_grade(65) AS grade_d,
    reg_util_pkg.letter_grade(50) AS grade_f,
    reg_util_pkg.round_score(87.3) AS rounded_score,
    reg_util_pkg.student_name(1001) AS name_by_id,
    reg_util_pkg.student_name('alice', 'johnson') AS formatted_name,
    reg_util_pkg.seats_left(103) AS seats_by_id,
    reg_util_pkg.seats_left('CS202') AS seats_by_code,
    reg_util_pkg.format_rwf(1500000) AS formatted_tuition
FROM dual;

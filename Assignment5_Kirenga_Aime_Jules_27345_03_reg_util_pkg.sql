-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 2: REGISTRATION UTILITY PACKAGE
-- PACKAGE: reg_util_pkg
-- PURPOSE: Provides shared utility functions
-- PUBLIC: Letter grade, score rounding, student name,
--         available seats and currency formatting
-- AUTHOR: Kirenga Aime Jules | ID: 27345
-- =====================================================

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

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_UTIL_PKG';


-- =====================================================
-- ASSIGNMENT 5: REGISTRAR MODULE 2.0
-- PHASE 2: REGISTRATION UTILITY PACKAGE
-- PACKAGE BODY: reg_util_pkg
-- PURPOSE: Implements shared registration utility functions
-- =====================================================

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS

    -- -------------------------------------------------
    -- FUNCTION: letter_grade
    -- PURPOSE: Returns the letter grade for a score.
    -- PARAMETER: p_score - student's numeric score.
    -- RULE: Uses grade boundaries from reg_constants_pkg.
    -- -------------------------------------------------
    FUNCTION letter_grade(p_score IN NUMBER)
    RETURN VARCHAR2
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


    -- -------------------------------------------------
    -- FUNCTION: round_score
    -- PURPOSE: Rounds a score to the nearest 0.5.
    -- PARAMETER: p_score - score to be rounded.
    -- RULE: Uses the rounding step from reg_constants_pkg.
    -- -------------------------------------------------
    FUNCTION round_score(p_score IN NUMBER)
    RETURN NUMBER
    IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(
            p_score / reg_constants_pkg.c_rounding_step
        ) * reg_constants_pkg.c_rounding_step;
    END round_score;


    -- -------------------------------------------------
    -- FUNCTION: student_name
    -- PURPOSE: Gets a student's full name using ID.
    -- PARAMETER: p_student_id - student's ID.
    -- RULE: Returns Unknown student if ID does not exist.
    -- -------------------------------------------------
    FUNCTION student_name(p_student_id IN NUMBER)
    RETURN VARCHAR2
    IS
        v_name VARCHAR2(200);
    BEGIN
        SELECT INITCAP(TRIM(first_name)) || ' ' ||
               INITCAP(TRIM(last_name))
        INTO v_name
        FROM students
        WHERE student_id = p_student_id;

        RETURN TRIM(v_name);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;


    -- -------------------------------------------------
    -- FUNCTION: student_name
    -- PURPOSE: Builds a full name from two name parts.
    -- PARAMETERS: p_first_name and p_last_name.
    -- RULE: Trims spaces and uses proper case.
    -- -------------------------------------------------
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name IN VARCHAR2
    )
    RETURN VARCHAR2
    IS
    BEGIN
        RETURN TRIM(
            INITCAP(TRIM(p_first_name)) || ' ' ||
            INITCAP(TRIM(p_last_name))
        );
    END student_name;


    -- -------------------------------------------------
    -- FUNCTION: seats_left
    -- PURPOSE: Calculates available seats using course ID.
    -- PARAMETER: p_course_id - course ID.
    -- RULE: Counts only Active enrollments.
    -- Returns NULL when the course does not exist.
    -- -------------------------------------------------
    FUNCTION seats_left(p_course_id IN NUMBER)
    RETURN NUMBER
    IS
        v_seats NUMBER;
    BEGIN
        SELECT c.max_students -
               (SELECT COUNT(*)
                FROM enrollments e
                WHERE e.course_id = c.course_id
                  AND e.status =
                      reg_constants_pkg.c_enrollment_active)
        INTO v_seats
        FROM courses c
        WHERE c.course_id = p_course_id;

        RETURN v_seats;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;


    -- -------------------------------------------------
    -- FUNCTION: seats_left
    -- PURPOSE: Calculates available seats using course code.
    -- PARAMETER: p_course_code - course code.
    -- RULE: Calls the course ID version to avoid
    -- duplicating the calculation.
    -- -------------------------------------------------
    FUNCTION seats_left(p_course_code IN VARCHAR2)
    RETURN NUMBER
    IS
        v_course_id NUMBER;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM courses
        WHERE course_code = p_course_code;

        RETURN seats_left(v_course_id);

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;


    -- -------------------------------------------------
    -- FUNCTION: format_rwf
    -- PURPOSE: Formats an amount as Rwandan francs.
    -- PARAMETER: p_amount - amount to format.
    -- RULE: Displays thousands separators.
    -- -------------------------------------------------
    FUNCTION format_rwf(p_amount IN NUMBER)
    RETURN VARCHAR2
    IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN 'RWF ' ||
               TO_CHAR(
                   p_amount,
                   'FM999G999G999G999G990',
                   'NLS_NUMERIC_CHARACTERS=''.,'''
               );
    END format_rwf;


    /*
      OVERLOADING EXPLANATION:

      Oracle identifies overloaded functions by their
      parameter number and data types.

      student_name has one version with NUMBER and
      another version with two VARCHAR2 parameters.

      seats_left has one version with NUMBER and
      another version with VARCHAR2.

      Two functions with the same name and the same
      parameter types and number cannot be overloaded.
    */

END reg_util_pkg;
/

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'REG_UTIL_PKG'
ORDER BY object_type;

SELECT
    s.student_id,
    reg_util_pkg.letter_grade(e.score) AS letter_grade,
    reg_util_pkg.round_score(e.score) AS rounded_score,
    reg_util_pkg.student_name(s.student_id) AS name_by_id,
    reg_util_pkg.student_name(
        s.first_name, s.last_name
    ) AS name_by_parts,
    reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
    reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
    reg_util_pkg.format_rwf(
        c.credits * 150000
    ) AS formatted_tuition
FROM students s
JOIN enrollments e
    ON s.student_id = e.student_id
JOIN courses c
    ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
  AND ROWNUM = 1;

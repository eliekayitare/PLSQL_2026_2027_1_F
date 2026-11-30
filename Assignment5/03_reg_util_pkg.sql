-- =============================================================================
-- PACKAGE : reg_util_pkg
-- Purpose : Pure read-only helper functions and overloaded utilities (R3, R5, R6)
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

    -- Converts numeric score to letter grade using reg_constants_pkg (R6)
    FUNCTION letter_grade (
        p_score IN NUMBER
    ) RETURN VARCHAR2;

    -- Rounds a score to the nearest c_round_step (0.5) (R5)
    FUNCTION round_score (
        p_score IN NUMBER
    ) RETURN NUMBER;

    -- Overloaded student_name (Version 1: by student_id)
    FUNCTION student_name (
        p_student_id IN NUMBER
    ) RETURN VARCHAR2;

    -- Overloaded student_name (Version 2: by first and last name)
    FUNCTION student_name (
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2;

    -- Overloaded seats_left (Version 1: by course_id)
    FUNCTION seats_left (
        p_course_id IN NUMBER
    ) RETURN NUMBER;

    -- Overloaded seats_left (Version 2: by course_code, delegates to Version 1)
    FUNCTION seats_left (
        p_course_code IN VARCHAR2
    ) RETURN NUMBER;

    -- Formats numeric amount as 'RWF 1,500,000'
    FUNCTION format_rwf (
        p_amount IN NUMBER
    ) RETURN VARCHAR2;

END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    /*
     * OVERLOADING RESOLUTION NOTE:
     * Oracle resolves overloaded subprograms at compile time by inspecting the
     * number, order, and data-type family of the arguments passed in the call.
     * - student_name(1001) passes 1 NUMBER -> binds to Version 1;
     *   student_name(' alice ', ' johnson ') passes 2 VARCHAR2s -> binds to Version 2.
     * - seats_left(103) passes 1 NUMBER -> binds to Version 1;
     *   seats_left('CS202') passes 1 VARCHAR2 -> binds to Version 2.
     * Two overloaded versions that both take a single NUMBER parameter (e.g.,
     * student_id vs. enrollment_id) would fail with PLS-00307 (too many declarations
     * match this call) because Oracle cannot distinguish two NUMBER literals by
     * parameter type alone unless named notation with distinct parameter names is
     * always enforced.
     */

    -- Purpose : Maps numeric score to letter grade (R6)
    -- Params  : p_score IN NUMBER
    -- Rules   : R6
    FUNCTION letter_grade (
        p_score IN NUMBER
    ) RETURN VARCHAR2 IS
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

    -- Purpose : Rounds score to nearest c_round_step (R5)
    -- Params  : p_score IN NUMBER
    -- Rules   : R5
    FUNCTION round_score (
        p_score IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN ROUND(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
    END round_score;

    -- Purpose : Retrieves formatted student full name by ID
    -- Params  : p_student_id IN NUMBER
    -- Rules   : Read-only SQL safe
    FUNCTION student_name (
        p_student_id IN NUMBER
    ) RETURN VARCHAR2 IS
        v_first STUDENTS.first_name%TYPE;
        v_last  STUDENTS.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
        INTO v_first, v_last
        FROM STUDENTS
        WHERE student_id = p_student_id;

        RETURN student_name(v_first, v_last);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- Purpose : Builds trimmed proper-case full name from first and last name
    -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
    -- Rules   : Read-only SQL safe
    FUNCTION student_name (
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name) || ' ' || TRIM(p_last_name));
    END student_name;

    -- Purpose : Computes remaining Active seats for a course by ID (R3)
    -- Params  : p_course_id IN NUMBER
    -- Rules   : R3
    FUNCTION seats_left (
        p_course_id IN NUMBER
    ) RETURN NUMBER IS
        v_max_students COURSES.max_students%TYPE;
        v_active_cnt   NUMBER;
    BEGIN
        SELECT max_students
        INTO v_max_students
        FROM COURSES
        WHERE course_id = p_course_id;

        SELECT COUNT(*)
        INTO v_active_cnt
        FROM ENROLLMENTS
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_status_active;

        RETURN (v_max_students - v_active_cnt);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- Purpose : Computes remaining seats by course_code by delegating to Version 1
    -- Params  : p_course_code IN VARCHAR2
    -- Rules   : R3
    FUNCTION seats_left (
        p_course_code IN VARCHAR2
    ) RETURN NUMBER IS
        v_course_id COURSES.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO v_course_id
        FROM COURSES
        WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- Purpose : Formats a numeric amount as 'RWF 1,500,000'
    -- Params  : p_amount IN NUMBER
    -- Rules   : Display formatting
    FUNCTION format_rwf (
        p_amount IN NUMBER
    ) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN 'RWF 0';
        END IF;
        RETURN 'RWF ' || TRIM(TO_CHAR(p_amount, 'FM999,999,999,990'));
    END format_rwf;

END reg_util_pkg;
/

-- SQL Engine Compatibility Proof Query calling every public function on real rows
SELECT 
    s.student_id,
    reg_util_pkg.student_name(s.student_id) AS name_by_id,
    reg_util_pkg.student_name('  ' || LOWER(s.first_name) || ' ', ' ' || UPPER(s.last_name)) AS name_by_parts,
    c.course_code,
    reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
    reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
    reg_util_pkg.round_score(87.3) AS rounded_sample,
    reg_util_pkg.letter_grade(87.3) AS grade_sample,
    reg_util_pkg.format_rwf(1500000) AS formatted_tuition
FROM STUDENTS s
CROSS JOIN COURSES c
WHERE s.student_id = 1001
  AND c.course_id = 103;
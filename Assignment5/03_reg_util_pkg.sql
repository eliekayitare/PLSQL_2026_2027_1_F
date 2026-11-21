/*
PACKAGE: reg_util_pkg
Purpose: Shared SQL-safe helper functions and overloaded utilities (R1, R3, R5, R6, R10)
Public : letter_grade, round_score, student_name (2 versions),
         seats_left (2 versions), format_rwf
Author : Cynthia Uwase  ID: 29582
*/
CREATE OR REPLACE PACKAGE reg_util_pkg AS
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;

    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;

    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;

    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2;

    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;

    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;

    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS
    /*
    Overloading Resolution Note:
    Oracle resolves overloaded subprograms at compile time using parameter count,
    parameter order, and parameter data types (including implicit conversions).
    Two overloaded versions that each accept a single NUMBER parameter would collide
    because both match a NUMBER argument identically, causing PLS-00307 (ambiguous
    call) or duplicate subprogram errors.
    */

    -- Routine: letter_grade
    -- Purpose: Maps a numeric score to a letter grade per R6 (NULL if score is NULL)
    -- Params : p_score (IN NUMBER)
    -- Rules  : R6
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

    -- Routine: round_score
    -- Purpose: Rounds a numeric score to the nearest rounding step (0.5) per R5
    -- Params : p_score (IN NUMBER)
    -- Rules  : R5
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
    END round_score;

    -- Routine: student_name (by ID)
    -- Purpose: Returns 'First Last' for a student ID, or 'Unknown student' if missing
    -- Params : p_student_id (IN NUMBER)
    -- Rules  : Lookup helper
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first students.first_name%TYPE;
        v_last  students.last_name%TYPE;
    BEGIN
        IF p_student_id IS NULL THEN
            RETURN 'Unknown student';
        END IF;

        SELECT first_name, last_name
          INTO v_first, v_last
          FROM students
         WHERE student_id = p_student_id;

        RETURN student_name(v_first, v_last);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- Routine: student_name (by first and last name)
    -- Purpose: Trims and formats first and last name in proper case
    -- Params : p_first_name (IN VARCHAR2), p_last_name (IN VARCHAR2)
    -- Rules  : Formatting helper
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2 IS
        v_clean VARCHAR2(200);
    BEGIN
        v_clean := TRIM(INITCAP(TRIM(NVL(p_first_name, ''))) || ' ' || INITCAP(TRIM(NVL(p_last_name, ''))));
        IF v_clean IS NULL THEN
            RETURN 'Unknown student';
        END IF;
        RETURN v_clean;
    END student_name;

    -- Routine: seats_left (by course ID)
    -- Purpose: Computes remaining capacity (max_students - Active enrollments)
    -- Params : p_course_id (IN NUMBER)
    -- Rules  : R3
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
        v_max_students NUMBER;
        v_active_cnt   NUMBER;
    BEGIN
        IF p_course_id IS NULL THEN
            RETURN NULL;
        END IF;

        SELECT max_students
          INTO v_max_students
          FROM courses
         WHERE course_id = p_course_id;

        SELECT COUNT(*)
          INTO v_active_cnt
          FROM enrollments
         WHERE course_id = p_course_id
           AND status = reg_constants_pkg.c_status_active;

        RETURN v_max_students - v_active_cnt;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- Routine: seats_left (by course code)
    -- Purpose: Resolves course_code to course_id and calls seats_left(NUMBER)
    -- Params : p_course_code (IN VARCHAR2)
    -- Rules  : R3
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        IF p_course_code IS NULL THEN
            RETURN NULL;
        END IF;

        SELECT course_id
          INTO v_course_id
          FROM courses
         WHERE UPPER(course_code) = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- Routine: format_rwf
    -- Purpose: Formats a number as RWF currency string (e.g., 'RWF 1,500,000')
    -- Params : p_amount (IN NUMBER)
    -- Rules  : R10 formatting helper
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN 'RWF 0';
        END IF;

        RETURN 'RWF ' || TRIM(TO_CHAR(ROUND(p_amount), '999,999,999,999,990'));
    END format_rwf;
END reg_util_pkg;
/

-- Proof that all functions work inside a SELECT statement without modifying data
SELECT e.enrollment_id,
       reg_util_pkg.student_name(e.student_id) AS full_name,
       c.course_code,
       e.score AS raw_score,
       reg_util_pkg.round_score(e.score) AS rounded_score,
       reg_util_pkg.letter_grade(reg_util_pkg.round_score(e.score)) AS calc_grade,
       reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
       reg_util_pkg.format_rwf(NVL(c.credits, 0) * reg_constants_pkg.c_tuition_per_credit) AS course_tuition
  FROM enrollments e
  JOIN courses c ON c.course_id = e.course_id
 WHERE ROWNUM <= 5;
SET SERVEROUTPUT ON;

-- ============================================================================
-- PACKAGE: reg_util_pkg
-- Purpose: Shared pure utility functions for grading, score rounding,
--          student name formatting, available seat lookups, and RWF
--          currency formatting (Rules R5, R6, R10).
-- Public : letter_grade, round_score, student_name (2 overloaded versions),
--          seats_left (2 overloaded versions), format_rwf
-- Author : IRIBAGIZA Benitha Laura | ID: 29594
-- ============================================================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS
-- Oracle chooses which overloaded procedure to use based on the number,
-- order, and data types of the parameters.
-- If two procedures have the same parameters (for example, both accept
-- one NUMBER value), Oracle cannot tell which one to call.
-- This causes the PLS-00307 error because the call is ambiguous.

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

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS
    -- ========================================================================
    -- Routine: letter_grade
    -- Purpose: Convert a numeric score into a letter grade using constants
    --          from reg_constants_pkg.
    -- Params : p_score (IN NUMBER) - numeric score (0..100)
    -- Rules  : R6 (90+ A, 80+ B, 70+ C, 60+ D, <60 F; NULL returns NULL)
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
    -- Routine: round_score
    -- Purpose: Round a numeric score to the nearest step defined in
    --          reg_constants_pkg (0.5).
    -- Params : p_score (IN NUMBER) - numeric score to round
    -- Rules  : R5 (rounded to nearest 0.5; NULL returns NULL)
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
    -- Routine: student_name (overload 1 - by student_id)
    -- Purpose: Return student's full name ('First Last') or 'Unknown student'
    --          if the student ID does not exist.
    -- Params : p_student_id (IN NUMBER) - student primary key
    -- Rules  : Read-only lookup; no DML/COMMIT/ROLLBACK
    -- ========================================================================
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_full_name VARCHAR2(200);
    BEGIN
        SELECT INITCAP(TRIM(first_name)) || ' ' || INITCAP(TRIM(last_name))
          INTO v_full_name
          FROM students
         WHERE student_id = p_student_id;

        RETURN v_full_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- ========================================================================
    -- Routine: student_name (overload 2 - by first and last name)
    -- Purpose: Format a trimmed proper-case full name from first and last
    --          name strings.
    -- Params : p_first_name (IN VARCHAR2), p_last_name (IN VARCHAR2)
    -- Rules  : Trimmed and in proper case
    -- ========================================================================
    FUNCTION student_name(
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2 IS
    BEGIN
        RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name)));
    END student_name;

    -- ========================================================================
    -- Routine: seats_left (overload 1 - by course_id)
    -- Purpose: Calculate remaining active seats (max_students minus active
    --          enrollments) for a course ID; return NULL if not found.
    -- Params : p_course_id (IN NUMBER) - course primary key
    -- Rules  : R3 (counts enrollments with status = c_status_active)
    -- ========================================================================
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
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
           AND status = reg_constants_pkg.c_status_active;

        RETURN v_max_students - v_active_count;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ========================================================================
    -- Routine: seats_left (overload 2 - by course_code)
    -- Purpose: Look up course_id by course_code and delegate to
    --          seats_left(NUMBER) without duplicating seat calculation.
    -- Params : p_course_code (IN VARCHAR2) - course code (e.g., 'CS202')
    -- Rules  : R3 (delegates to seats_left(NUMBER); NULL if code not found)
    -- ========================================================================
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER IS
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

    -- ========================================================================
    -- Routine: format_rwf
    -- Purpose: Format a numeric amount as Rwandan Francs text (e.g.,
    --          'RWF 1,500,000').
    -- Params : p_amount (IN NUMBER) - numeric amount to format
    -- Rules  : R10 (display formatting helper)
    -- ========================================================================
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN 'RWF ' || TRIM(TO_CHAR(ROUND(p_amount), '999,999,999,999'));
    END format_rwf;
END reg_util_pkg;
/

-- ============================================================================
-- Proof: Call every function in a single SELECT statement on real rows
-- ============================================================================
SELECT s.student_id,
       reg_util_pkg.student_name(s.student_id) AS name_by_id,
       reg_util_pkg.student_name('  ' || s.first_name || ' ', ' ' || s.last_name || ' ') AS name_formatted,
       c.course_code,
       e.score AS raw_score,
       reg_util_pkg.round_score(e.score) AS rounded_score,
       reg_util_pkg.letter_grade(reg_util_pkg.round_score(e.score)) AS calc_grade,
       reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000) AS course_tuition
  FROM students s
  JOIN enrollments e
    ON s.student_id = e.student_id
  JOIN courses c
    ON e.course_id = c.course_id
 WHERE s.student_id = 1001
   AND ROWNUM <= 5;
CREATE OR REPLACE PACKAGE BODY reg_util_pkg AS
    /*
    Oracle picks the right overload at compile time by matching argument count
    and parameter types (such as NUMBER vs. VARCHAR2, or 1 vs. 2 arguments).
    Two versions taking a single NUMBER parameter cannot work together because
    Oracle has no distinct type difference to tell them apart (PLS-00307).
    */

    -- Purpose: Return letter grade (R6) or NULL when score is NULL.
    -- Params : p_score (IN NUMBER)
    -- Rules  : R6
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

    -- Purpose: Round score to nearest 0.5 (R5).
    -- Params : p_score (IN NUMBER)
    -- Rules  : R5
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
               * reg_constants_pkg.c_score_step;
    END round_score;

    -- Purpose: Build trimmed, proper-case full name from first and last name.
    -- Params : p_first_name (IN VARCHAR2), p_last_name (IN VARCHAR2)
    -- Rules  : Name formatting
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
        v_name VARCHAR2(200);
    BEGIN
        v_name := TRIM(
            INITCAP(TRIM(NVL(p_first_name, ''))) || ' ' ||
            INITCAP(TRIM(NVL(p_last_name, '')))
        );

        IF v_name IS NULL THEN
            RETURN 'Unknown student';
        END IF;

        RETURN v_name;
    END student_name;

    -- Purpose: Return student full name by ID or 'Unknown student'.
    -- Params : p_student_id (IN NUMBER)
    -- Rules  : Name lookup
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2 IS
        v_first students.first_name%TYPE;
        v_last /*
PACKAGE: reg_util_pkg
Purpose: Pure SQL-callable utility functions for grading, score rounding,
         student names, available seats, and RWF formatting (R5, R6, R10).
Public : letter_grade, round_score, student_name (2 versions),
         seats_left (2 versions), format_rwf
Author : Umwali Karima Belyse  ID: 28963
*/
CREATE OR REPLACE PACKAGE reg_util_pkg AS
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2;
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
END reg_util_ students.last_name%TYPE;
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

    -- Purpose: Return max_students minus Active enrollments, or NULL if missing.
    -- Params : p_course_id (IN NUMBER)
    -- Rules  : R3
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
        v_max_students courses.max_students%TYPE;
        v_active_cnt   NUMBER;
    BEGIN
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

    -- Purpose: Return seats left by course_code by calling seats_left(NUMBER).
    -- Params : p_course_code (IN VARCHAR2)
    -- Rules  : R3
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

    -- Purpose: Format number as 'RWF 1,500,000'.
    -- Params : p_amount (IN NUMBER)
    -- Rules  : R10 formatting
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN 'RWF ' || LTRIM(TO_CHAR(ROUND(p_amount), '999,999,999,990'));
    END format_rwf;
END reg_util_pkg;
/

-- Proof query calling every public function in one SELECT
SELECT
    e.enrollment_id,
    reg_util_pkg.student_name(e.student_id) AS name_by_id,
    reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
    c.course_code,
    reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
    reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
    reg_util_pkg.round_score(e.score) AS rounded_score,
    reg_util_pkg.letter_grade(reg_util_pkg.round_score(e.score)) AS grade,
    reg_util_pkg.format_rwf(c.credits * 150000) AS tuition_fmt
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses c ON c.course_id = e.course_id
WHERE ROWNUM <= 5;


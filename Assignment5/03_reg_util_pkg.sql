-- ============================================================================
-- PACKAGE: reg_util_pkg
-- Purpose: Pure, SQL-callable utility functions for grading, score rounding,
--          student name formatting, seat availability, and RWF currency format.
-- Public : letter_grade, round_score, student_name (2 overloaded versions),
--          seats_left (2 overloaded versions), format_rwf
-- Author : Ingabire Urujeni Rena | ID: 20251SEN244
-- ============================================================================

CREATE OR REPLACE PACKAGE reg_util_pkg IS
    FUNCTION letter_grade(p_score IN NUMBER) RETURN VARCHAR2;
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER;

    -- Overloaded student_name functions
    FUNCTION student_name(p_student_id IN NUMBER) RETURN VARCHAR2;
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2;

    -- Overloaded seats_left functions
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER;
    FUNCTION seats_left(p_course_code IN VARCHAR2) RETURN NUMBER;

    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2;
      FUNCTION tuition_rate RETURN NUMBER;
END reg_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    /*
     * Overloading Resolution Note:
     * Oracle identifies which overloaded subprogram to execute during compilation
     * by checking the number, sequence, and data types of the arguments supplied.
     * - student_name(1001) provides 1 NUMBER -> matches version 1.
     * - student_name('john', 'doe') provides 2 VARCHAR2 values -> matches version 2.
     * - seats_left(103) provides 1 NUMBER -> matches version 1.
     * - seats_left('CS202') provides 1 VARCHAR2 value -> matches version 2.
     * Having two versions that both accept one NUMBER parameter would cause a
     * compilation error (PLS-00307: too many declarations match this call), since
     * Oracle would not be able to tell them apart using parameter names alone,
     * unless named notation is always required.
     */
    -- Purpose: Convert numeric score to letter grade per R6; NULL if score is NULL
    -- Parameters: p_score (IN NUMBER)
    -- Rules: R6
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

    -- Purpose: Round score to the nearest c_round_step (0.5) per R5
    -- Parameters: p_score (IN NUMBER)
    -- Rules: R5
    FUNCTION round_score(p_score IN NUMBER) RETURN NUMBER IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN ROUND(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
    END round_score;

    -- Purpose: Retrieve formatted full name by student_id, or 'Unknown student'
    -- Parameters: p_student_id (IN NUMBER)
    -- Rules: Display helper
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

    -- Purpose: Format first and last name trimmed and in proper case
    -- Parameters: p_first_name (IN VARCHAR2), p_last_name (IN VARCHAR2)
    -- Rules: Display helper
    FUNCTION student_name(p_first_name IN VARCHAR2, p_last_name IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name) || ' ' || TRIM(p_last_name));
    END student_name;

    -- Purpose: Return remaining Active seats for a course_id; NULL if course missing
    -- Parameters: p_course_id (IN NUMBER)
    -- Rules: R3
    FUNCTION seats_left(p_course_id IN NUMBER) RETURN NUMBER IS
        v_max_students courses.max_students%TYPE;
        v_enrolled     NUMBER;
    BEGIN
        SELECT max_students
          INTO v_max_students
          FROM courses
         WHERE course_id = p_course_id;

        SELECT COUNT(*)
          INTO v_enrolled
          FROM enrollments
         WHERE course_id = p_course_id
           AND status = reg_constants_pkg.c_status_active;

        RETURN v_max_students - v_enrolled;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- Purpose: Return remaining Active seats by course_code (delegates to ID version)
    -- Parameters: p_course_code (IN VARCHAR2)
    -- Rules: R3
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

    -- Purpose: Format numeric amount as 'RWF 1,500,000'
    -- Parameters: p_amount (IN NUMBER)
    -- Rules: R10 formatting
    FUNCTION format_rwf(p_amount IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN 'RWF ' || TRIM(TO_CHAR(NVL(p_amount, 0), 'FM999,999,999,990'));
    END format_rwf;

    FUNCTION tuition_rate RETURN NUMBER IS
    BEGIN
        RETURN reg_constants_pkg.c_tuition_per_credit;
    END tuition_rate;

END reg_util_pkg;
/

-- Proof query demonstrating all 7 functions inside a single SELECT statement
SELECT e.enrollment_id,
       reg_util_pkg.student_name(s.student_id) AS name_by_id,
       reg_util_pkg.student_name(s.first_name, s.last_name) AS name_by_parts,
       c.course_code,
       reg_util_pkg.seats_left(c.course_id) AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code) AS seats_by_code,
       e.score AS raw_score,
       reg_util_pkg.round_score(e.score) AS rounded_score,
       reg_util_pkg.letter_grade(e.score) AS calc_grade,
       reg_util_pkg.format_rwf(c.credits * reg_util_pkg.tuition_rate()) AS course_fee
  FROM enrollments e
  JOIN students s ON e.student_id = s.student_id
  JOIN courses c  ON e.course_id = c.course_id
 WHERE ROWNUM <= 5;
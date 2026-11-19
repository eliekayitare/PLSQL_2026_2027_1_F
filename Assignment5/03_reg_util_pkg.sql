-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared helper functions, safe to call from SQL (R3, R5, R6)
-- Public  : letter_grade, round_score,
--           student_name (2 versions), seats_left (2 versions),
--           format_rwf
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

    FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2;

    FUNCTION round_score(p_score NUMBER) RETURN NUMBER;

    FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2;
    FUNCTION student_name(p_first_name VARCHAR2,p_last_name  VARCHAR2) RETURN VARCHAR2;

    FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER;
    FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER;

    FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2;

END reg_util_pkg;
/
CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    -- -------------------------------------------
    -- letter_grade
    -- Purpose : letter grade for a score
    -- Params  : p_score - the score (can be NULL)
    -- Rules   : R6 (NULL score -> NULL)
    -- -------------------------------------------
    FUNCTION letter_grade(p_score NUMBER) RETURN VARCHAR2 IS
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

    -- -------------------------------------------
    -- round_score
    -- Purpose : round a score to the nearest step (0.5)
    -- Params  : p_score - the raw score
    -- Rules   : R5 (e.g. 87.3 -> 87.5)
    -- -------------------------------------------
    FUNCTION round_score(p_score NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
               * reg_constants_pkg.c_score_step;
    END round_score;

    -- -------------------------------------------
    -- student_name (version 1)
    -- Purpose : full name from a student ID
    -- Params  : p_student_id - the student
    -- Returns : 'First Last' or 'Unknown student'
    -- -------------------------------------------
    FUNCTION student_name(p_student_id NUMBER) RETURN VARCHAR2 IS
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

    -- -------------------------------------------
    -- student_name (version 2)
    -- Purpose : build a clean name from two parts
    -- Params  : p_first_name, p_last_name
    -- Returns : trimmed, proper case, e.g. 'Alice Johnson'
    -- -------------------------------------------
    FUNCTION student_name(p_first_name VARCHAR2,
                          p_last_name  VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name));
    END student_name;

    -- -------------------------------------------
    -- seats_left (version 1)
    -- Purpose : free seats in a course
    -- Params  : p_course_id - the course
    -- Rules   : R3 (max_students minus Active enrollments)
    -- Returns : NULL if the course does not exist
    -- -------------------------------------------
    FUNCTION seats_left(p_course_id NUMBER) RETURN NUMBER IS
        v_max    courses.max_students%TYPE;
        v_active NUMBER;
    BEGIN
        SELECT max_students INTO v_max
        FROM courses
        WHERE course_id = p_course_id;

        SELECT COUNT(*) INTO v_active
        FROM enrollments
        WHERE course_id = p_course_id
          AND status = reg_constants_pkg.c_enroll_active;

        RETURN v_max - v_active;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- -------------------------------------------
    -- seats_left (version 2)
    -- Purpose : free seats, found by course code (e.g. 'CS202')
    -- Params  : p_course_code - the course code
    -- Rules   : R3 - calls version 1, no repeated calculation
    -- Returns : NULL if the code does not exist
    -- -------------------------------------------
    FUNCTION seats_left(p_course_code VARCHAR2) RETURN NUMBER IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id INTO v_course_id
        FROM courses
        WHERE course_code = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);   -- NUMBER -> version 1
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- -------------------------------------------
    -- format_rwf
    -- Purpose : show an amount as money text
    -- Params  : p_amount - the amount
    -- Returns : e.g. 'RWF 1,500,000'
    -- -------------------------------------------
    FUNCTION format_rwf(p_amount NUMBER) RETURN VARCHAR2 IS
    BEGIN
        RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,990');
    END format_rwf;

END reg_util_pkg;
/
-- -------------------------------------------
-- Proof: every function works inside a SELECT, on real rows
-- -------------------------------------------
SELECT e.enrollment_id,
       reg_util_pkg.student_name(s.student_id)                AS name_v1,
       reg_util_pkg.student_name(s.first_name, s.last_name)   AS name_v2,
       c.course_code,
       e.score,
       reg_util_pkg.round_score(e.score)                      AS rounded,
       reg_util_pkg.letter_grade(e.score)                     AS grade,
       reg_util_pkg.seats_left(c.course_id)                   AS seats_by_id,
       reg_util_pkg.seats_left(c.course_code)                 AS seats_by_code,
       reg_util_pkg.format_rwf(c.credits * 150000)            AS course_fee
FROM enrollments e
JOIN students s ON s.student_id = e.student_id
JOIN courses  c ON c.course_id  = e.course_id
WHERE e.student_id BETWEEN 1001 AND 1003
ORDER BY e.enrollment_id;
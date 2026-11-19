-- ============================================================
-- Project : INSY 8311 - Assignment 5: Registrar Module 2.0
-- File    : 03_reg_util_pkg.sql
-- Phase   : 2 - reg_util_pkg: shared functions and overloading
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET LINESIZE 200
SET PAGESIZE 100

-- ============================================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared helper functions (letter grades, rounding,
--           student names, free seats, money format). None of them
--           changes data, so all can be used inside a SELECT.
-- Public  : letter_grade, round_score, student_name (2 versions),
--           seats_left (2 versions), format_rwf
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
-- HOW ORACLE KNOWS WHICH VERSION TO RUN (overloading):
-- Several subprograms can share one name inside a package. At every
-- call Oracle compares the actual arguments with the signature of
-- each version: the NUMBER of parameters, their ORDER and the
-- datatype FAMILY of each one.
--   student_name(1001)          one NUMBER argument  -> version 1
--   student_name('ann', 'lee')  two VARCHAR2 arguments -> version 2
--   seats_left(103)             a NUMBER argument    -> version 1
--   seats_left('CS202')         a VARCHAR2 argument  -> version 2
-- Two versions that both take a single NUMBER parameter would have
-- the SAME signature. Parameter names, IN/OUT modes and the return
-- type are not used to choose, so Oracle could not tell the two
-- apart: the compiler refuses the second declaration, and a call
-- such as seats_left(103) would be ambiguous. Versions must differ
-- in the number of parameters or in the datatype family.
-- ============================================================
CREATE OR REPLACE PACKAGE reg_util_pkg
IS
    FUNCTION letter_grade (
        p_score IN NUMBER
    ) RETURN VARCHAR2;

    FUNCTION round_score (
        p_score IN NUMBER
    ) RETURN NUMBER;

    -- version 1: by student ID
    FUNCTION student_name (
        p_student_id IN NUMBER
    ) RETURN VARCHAR2;

    -- version 2: from two name parts
    FUNCTION student_name (
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2;

    -- version 1: by course ID
    FUNCTION seats_left (
        p_course_id IN NUMBER
    ) RETURN NUMBER;

    -- version 2: by course code
    FUNCTION seats_left (
        p_course_code IN VARCHAR2
    ) RETURN NUMBER;

    FUNCTION format_rwf (
        p_amount IN NUMBER
    ) RETURN VARCHAR2;
END reg_util_pkg;
/
SHOW ERRORS

CREATE OR REPLACE PACKAGE BODY reg_util_pkg
IS
    -- ------------------------------------------------------------
    -- letter_grade
    -- Purpose : converts a score to a letter grade
    -- Params  : p_score IN NUMBER
    -- Returns : VARCHAR2 (A-F), NULL for a NULL score
    -- Rules   : R6
    -- ------------------------------------------------------------
    FUNCTION letter_grade (
        p_score IN NUMBER
    ) RETURN VARCHAR2
    IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN CASE
                   WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN reg_constants_pkg.c_letter_a
                   WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN reg_constants_pkg.c_letter_b
                   WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN reg_constants_pkg.c_letter_c
                   WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN reg_constants_pkg.c_letter_d
                   ELSE reg_constants_pkg.c_letter_f
               END;
    END letter_grade;

    -- ------------------------------------------------------------
    -- round_score
    -- Purpose : rounds a score to the nearest rounding step (0.5)
    -- Params  : p_score IN NUMBER
    -- Returns : NUMBER, NULL for a NULL score
    -- Rules   : R5
    -- ------------------------------------------------------------
    FUNCTION round_score (
        p_score IN NUMBER
    ) RETURN NUMBER
    IS
    BEGIN
        IF p_score IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN ROUND(p_score / reg_constants_pkg.c_round_step) * reg_constants_pkg.c_round_step;
    END round_score;

    -- ------------------------------------------------------------
    -- student_name (version 1)
    -- Purpose : first and last name of a student
    -- Params  : p_student_id IN NUMBER
    -- Returns : VARCHAR2 'First Last', or 'Unknown student'
    -- Rules   : none (used in the messages written for R8)
    -- ------------------------------------------------------------
    FUNCTION student_name (
        p_student_id IN NUMBER
    ) RETURN VARCHAR2
    IS
        v_first_name students.first_name%TYPE;
        v_last_name  students.last_name%TYPE;
    BEGIN
        SELECT first_name, last_name
        INTO   v_first_name, v_last_name
        FROM   students
        WHERE  student_id = p_student_id;

        RETURN v_first_name || ' ' || v_last_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END student_name;

    -- ------------------------------------------------------------
    -- student_name (version 2)
    -- Purpose : builds a name from two parts, trimmed, in proper case
    -- Params  : p_first_name IN VARCHAR2, p_last_name IN VARCHAR2
    -- Returns : VARCHAR2 'First Last'
    -- Rules   : none
    -- ------------------------------------------------------------
    FUNCTION student_name (
        p_first_name IN VARCHAR2,
        p_last_name  IN VARCHAR2
    ) RETURN VARCHAR2
    IS
    BEGIN
        RETURN TRIM(INITCAP(TRIM(p_first_name)) || ' ' || INITCAP(TRIM(p_last_name)));
    END student_name;

    -- ------------------------------------------------------------
    -- seats_left (version 1)
    -- Purpose : free seats in a course
    -- Params  : p_course_id IN NUMBER
    -- Returns : NUMBER = max_students minus Active enrollments;
    --           NULL if the course does not exist
    -- Rules   : R3
    -- ------------------------------------------------------------
    FUNCTION seats_left (
        p_course_id IN NUMBER
    ) RETURN NUMBER
    IS
        v_max        courses.max_students%TYPE;
        v_active_cnt NUMBER;
    BEGIN
        SELECT max_students
        INTO   v_max
        FROM   courses
        WHERE  course_id = p_course_id;

        SELECT COUNT(*)
        INTO   v_active_cnt
        FROM   enrollments
        WHERE  course_id = p_course_id
        AND    status    = reg_constants_pkg.c_enrollment_active;

        RETURN v_max - v_active_cnt;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ------------------------------------------------------------
    -- seats_left (version 2)
    -- Purpose : free seats in a course found by its code; it calls
    --           version 1 so the calculation exists only once
    -- Params  : p_course_code IN VARCHAR2
    -- Returns : NUMBER, NULL if the course does not exist
    -- Rules   : R3
    -- ------------------------------------------------------------
    FUNCTION seats_left (
        p_course_code IN VARCHAR2
    ) RETURN NUMBER
    IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT course_id
        INTO   v_course_id
        FROM   courses
        WHERE  UPPER(course_code) = UPPER(TRIM(p_course_code));

        RETURN seats_left(v_course_id);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END seats_left;

    -- ------------------------------------------------------------
    -- format_rwf
    -- Purpose : formats an amount as text, e.g. 'RWF 1,500,000'
    -- Params  : p_amount IN NUMBER
    -- Returns : VARCHAR2, NULL for a NULL amount
    -- Rules   : R10 (display of tuition)
    -- ------------------------------------------------------------
    FUNCTION format_rwf (
        p_amount IN NUMBER
    ) RETURN VARCHAR2
    IS
    BEGIN
        IF p_amount IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN 'RWF ' || TO_CHAR(p_amount, 'FM999,999,999,999,990');
    END format_rwf;
END reg_util_pkg;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- Proof: one query that calls every function (and both versions
-- of student_name and seats_left) on real rows
-- ------------------------------------------------------------
COLUMN student_name_v1 FORMAT A18
COLUMN student_name_v2 FORMAT A18
COLUMN tuition_text    FORMAT A16

SELECT e.enrollment_id,
       e.score,
       reg_util_pkg.letter_grade(e.score)                      AS letter_grade,
       reg_util_pkg.round_score(e.score + 0.3)                 AS score_plus_03_rounded,
       reg_util_pkg.student_name(s.student_id)                 AS student_name_v1,
       reg_util_pkg.student_name(LOWER(s.first_name),
                                 UPPER(s.last_name))           AS student_name_v2,
       reg_util_pkg.seats_left(c.course_id)                    AS seats_left_v1,
       reg_util_pkg.seats_left(c.course_code)                  AS seats_left_v2,
       reg_util_pkg.format_rwf(c.credits * 150000)             AS tuition_text
FROM   enrollments e
       JOIN students s ON s.student_id = e.student_id
       JOIN courses  c ON c.course_id  = e.course_id
WHERE  e.enrollment_id <= 8
ORDER  BY e.enrollment_id;

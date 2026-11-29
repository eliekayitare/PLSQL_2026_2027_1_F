-- ===========================================
-- SCRIPT  : 03_reg_util_pkg.sql
-- Phase   : 2 - Utility package
-- Purpose : read-only helpers shared by the registrar and report
--           packages; nothing here writes to the database
-- Objects : package REG_UTIL_PKG (specification and body)
-- Rules   : R3, R4, R5, R6, R7, R10 (support only)
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- Why these routines are public: registrar_pkg (rules), report_pkg
-- (seats, letters, tuition) and ad-hoc SQL all need them. The
-- eligibility check and the log writer are NOT here: they are
-- private inside registrar_pkg, their only caller.
-- Every function below is free of DML, so each one can be used in a
-- SELECT statement.
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 200
SET FEEDBACK ON
SET VERIFY OFF

COLUMN score        FORMAT 999.99 HEADING 'SCORE'
COLUMN grade        FORMAT A6     HEADING 'GRADE'
COLUMN input_score  FORMAT 999.99 HEADING 'INPUT'
COLUMN rounded      FORMAT 999.99 HEADING 'ROUNDED'
COLUMN course_code  FORMAT A10    HEADING 'CODE'
COLUMN max_students FORMAT 9999   HEADING 'MAX'
COLUMN seats_left   FORMAT 9999   HEADING 'SEATS_LEFT'
COLUMN student_name FORMAT A26    HEADING 'STUDENT'
COLUMN avg_score    FORMAT 999.99 HEADING 'AVG'
COLUMN gpa_r7       FORMAT 9.99   HEADING 'GPA_R7'
COLUMN credits      FORMAT 9999   HEADING 'CREDITS'
COLUMN tuition      FORMAT 9999999999 HEADING 'TUITION_RWF'


-- ===========================================
-- PACKAGE : reg_util_pkg
-- Purpose : shared read-only helpers (no DML, callable from SQL)
-- Public  : fn_letter_grade, fn_round_score, fn_student_name,
--           fn_seats_left, fn_student_average, fn_gpa_from_average,
--           fn_course_id_by_code, fn_course_code_by_id,
--           fn_active_credits, fn_tuition
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE PACKAGE reg_util_pkg IS

    -- R6: score -> letter grade; NULL in, NULL out
    FUNCTION fn_letter_grade (p_score IN NUMBER)
        RETURN VARCHAR2;

    -- R5: nearest 0.5; NULL in, NULL out
    FUNCTION fn_round_score (p_score IN NUMBER)
        RETURN NUMBER;

    -- Full name, or 'Unknown student'
    FUNCTION fn_student_name (p_student_id IN students.student_id%TYPE)
        RETURN VARCHAR2;

    -- R3 support: max_students minus Active enrollments; NULL if no course
    FUNCTION fn_seats_left (p_course_id IN courses.course_id%TYPE)
        RETURN NUMBER;

    -- R7 support: average graded score to 2 dp; NULL if nothing graded
    FUNCTION fn_student_average (p_student_id IN students.student_id%TYPE)
        RETURN NUMBER;

    -- R7: average / divisor, rounded to 2 dp, capped
    FUNCTION fn_gpa_from_average (p_average IN NUMBER)
        RETURN NUMBER;

    -- Resolve a paper-form code to its course id; NULL if unknown
    FUNCTION fn_course_id_by_code (p_course_code IN courses.course_code%TYPE)
        RETURN courses.course_id%TYPE;

    -- Resolve a course id to its code for messages; NULL if unknown
    FUNCTION fn_course_code_by_id (p_course_id IN courses.course_id%TYPE)
        RETURN courses.course_code%TYPE;

    -- R10 support: credits of the student's Active enrollments
    FUNCTION fn_active_credits (p_student_id IN students.student_id%TYPE)
        RETURN NUMBER;

    -- R10: Active credits * rate
    FUNCTION fn_tuition (p_student_id IN students.student_id%TYPE)
        RETURN NUMBER;

END reg_util_pkg;
/


CREATE OR REPLACE PACKAGE BODY reg_util_pkg IS

    -- ---------------------------------------
    -- Purpose : converts a score to a letter grade
    -- Params  : p_score IN NUMBER
    -- Returns : A-F, or NULL when p_score is NULL
    -- Rules   : R6
    -- ---------------------------------------
    FUNCTION fn_letter_grade (p_score IN NUMBER)
        RETURN VARCHAR2
    IS
    BEGIN
        RETURN CASE
                   WHEN p_score IS NULL THEN NULL
                   WHEN p_score >= reg_constants_pkg.c_grade_a_min THEN 'A'
                   WHEN p_score >= reg_constants_pkg.c_grade_b_min THEN 'B'
                   WHEN p_score >= reg_constants_pkg.c_grade_c_min THEN 'C'
                   WHEN p_score >= reg_constants_pkg.c_grade_d_min THEN 'D'
                   ELSE 'F'
               END;
    END fn_letter_grade;

    -- ---------------------------------------
    -- Purpose : rounds a score to the nearest half point
    -- Params  : p_score IN NUMBER
    -- Returns : rounded value, or NULL when p_score is NULL
    -- Rules   : R5
    -- ---------------------------------------
    FUNCTION fn_round_score (p_score IN NUMBER)
        RETURN NUMBER
    IS
    BEGIN
        -- 87.3 / 0.5 = 174.6 -> ROUND 175 -> 87.5
        RETURN ROUND(p_score / reg_constants_pkg.c_score_step)
               * reg_constants_pkg.c_score_step;
    END fn_round_score;

    -- ---------------------------------------
    -- Purpose : returns a student's full name for messages
    -- Params  : p_student_id IN students.student_id%TYPE
    -- Returns : 'first last', or 'Unknown student'
    -- Rules   : none
    -- ---------------------------------------
    FUNCTION fn_student_name (p_student_id IN students.student_id%TYPE)
        RETURN VARCHAR2
    IS
        v_name VARCHAR2(100);
    BEGIN
        SELECT first_name || ' ' || last_name
        INTO   v_name
        FROM   students
        WHERE  student_id = p_student_id;

        RETURN v_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'Unknown student';
    END fn_student_name;

    -- ---------------------------------------
    -- Purpose : how many Active seats a course still has
    -- Params  : p_course_id IN courses.course_id%TYPE
    -- Returns : seats left, or NULL when the course does not exist
    -- Rules   : R3 support
    -- ---------------------------------------
    FUNCTION fn_seats_left (p_course_id IN courses.course_id%TYPE)
        RETURN NUMBER
    IS
        v_seats NUMBER;
    BEGIN
        SELECT c.max_students
               - (SELECT COUNT(*)
                  FROM   enrollments e
                  WHERE  e.course_id = c.course_id
                  AND    UPPER(e.status) =
                         UPPER(reg_constants_pkg.c_status_active))
        INTO   v_seats
        FROM   courses c
        WHERE  c.course_id = p_course_id;

        RETURN v_seats;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END fn_seats_left;

    -- ---------------------------------------
    -- Purpose : average of a student's graded scores
    -- Params  : p_student_id IN students.student_id%TYPE
    -- Returns : average to 2 dp, or NULL when nothing is graded
    -- Rules   : R7 support
    -- ---------------------------------------
    FUNCTION fn_student_average (p_student_id IN students.student_id%TYPE)
        RETURN NUMBER
    IS
        v_avg NUMBER;
    BEGIN
        SELECT ROUND(AVG(score), 2)
        INTO   v_avg
        FROM   enrollments
        WHERE  student_id = p_student_id
        AND    score IS NOT NULL;

        RETURN v_avg;   -- AVG over no rows is NULL by definition
    END fn_student_average;

    -- ---------------------------------------
    -- Purpose : applies the R7 formula to an average
    -- Params  : p_average IN NUMBER
    -- Returns : rounded and capped GPA, or NULL for a NULL average
    -- Rules   : R7
    -- ---------------------------------------
    FUNCTION fn_gpa_from_average (p_average IN NUMBER)
        RETURN NUMBER
    IS
    BEGIN
        IF p_average IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN LEAST(
                   ROUND(p_average / reg_constants_pkg.c_gpa_divisor, 2),
                   reg_constants_pkg.c_gpa_max);
    END fn_gpa_from_average;

    -- ---------------------------------------
    -- Purpose : resolves a course code to its id (code comparison
    --           ignores case because staff type codes by hand)
    -- Params  : p_course_code IN courses.course_code%TYPE
    -- Returns : course id, or NULL when no course has that code
    -- Rules   : none
    -- ---------------------------------------
    FUNCTION fn_course_id_by_code (p_course_code IN courses.course_code%TYPE)
        RETURN courses.course_id%TYPE
    IS
        v_course_id courses.course_id%TYPE;
    BEGIN
        SELECT MAX(course_id)
        INTO   v_course_id
        FROM   courses
        WHERE  UPPER(course_code) = UPPER(p_course_code);

        RETURN v_course_id;
    END fn_course_id_by_code;

    -- ---------------------------------------
    -- Purpose : resolves a course id to its code for messages
    -- Params  : p_course_id IN courses.course_id%TYPE
    -- Returns : course code, or NULL when the id does not exist
    -- Rules   : none
    -- ---------------------------------------
    FUNCTION fn_course_code_by_id (p_course_id IN courses.course_id%TYPE)
        RETURN courses.course_code%TYPE
    IS
        v_code courses.course_code%TYPE;
    BEGIN
        SELECT course_code
        INTO   v_code
        FROM   courses
        WHERE  course_id = p_course_id;

        RETURN v_code;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END fn_course_code_by_id;

    -- ---------------------------------------
    -- Purpose : sums the credits of a student's Active enrollments
    -- Params  : p_student_id IN students.student_id%TYPE
    -- Returns : total credits, 0 when the student has none
    -- Rules   : R10 support
    -- ---------------------------------------
    FUNCTION fn_active_credits (p_student_id IN students.student_id%TYPE)
        RETURN NUMBER
    IS
        v_credits NUMBER;
    BEGIN
        SELECT NVL(SUM(NVL(c.credits, 0)), 0)
        INTO   v_credits
        FROM   enrollments e
               JOIN courses c ON c.course_id = e.course_id
        WHERE  e.student_id = p_student_id
        AND    UPPER(e.status) = UPPER(reg_constants_pkg.c_status_active);

        RETURN v_credits;
    END fn_active_credits;

    -- ---------------------------------------
    -- Purpose : tuition for one student at the published rate
    -- Params  : p_student_id IN students.student_id%TYPE
    -- Returns : Active credits * rate, 0 when nothing is Active
    -- Rules   : R10
    -- ---------------------------------------
    FUNCTION fn_tuition (p_student_id IN students.student_id%TYPE)
        RETURN NUMBER
    IS
    BEGIN
        RETURN fn_active_credits(p_student_id)
               * reg_constants_pkg.c_tuition_per_credit;
    END fn_tuition;

END reg_util_pkg;
/


-- ---------------------------------------------------------------
-- Proof: every function works inside SQL on real rows
-- ---------------------------------------------------------------

-- R6 boundaries, including the NULL case.
SELECT 95   AS score, reg_util_pkg.fn_letter_grade(95)   AS grade FROM dual
UNION ALL
SELECT 90,   reg_util_pkg.fn_letter_grade(90)   FROM dual
UNION ALL
SELECT 89.5, reg_util_pkg.fn_letter_grade(89.5) FROM dual
UNION ALL
SELECT 80,   reg_util_pkg.fn_letter_grade(80)   FROM dual
UNION ALL
SELECT 70,   reg_util_pkg.fn_letter_grade(70)   FROM dual
UNION ALL
SELECT 60,   reg_util_pkg.fn_letter_grade(60)   FROM dual
UNION ALL
SELECT 59.5, reg_util_pkg.fn_letter_grade(59.5) FROM dual
UNION ALL
SELECT NULL, reg_util_pkg.fn_letter_grade(NULL) FROM dual;

-- R5 rounding: 87.3 -> 87.5, 91.2 -> 91, 87.75 -> 88.
SELECT 87.3  AS input_score, reg_util_pkg.fn_round_score(87.3)  AS rounded FROM dual
UNION ALL
SELECT 91.2,  reg_util_pkg.fn_round_score(91.2)  FROM dual
UNION ALL
SELECT 87.75, reg_util_pkg.fn_round_score(87.75) FROM dual
UNION ALL
SELECT NULL,  reg_util_pkg.fn_round_score(NULL)  FROM dual;

-- Seats left per course (R3 support).
SELECT c.course_code,
       c.max_students,
       reg_util_pkg.fn_seats_left(c.course_id) AS seats_left
FROM   courses c
ORDER  BY c.course_code;

-- Per-student view: name, average, R7 GPA, Active credits, tuition.
SELECT s.student_id,
       reg_util_pkg.fn_student_name(s.student_id)      AS student_name,
       reg_util_pkg.fn_student_average(s.student_id)   AS avg_score,
       reg_util_pkg.fn_gpa_from_average(
           reg_util_pkg.fn_student_average(s.student_id)) AS gpa_r7,
       reg_util_pkg.fn_active_credits(s.student_id)    AS credits,
       reg_util_pkg.fn_tuition(s.student_id)           AS tuition
FROM   students s
WHERE  s.student_id IN (1001, 1010, 1016, 1020, 1030, 1049)
ORDER  BY s.student_id;

-- Code <-> id resolution used by the two enroll versions.
SELECT reg_util_pkg.fn_course_id_by_code('CS101') AS cs101_id,
       reg_util_pkg.fn_course_id_by_code('cs202') AS cs202_id_lowercase,
       reg_util_pkg.fn_course_id_by_code('NOPE')  AS unknown_code,
       reg_util_pkg.fn_course_code_by_id(101)     AS course_101,
       reg_util_pkg.fn_course_code_by_id(999)     AS unknown_id
FROM   dual;

-- The package and its body must both be VALID.
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name = 'REG_UTIL_PKG'
ORDER  BY object_type;

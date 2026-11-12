-- ============================================================
-- File    : 02_functions.sql
-- Phase   : 1 - Helper functions
-- Author  : Marvin Sharangabo | ID: 29729
-- Course  : INSY 8311 - Database Development with PL/SQL
-- ============================================================

-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6, R9
-- Author  : Marvin Sharangabo | ID: 29729
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2
IS
    v_grade VARCHAR2(1);
BEGIN
    IF p_score IS NULL THEN
        v_grade := NULL;
    ELSIF p_score >= 90 THEN
        v_grade := 'A';
    ELSIF p_score >= 80 THEN
        v_grade := 'B';
    ELSIF p_score >= 70 THEN
        v_grade := 'C';
    ELSIF p_score >= 60 THEN
        v_grade := 'D';
    ELSE
        v_grade := 'F';
    END IF;

    RETURN v_grade;
END fn_letter_grade;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the first and last name of a student
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2, or 'Unknown student' if the ID does not exist
-- Rules   : R9
-- Author  : Marvin Sharangabo | ID: 29729
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2
IS
    v_name VARCHAR2(120);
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
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : seats still available in a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER (max_students minus Active enrollments),
--           or NULL if the course does not exist
-- Rules   : R3, R9
-- Author  : Marvin Sharangabo | ID: 29729
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER
IS
    v_max    courses.max_students%TYPE;
    v_active NUMBER;
BEGIN
    SELECT max_students
    INTO   v_max
    FROM   courses
    WHERE  course_id = p_course_id;

    SELECT COUNT(*)
    INTO   v_active
    FROM   enrollments
    WHERE  course_id = p_course_id
    AND    status    = 'Active';

    RETURN v_max - v_active;
EXCEPTION
    WHEN NO_DATA_FOUND THEN       -- the course does not exist
        RETURN NULL;
END fn_seats_left;
/

-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER (2 decimal places), or NULL if nothing is graded
-- Rules   : R7, R9
-- Author  : Marvin Sharangabo | ID: 29729
-- ===========================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    -- AVG gives NULL when the student has no graded course
    SELECT ROUND(AVG(score), 2)
    INTO   v_average
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    score IS NOT NULL;

    RETURN v_average;
END fn_student_average;
/

-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2 - 'OK', or the first rule that fails:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE', 'COURSE NOT FOUND',
--           'ALREADY ENROLLED', 'COURSE FULL', 'GPA TOO LOW'
-- Rules   : R1, R2, R3, R4, R9
-- Author  : Marvin Sharangabo | ID: 29729
-- ===========================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2
IS
    v_count       NUMBER;
    v_status      students.status%TYPE;
    v_gpa         students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
BEGIN
    -- 1. Does the student exist?
    SELECT COUNT(*) INTO v_count
    FROM   students
    WHERE  student_id = p_student_id;

    IF v_count = 0 THEN
        RETURN 'STUDENT NOT FOUND';
    END IF;

    -- 2. Is the student Active? (R1)
    SELECT status, gpa INTO v_status, v_gpa
    FROM   students
    WHERE  student_id = p_student_id;

    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- 3. Does the course exist?
    SELECT COUNT(*) INTO v_count
    FROM   courses
    WHERE  course_id = p_course_id;

    IF v_count = 0 THEN
        RETURN 'COURSE NOT FOUND';
    END IF;

    -- 4. Is the student already in this course? (R2)
    SELECT COUNT(*) INTO v_count
    FROM   enrollments
    WHERE  student_id = p_student_id
    AND    course_id  = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- 5. Is there a free seat? (R3, reuses fn_seats_left)
    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- 6. 500-level courses need a GPA of at least 3.0 (R4)
    --    The third character from the end is the first digit: CS501 -> 5
    SELECT course_code INTO v_course_code
    FROM   courses
    WHERE  course_id = p_course_id;

    IF SUBSTR(v_course_code, -3, 1) = '5' AND v_gpa < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- ------------------------------------------------------------
-- Proof: one SELECT that calls all five functions on real rows
-- ------------------------------------------------------------
SELECT e.enrollment_id,
       fn_student_name(e.student_id)             AS student_name,
       e.score,
       fn_letter_grade(e.score)                  AS letter_Grade,
       fn_student_average(e.student_id)          AS average_score,
       fn_seats_left(e.course_id)                AS seats_left,
       fn_can_enroll(e.student_id, e.course_id)  AS can_enroll
FROM   enrollments e
WHERE  e.enrollment_id <= 10
ORDER  BY e.enrollment_id;


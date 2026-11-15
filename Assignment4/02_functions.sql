-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6 (A >= 90, B >= 80, C >= 70, D >= 60, otherwise F)
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
)
RETURN VARCHAR2
IS
BEGIN
-- An ungraded enrollment has no letter grade
    IF p_score IS NULL THEN
        RETURN NULL;
-- Thresholds are checked from highest to lowest, so each
    -- ELSIF only needs the lower bound (e.g. 85 stops at >= 80)
    ELSIF p_score >= 90 THEN
        RETURN 'A';

    ELSIF p_score >= 80 THEN
        RETURN 'B';

    ELSIF p_score >= 70 THEN
        RETURN 'C';

    ELSIF p_score >= 60 THEN
        RETURN 'D';

    ELSE
        RETURN 'F';

    END IF;

END;
/

-- ===========================================
-- FUNCTION: fn_student_name
-- Purpose : returns the full name of a student (first name and
--           last name). Used in messages and reports.
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2 ('First Last'), or 'Unknown student' when
--           the ID does not exist
-- Rules   : none (supports the message built in pr_enroll_student, R8)
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_student_name VARCHAR2(100);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_student_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_student_name;

EXCEPTION
 -- No such student: return the agreed text instead of failing
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';

END;
/

-- ===========================================
-- FUNCTION: fn_seats_left
-- Purpose : number of free seats in a course
--           (max_students minus the number of Active enrollments)
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER, or NULL when the course does not exist.
--           A result of 0 (or less) means the course is full.
-- Rules   : R3
-- Author  : Icyiza Uwase Jessica| ID: 29759
-- ===========================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
)
RETURN NUMBER
IS
    v_max_students courses.max_students%TYPE;    -- capacity of the course
    v_active_count NUMBER;                       -- Active enrollments right now
BEGIN
    -- Step 1: capacity. If the course does not exist this raises
    -- NO_DATA_FOUND, handled below by returning NULL.
    SELECT max_students
    INTO v_max_students
    FROM courses
    WHERE course_id = p_course_id;

-- Step 2: only Active enrollments use a seat (R3)
    SELECT COUNT(*)
    INTO v_active_count
    FROM enrollments
    WHERE course_id = p_course_id
    AND status = 'Active';

    RETURN v_max_students - v_active_count;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;

END;
/
-- ===========================================
-- FUNCTION: fn_student_average
-- Purpose : average of a student's graded scores
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER rounded to 2 decimal places, or NULL when the
--           student has no graded enrollment
-- Rules   : R7 (the average that the GPA is calculated from)
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================

CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
)
RETURN NUMBER
IS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
    INTO v_average
    FROM enrollments
    WHERE student_id = p_student_id
    AND score IS NOT NULL;

    RETURN v_average;

END;
/
-- ===========================================
-- FUNCTION: fn_can_enroll
-- Purpose : checks whether a student may enroll in a course and
--           returns the first rule that fails
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : VARCHAR2: 'OK', or the first failing check in this order:
--           'STUDENT NOT FOUND', 'STUDENT NOT ACTIVE',
--           'COURSE NOT FOUND', 'ALREADY ENROLLED',
--           'COURSE FULL', 'GPA TOO LOW'
--           (VARCHAR2 and not BOOLEAN, so it can be used in SQL
--           and can say WHY the enrollment is refused)
-- Rules   : R1, R2, R3, R4
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ===========================================
 

CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id IN courses.course_id%TYPE
)
RETURN VARCHAR2
IS
    v_status students.status%TYPE;
    v_gpa students.gpa%TYPE;
    v_course_code courses.course_code%TYPE;
    v_count NUMBER;
BEGIN
    -- CHECK 1: Student existsInner block so NO_DATA_FOUND here
    -- returns a message and does not end the function silently.

    BEGIN
        SELECT status, gpa
        INTO v_status, v_gpa
        FROM students
        WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    -- CHECK 2: Student is Active

    IF v_status <> 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- CHECK 3: Course exists

    BEGIN
        SELECT course_code
        INTO v_course_code
        FROM courses
        WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- CHECK 4: Student is not already enrolled

    SELECT COUNT(*)
    INTO v_count
    FROM enrollments
    WHERE student_id = p_student_id
    AND course_id = p_course_id;

    IF v_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- CHECK 5: Course has available seats, Reuses fn_seats_left
    -- instead of repeating the counting logic.

    IF fn_seats_left(p_course_id) <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- CHECK 6: 500-level courses require GPA of 3.0

    IF SUBSTR(v_course_code, 3, 1) = '5'
       AND v_gpa < 3.0 THEN
        RETURN 'GPA TOO LOW';
    END IF;

    -- All checks passed

    RETURN 'OK';

END;
/
-- ==========================================================
-- TEST: call each function inside a SELECT on real rows
-- Purpose : proves that all five functions work from SQL.
-- Notes   : - CROSS JOIN pairs every student with every course;
--             ROWNUM <= 10 keeps the output to 10 rows.
--           - fn_letter_grade is fed with fn_student_average, so
--             it shows a letter (or NULL if nothing is graded).
-- Author  : Icyiza Uwase Jessica | ID: 29759
-- ==========================================================

SELECT
    s.student_id,
    fn_student_name(s.student_id) AS student_name,
    fn_student_average(s.student_id) AS average_score,
    fn_letter_grade(fn_student_average(s.student_id)) AS letter_grade,
    c.course_code,
    fn_seats_left(c.course_id) AS seats_left,
    fn_can_enroll(s.student_id, c.course_id) AS enrollment_status
FROM students s
CROSS JOIN courses c
WHERE ROWNUM <= 10;


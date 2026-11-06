-- ============================================================================
-- SCRIPT: 02_functions.sql
-- PHASE : Phase 1 - Helper Functions
-- ============================================================================

-- ============================================================================
-- FUNCTION: fn_letter_grade
-- Purpose : Converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6, R9
-- Author  : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2 AS
BEGIN
    CASE
        WHEN p_score IS NULL THEN
            RETURN NULL;
        WHEN p_score >= 90 THEN
            RETURN 'A';
        WHEN p_score >= 80 THEN
            RETURN 'B';
        WHEN p_score >= 70 THEN
            RETURN 'C';
        WHEN p_score >= 60 THEN
            RETURN 'D';
        ELSE
            RETURN 'F';
    END CASE;
END fn_letter_grade;
/

-- ============================================================================
-- FUNCTION: fn_student_name
-- Purpose : Returns student's first and last name or 'Unknown student'
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : VARCHAR2
-- Rules   : R9
-- Author  : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 AS
    v_fullName VARCHAR2(105);
BEGIN
    SELECT first_name || ' ' || last_name
      INTO v_fullName
      FROM students
     WHERE student_id = p_student_id;

    RETURN v_fullName;
EXCEPTION
    WHEN NO_DATA_FOUND THEN 
        RETURN 'Unknown student';
END fn_student_name;
/

-- ============================================================================
-- FUNCTION: fn_seats_left
-- Purpose : Computes max_students minus active enrollments for a course
-- Params  : p_course_id IN courses.course_id%TYPE
-- Returns : NUMBER, or NULL if course does not exist
-- Rules   : R3, R9
-- Author  : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER AS
    v_max_students       courses.max_students%TYPE;
    v_active_enrollments NUMBER;
BEGIN
    SELECT max_students 
      INTO v_max_students
      FROM courses 
     WHERE course_id = p_course_id;

    SELECT COUNT(enrollment_id) 
      INTO v_active_enrollments
      FROM enrollments 
     WHERE course_id = p_course_id 
       AND status = 'Active';

    RETURN v_max_students - v_active_enrollments;
EXCEPTION
    WHEN NO_DATA_FOUND THEN 
        RETURN NULL;
END fn_seats_left;
/

-- ============================================================================
-- FUNCTION: fn_student_average
-- Purpose : Returns average of student's graded scores rounded to 2 decimal places
-- Params  : p_student_id IN students.student_id%TYPE
-- Returns : NUMBER, or NULL if student has no graded courses
-- Rules   : R7, R9
-- Author  : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_student_average (
    p_student_id IN students.student_id%TYPE
) RETURN NUMBER AS
    v_average NUMBER;
BEGIN
    SELECT ROUND(AVG(score), 2)
      INTO v_average 
      FROM enrollments
     WHERE student_id = p_student_id
       AND score IS NOT NULL;
    
    RETURN v_average;
END fn_student_average;
/

-- ============================================================================
-- FUNCTION: fn_can_enroll
-- Purpose : Verifies business rules R1, R2, R3, R4 before enrolling
-- Params  : p_student_id IN students.student_id%TYPE
--           p_course_id  IN courses.course_id%TYPE
-- Returns : 'OK', or the first rule message that fails
-- Rules   : R1, R2, R3, R4, R9
-- Author  : [Hirwa Elysee]  ID: [29058]
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_can_enroll (
    p_student_id IN students.student_id%TYPE,
    p_course_id  IN courses.course_id%TYPE
) RETURN VARCHAR2 AS
    v_student_status students.status%TYPE;
    v_student_gpa    students.gpa%TYPE;
    v_course_code    courses.course_code%TYPE;
    v_enroll_count   NUMBER;
    v_seats          NUMBER;
BEGIN
    -- Check 1: Student Existence & Check 2: Active Status (R1)
    BEGIN
        SELECT status, gpa
          INTO v_student_status, v_student_gpa
          FROM students
         WHERE student_id = p_student_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'STUDENT NOT FOUND';
    END;

    IF v_student_status != 'Active' THEN
        RETURN 'STUDENT NOT ACTIVE';
    END IF;

    -- Check 3: Course Existence
    BEGIN
        SELECT course_code
          INTO v_course_code
          FROM courses
         WHERE course_id = p_course_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'COURSE NOT FOUND';
    END;

    -- Check 4: Duplicate Enrollment (R2)
    SELECT COUNT(*)
      INTO v_enroll_count
      FROM enrollments
     WHERE student_id = p_student_id
       AND course_id = p_course_id;

    IF v_enroll_count > 0 THEN
        RETURN 'ALREADY ENROLLED';
    END IF;

    -- Check 5: Capacity Check using fn_seats_left (R3)
    v_seats := fn_seats_left(p_course_id);
    IF v_seats <= 0 THEN
        RETURN 'COURSE FULL';
    END IF;

    -- Check 6: 500-level Course GPA Check >= 3.0 (R4)
    IF v_course_code LIKE '%5__' THEN
        IF v_student_gpa IS NULL OR v_student_gpa < 3.0 THEN
            RETURN 'GPA TOO LOW';
        END IF;
    END IF;

    RETURN 'OK';
END fn_can_enroll;
/

-- Verification SELECT: calls all 5 functions inside plain SQL
SELECT 
    c.course_code,
    fn_seats_left(c.course_id) AS remaining_seats,
    fn_student_name(1001) AS sample_student,
    fn_student_average(1001) AS student_avg,
    fn_letter_grade(fn_student_average(1001)) AS avg_grade,
    fn_can_enroll(1001, c.course_id) AS can_enroll_status
FROM courses c
WHERE c.course_id IN (101, 102);
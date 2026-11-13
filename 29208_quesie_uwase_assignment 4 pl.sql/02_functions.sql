-- ==========================================
-- Phase 1: Helper Functions
-- ==========================================

-- FUNCTION: fn_letter_grade
-- Purpose: converts a score to a letter grade
-- Params: p_score IN NUMBER
-- Returns: VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules: R6
CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
) RETURN VARCHAR2 IS
    v_grade VARCHAR2(2);
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
    END IF;

    IF p_score >= 90 THEN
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
END;
/

-- FUNCTION: fn_student_name
-- Purpose: Returns first and last name of a student.
-- Params: p_student_id IN NUMBER
-- Returns: VARCHAR2 ('Unknown student' if not found)
CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
) RETURN VARCHAR2 IS
    v_name VARCHAR2(100);
BEGIN
    SELECT first_name || ' ' || last_name 
    INTO v_name 
    FROM students 
    WHERE student_id = p_student_id;

    RETURN v_name;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
    WHEN OTHERS THEN
        RETURN 'Unknown student';
END;
/

-- FUNCTION: fn_seats_left
-- Purpose: Returns seats left in a course.
-- Params: p_course_id IN NUMBER
-- Returns: NUMBER
CREATE OR REPLACE FUNCTION fn_seats_left (
    p_course_id IN courses.course_id%TYPE
) RETURN NUMBER IS
    v_seats NUMBER;
BEGIN
    SELECT max_students - (
        SELECT COUNT(*) 
        FROM enrollments 
        WHERE course_id = p_course_id AND status = 'Active'
    ) 
    INTO v_seats 
    FROM courses 
    WHERE course_id = p_course_id;

    RETURN v_seats;
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN NULL;
END;
/
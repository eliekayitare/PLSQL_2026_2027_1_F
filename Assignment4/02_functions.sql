-- ===========================================
-- AUCA INSY 8311 - ASSIGNMENT 4
-- PHASE 1: HELPER FUNCTIONS
-- Student: Dushimimana Rukundo Bless
-- ID: 20251SEN476
-- ===========================================


-- 1. FUNCTION: fn_letter_grade
-- Purpose: Returns a letter grade based on a score.
-- Parameter: p_score IN NUMBER
-- Returns: VARCHAR2 (A, B, C, D, F, or NULL)
-- Rules: R6

CREATE OR REPLACE FUNCTION fn_letter_grade (
    p_score IN NUMBER
)
RETURN VARCHAR2
IS
BEGIN
    IF p_score IS NULL THEN
        RETURN NULL;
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


-- 2. FUNCTION: fn_student_name
-- Purpose: Returns a student's full name.
-- Parameter: p_student_id IN STUDENTS.STUDENT_ID%TYPE
-- Returns: VARCHAR2
-- Missing student: Returns 'Unknown student'.

CREATE OR REPLACE FUNCTION fn_student_name (
    p_student_id IN students.student_id%TYPE
)
RETURN VARCHAR2
IS
    v_full_name VARCHAR2(101);
BEGIN
    SELECT first_name || ' ' || last_name
    INTO v_full_name
    FROM students
    WHERE student_id = p_student_id;

    RETURN v_full_name;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        RETURN 'Unknown student';
END;
/
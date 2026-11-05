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



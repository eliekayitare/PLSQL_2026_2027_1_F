-- ===========================================
-- FUNCTION: fn_letter_grade
-- Purpose : converts a score to a letter grade
-- Params  : p_score IN NUMBER
-- Returns : VARCHAR2 (A-F), or NULL when p_score is NULL
-- Rules   : R6
-- Author  : Laure Inema Sentama | ID: 28954
-- ===========================================
CREATE OR REPLACE FUNCTION fn_letter_grade (
  p_score IN NUMBER
) RETURN VARCHAR2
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
END fn_letter_grade;
/


SELECT fn_letter_grade(90)   FROM dual;
SELECT fn_letter_grade(89.5) FROM dual;
SELECT fn_letter_grade(59.9) FROM dual;
SELECT fn_letter_grade(NULL) FROM dual;

SELECT enrollment_id, score, fn_letter_grade(score) AS computed, grade AS stored
FROM enrollments
WHERE score IS NOT NULL;
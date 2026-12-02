-- ===========================================
-- Phase 0: Setup and SQL Baseline
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;

PROMPT ============================================
PROMPT Phase 0: Setup and SQL Baseline
PROMPT ============================================
PROMPT

-- 0.1 (4 pts): Create ENROLLMENT_AUDIT table
PROMPT Creating ENROLLMENT_AUDIT table...

BEGIN
    EXECUTE IMMEDIATE 'DROP TABLE ENROLLMENT_AUDIT CASCADE CONSTRAINTS';
    DBMS_OUTPUT.PUT_LINE('Dropped existing ENROLLMENT_AUDIT table.');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -942 THEN
            RAISE;
        END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP SEQUENCE ENROLLMENT_AUDIT_SEQ';
    DBMS_OUTPUT.PUT_LINE('Dropped existing ENROLLMENT_AUDIT_SEQ sequence.');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -2289 THEN
            RAISE;
        END IF;
END;
/

CREATE TABLE ENROLLMENT_AUDIT (
    audit_id NUMBER PRIMARY KEY,
    enrollment_id NUMBER,
    student_id NUMBER,
    course_id NUMBER,
    action CHAR(1) CHECK (action IN ('I', 'U', 'D')),
    old_status VARCHAR2(20),
    new_status VARCHAR2(20),
    old_score NUMBER(5,2),
    new_score NUMBER(5,2),
    old_grade CHAR(1),
    new_grade CHAR(1),
    changed_by VARCHAR2(30) DEFAULT USER,
    changed_at TIMESTAMP DEFAULT SYSTIMESTAMP
);

CREATE SEQUENCE ENROLLMENT_AUDIT_SEQ
START WITH 1
INCREMENT BY 1
NOCACHE;

PROMPT ENROLLMENT_AUDIT table and sequence created successfully.
PROMPT

-- 0.2 (6 pts): SQL Baseline Queries
PROMPT ============================================
PROMPT Baseline Query 1: Grade Mismatches
PROMPT ============================================

SELECT 
    e.enrollment_id,
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_code,
    e.score,
    e.grade AS stored_grade,
    CASE 
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
    END AS correct_grade
FROM ENROLLMENTS e
JOIN STUDENTS s ON e.student_id = s.student_id
JOIN COURSES c ON e.course_id = c.course_id
WHERE e.score IS NOT NULL
AND e.grade != CASE 
    WHEN e.score >= 90 THEN 'A'
    WHEN e.score >= 80 THEN 'B'
    WHEN e.score >= 70 THEN 'C'
    WHEN e.score >= 60 THEN 'D'
    ELSE 'F'
END
ORDER BY e.enrollment_id;

PROMPT
PROMPT ============================================
PROMPT Baseline Query 2: Capacity Check
PROMPT ============================================

SELECT 
    c.course_code,
    c.course_name,
    c.max_students,
    COUNT(*) AS active_enrollments
FROM COURSES c
JOIN ENROLLMENTS e ON c.course_id = e.course_id
WHERE e.status = 'Active'
GROUP BY c.course_code, c.course_name, c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;

PROMPT If no rows returned, all courses are within capacity.
PROMPT

PROMPT ============================================
PROMPT Baseline Query 3: Formatting Check
PROMPT ============================================

SELECT 
    student_id,
    first_name,
    last_name,
    email,
    CASE 
        WHEN email != LOWER(email) THEN 'Email not lowercase'
        WHEN first_name != INITCAP(first_name) THEN 'First name not proper case'
        WHEN last_name != INITCAP(last_name) THEN 'Last name not proper case'
    END AS issue
FROM STUDENTS
WHERE email != LOWER(email)
   OR first_name != INITCAP(first_name)
   OR last_name != INITCAP(last_name)
ORDER BY student_id;

PROMPT
PROMPT ============================================
PROMPT Baseline queries completed
PROMPT Record the row counts for your README
PROMPT ============================================

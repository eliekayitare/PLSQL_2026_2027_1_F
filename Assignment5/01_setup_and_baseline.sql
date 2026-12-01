-- ===========================================
-- Phase 0: Setup and SQL Baseline
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;

-- 0.1 (3 pts): Log table setup
DECLARE
    v_table_exists NUMBER;
BEGIN
    -- Check if REGISTRAR_LOG exists
    SELECT COUNT(*) INTO v_table_exists
    FROM USER_TABLES
    WHERE TABLE_NAME = 'REGISTRAR_LOG';
    
    IF v_table_exists = 0 THEN
        -- Create the table
        EXECUTE IMMEDIATE '
            CREATE TABLE REGISTRAR_LOG (
                log_id NUMBER PRIMARY KEY,
                action VARCHAR2(30) NOT NULL,
                student_id NUMBER,
                course_id NUMBER,
                details VARCHAR2(400),
                logged_by VARCHAR2(50) DEFAULT USER,
                logged_at DATE DEFAULT SYSDATE
            )';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG table created.');
        
        -- Create sequence
        EXECUTE IMMEDIATE '
            CREATE SEQUENCE REGISTRAR_LOG_SEQ
            START WITH 1
            INCREMENT BY 1
            NOCACHE';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ sequence created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG table already exists.');
    END IF;
END;
/

-- 0.2 (7 pts): SQL Baseline Queries

PROMPT ============================================
PROMPT Baseline Query 1: Tuition for Students 1001-1010
PROMPT ============================================

SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    NVL(COUNT(CASE WHEN e.status = 'Active' THEN 1 END), 0) AS active_enrollments,
    NVL(SUM(CASE WHEN e.status = 'Active' THEN c.credits ELSE 0 END), 0) AS total_credits,
    NVL(SUM(CASE WHEN e.status = 'Active' THEN c.credits ELSE 0 END), 0) * 150000 AS tuition
FROM STUDENTS s
LEFT JOIN ENROLLMENTS e ON s.student_id = e.student_id
LEFT JOIN COURSES c ON e.course_id = c.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

PROMPT
PROMPT ============================================
PROMPT Baseline Query 2: Grade Distribution for Computer Science
PROMPT ============================================

SELECT 
    c.course_code,
    COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS A_count,
    COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS B_count,
    COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS C_count,
    COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS D_count,
    COUNT(CASE WHEN e.score < 60 THEN 1 END) AS F_count,
    COUNT(CASE WHEN e.score IS NULL THEN 1 END) AS ungraded
FROM COURSES c
LEFT JOIN ENROLLMENTS e ON c.course_id = e.course_id
WHERE c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

PROMPT
PROMPT ============================================
PROMPT Baseline Query 3: Current Standalone Functions and Procedures
PROMPT ============================================

SELECT 
    object_name,
    object_type,
    status
FROM USER_OBJECTS
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

PROMPT
PROMPT Setup and baseline queries completed successfully!

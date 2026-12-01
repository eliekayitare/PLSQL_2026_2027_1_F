-- ============================================================
-- SCRIPT: 01_setup_and_baseline.sql
-- PROJECT: Registrar Module 2.0 - Packages
-- AUTHOR: Mark Rwabuneza | ID: 28750
-- PHASE: 0 - Setup and SQL Baseline
-- ============================================================

SET SERVEROUTPUT ON;

-- ------------------------------------------------------------
-- Task 0.1: Idempotent Log Table and Sequence Setup
-- Checks USER_TABLES and USER_SEQUENCES first; creates them
-- via EXECUTE IMMEDIATE only if they do not already exist.
-- ------------------------------------------------------------
DECLARE
    v_table_cnt NUMBER;
    v_seq_cnt   NUMBER;
BEGIN
    -- Check if REGISTRAR_LOG exists
    SELECT COUNT(*)
    INTO v_table_cnt
    FROM user_tables
    WHERE table_name = 'REGISTRAR_LOG';

    IF v_table_cnt = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE registrar_log (
                log_id     NUMBER,
                action     VARCHAR2(30) NOT NULL,
                student_id NUMBER,
                course_id  NUMBER,
                details    VARCHAR2(400),
                logged_by  VARCHAR2(30) DEFAULT USER,
                logged_at  DATE DEFAULT SYSDATE,
                CONSTRAINT pk_registrar_log PRIMARY KEY (log_id),
                CONSTRAINT chk_log_action CHECK (
                    action IN (''ENROLL'', ''ENROLL_REJECTED'', ''SCORE'', ''SCORE_REJECTED'', ''GPA_UPDATE'')
                )
            )';
        DBMS_OUTPUT.PUT_LINE('Created table REGISTRAR_LOG.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists. Kept intact.');
    END IF;

    -- Check if REGISTRAR_LOG_SEQ exists
    SELECT COUNT(*)
    INTO v_seq_cnt
    FROM user_sequences
    WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_seq_cnt = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE SEQUENCE registrar_log_seq
                START WITH 1
                INCREMENT BY 1
                NOCACHE
                NOCYCLE';
        DBMS_OUTPUT.PUT_LINE('Created sequence REGISTRAR_LOG_SEQ.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists. Kept intact.');
    END IF;
END;
/

-- ------------------------------------------------------------
-- Task 0.2: SQL Baseline Queries
-- ------------------------------------------------------------

-- Baseline Query 1: Tuition Baseline (Students 1001 to 1010)
-- Displays full name, count of Active enrollments, total credits,
-- and tuition (credits * 150,000). Shows 0 if no enrollments.
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS student_name,
    COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
    NVL(SUM(CASE WHEN e.status = 'Active' THEN c.credits ELSE 0 END), 0) AS total_credits,
    NVL(SUM(CASE WHEN e.status = 'Active' THEN c.credits * 150000 ELSE 0 END), 0) AS total_tuition
FROM 
    students s
LEFT JOIN 
    enrollments e ON s.student_id = e.student_id
LEFT JOIN 
    courses c ON e.course_id = c.course_id
WHERE 
    s.student_id BETWEEN 1001 AND 1010
GROUP BY 
    s.student_id, 
    s.first_name, 
    s.last_name
ORDER BY 
    s.student_id ASC;


-- Baseline Query 2: Grade Distribution for Computer Science Courses
-- Calculates letter grades from numeric scores via CASE (Rule R6),
-- plus count of ungraded enrollments (score IS NULL).
SELECT 
    c.course_code,
    COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS grade_a,
    COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS grade_b,
    COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS grade_c,
    COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS grade_d,
    COUNT(CASE WHEN e.score < 60 THEN 1 END) AS grade_f,
    COUNT(CASE WHEN e.enrollment_id IS NOT NULL AND e.score IS NULL THEN 1 END) AS ungraded_count
FROM 
    courses c
LEFT JOIN 
    enrollments e ON c.course_id = e.course_id
WHERE 
    c.department = 'Computer Science'
GROUP BY 
    c.course_code
ORDER BY 
    c.course_code ASC;


-- Baseline Query 3: Current Standalone Objects
-- Lists existing FUNCTION and PROCEDURE objects in USER_OBJECTS
-- from Assignment 4 that will be retired in Phase 5.
SELECT 
    object_name,
    object_type,
    status
FROM 
    user_objects
WHERE 
    object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY 
    object_type, 
    object_name;
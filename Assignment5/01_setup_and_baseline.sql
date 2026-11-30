-- =============================================================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- PURPOSE : Phase 0 - Conditional REGISTRAR_LOG setup & SQL baseline queries
-- AUTHOR  : Mico Shingiro Abou Nasaire | ID: 20251SEN235
-- =============================================================================

SET SERVEROUTPUT ON;
SET LINESIZE 200;
SET PAGESIZE 100;

-- 0.1 Conditional creation of REGISTRAR_LOG and REGISTRAR_LOG_SEQ
DECLARE
    v_tbl_cnt NUMBER;
    v_seq_cnt NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_seq_cnt
    FROM USER_SEQUENCES
    WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_seq_cnt = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE REGISTRAR_LOG_SEQ START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists.');
    END IF;

    SELECT COUNT(*) INTO v_tbl_cnt
    FROM USER_TABLES
    WHERE table_name = 'REGISTRAR_LOG';

    IF v_tbl_cnt = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE REGISTRAR_LOG (
                log_id      NUMBER CONSTRAINT pk_registrar_log PRIMARY KEY,
                action      VARCHAR2(30) NOT NULL,
                student_id  NUMBER,
                course_id   NUMBER,
                details     VARCHAR2(400),
                logged_by   VARCHAR2(30) DEFAULT USER,
                logged_at   DATE DEFAULT SYSDATE,
                CONSTRAINT chk_log_action CHECK (
                    action IN (''ENROLL'', ''ENROLL_REJECTED'', ''SCORE'', ''SCORE_REJECTED'', ''GPA_UPDATE'')
                )
            )';
        DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists.');
    END IF;
END;
/

-- 0.2 Query 1: Tuition Baseline (Students 1001 to 1010)
SELECT 
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(CASE WHEN e.status = 'Active' THEN 1 END) AS active_enrollments,
    NVL(SUM(CASE WHEN e.status = 'Active' THEN c.credits ELSE 0 END), 0) AS total_credits,
    NVL(SUM(CASE WHEN e.status = 'Active' THEN c.credits ELSE 0 END), 0) * 150000 AS tuition_rwf
FROM STUDENTS s
LEFT JOIN ENROLLMENTS e ON s.student_id = e.student_id
LEFT JOIN COURSES c ON e.course_id = c.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- 0.2 Query 2: Grade Distribution for Computer Science Courses (Rule R6 via CASE)
SELECT 
    c.course_code,
    COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS grade_a,
    COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS grade_b,
    COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS grade_c,
    COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS grade_d,
    COUNT(CASE WHEN e.score < 60 THEN 1 END) AS grade_f,
    COUNT(CASE WHEN e.score IS NULL AND e.enrollment_id IS NOT NULL THEN 1 END) AS ungraded
FROM COURSES c
LEFT JOIN ENROLLMENTS e ON c.course_id = e.course_id
WHERE c.department = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

-- 0.2 Query 3: Current Standalone Functions and Procedures to be Replaced
SELECT object_name, object_type, status
FROM USER_OBJECTS
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
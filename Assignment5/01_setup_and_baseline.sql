
-- ============================================================
-- Assignment 5: Registrar Module 2.0 - Packages
-- Phase 0: Setup and Baseline
-- Student: Ismael Mugisha
-- Student ID: 20251SEN180
-- ============================================================

SET SERVEROUTPUT ON;
SET PAGESIZE 100;
SET LINESIZE 200;

-- ------------------------------------------------------------
-- 0.1 Verify REGISTRAR_LOG
-- Preserve existing table if present.
-- ------------------------------------------------------------

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM user_tables
    WHERE table_name = 'REGISTRAR_LOG';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE registrar_log (
                log_id NUMBER PRIMARY KEY,
                action VARCHAR2(30) NOT NULL
                    CHECK (action IN (
                        ''ENROLL'',
                        ''ENROLL_REJECTED'',
                        ''SCORE'',
                        ''SCORE_REJECTED'',
                        ''GPA_UPDATE''
                    )),
                student_id NUMBER,
                course_id NUMBER,
                details VARCHAR2(400),
                logged_by VARCHAR2(128) DEFAULT USER,
                logged_at DATE DEFAULT SYSDATE
            )';

        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists; preserved.');
    END IF;
END;
/

-- ------------------------------------------------------------
-- Verify or create REGISTRAR_LOG_SEQ
-- ------------------------------------------------------------

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM user_sequences
    WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE
            'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';

        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists; preserved.');
    END IF;
END;
/

-- ------------------------------------------------------------
-- 0.2 BASELINE REPORT 1: TUITION FOR STUDENTS 1001-1010
-- ------------------------------------------------------------

PROMPT
PROMPT ===== BASELINE 1: STUDENT TUITION =====

SELECT
    s.student_id,
    s.first_name || ' ' || s.last_name AS full_name,
    COUNT(e.enrollment_id) AS active_enrollments,
    NVL(SUM(c.credits), 0) AS total_credits,
    NVL(SUM(c.credits), 0) * 150000 AS tuition_rwf
FROM students s
LEFT JOIN enrollments e
    ON e.student_id = s.student_id
   AND e.status = 'Active'
LEFT JOIN courses c
    ON c.course_id = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- ------------------------------------------------------------
-- BASELINE REPORT 2: COMPUTER SCIENCE GRADE DISTRIBUTION
-- Grade is calculated from SCORE, not stored grade.
-- ------------------------------------------------------------

PROMPT
PROMPT ===== BASELINE 2: COMPUTER SCIENCE GRADE DISTRIBUTION =====

SELECT
    c.course_code,
    SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS grade_a,
    SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS grade_b,
    SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS grade_c,
    SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS grade_d,
    SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END) AS grade_f,
    SUM(CASE WHEN e.score IS NULL THEN 1 ELSE 0 END) AS ungraded
FROM courses c
LEFT JOIN enrollments e
    ON e.course_id = c.course_id
WHERE UPPER(c.department) = 'COMPUTER SCIENCE'
GROUP BY c.course_code
ORDER BY c.course_code;
-- ------------------------------------------------------------
-- BASELINE REPORT 3: EXISTING FUNCTIONS AND PROCEDURES
-- ------------------------------------------------------------

PROMPT
PROMPT ===== BASELINE 3: EXISTING FUNCTIONS AND PROCEDURES =====

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

PROMPT
PROMPT ===== PHASE 0 SCRIPT FINISHED =====






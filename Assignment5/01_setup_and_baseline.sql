-- ===========================================
-- FILE    : 01_setup_and_baseline.sql
-- Purpose : Phase 0 - conditional REGISTRAR_LOG setup + SQL baseline
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- Branch  : 29556_larissa_daniella_niyoyita_assignment5
-- ===========================================

SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

PROMPT ===== CONNECTION CHECK =====
SELECT USER,
       SYS_CONTEXT('USERENV', 'SERVICE_NAME') AS service_name
  FROM DUAL;

PROMPT ===== REQUIRED TABLES =====
SELECT TABLE_NAME
  FROM USER_TABLES
 WHERE TABLE_NAME IN ('STUDENTS', 'COURSES', 'ENROLLMENTS',
                      'EMPLOYEES', 'DEPARTMENTS', 'REGISTRAR_LOG');

-- 0.1 REGISTRAR_LOG and sequence (created only if missing)
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
      FROM USER_TABLES
     WHERE TABLE_NAME = 'REGISTRAR_LOG';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE REGISTRAR_LOG (
                log_id     NUMBER PRIMARY KEY,
                action     VARCHAR2(30) NOT NULL,
                student_id NUMBER,
                course_id  NUMBER,
                details    VARCHAR2(400),
                logged_by  VARCHAR2(30) DEFAULT USER,
                logged_at  DATE DEFAULT SYSDATE,
                CONSTRAINT chk_action CHECK (
                    action IN (''ENROLL'', ''ENROLL_REJECTED'', ''SCORE'',
                               ''SCORE_REJECTED'', ''GPA_UPDATE''))
            )';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists.');
    END IF;

    SELECT COUNT(*) INTO v_count
      FROM USER_SEQUENCES
     WHERE SEQUENCE_NAME = 'REGISTRAR_LOG_SEQ';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE REGISTRAR_LOG_SEQ START WITH 1 INCREMENT BY 1';
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists.');
    END IF;
END;
/

-- 0.2a TUITION BASELINE
PROMPT ===== TUITION BASELINE =====
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id)             AS active_enrollments,
       NVL(SUM(c.credits), 0)             AS total_credits,
       NVL(SUM(c.credits), 0) * 150000    AS tuition
  FROM students s
  LEFT JOIN enrollments e
    ON e.student_id = s.student_id AND e.status = 'Active'
  LEFT JOIN courses c
    ON c.course_id = e.course_id
 WHERE s.student_id BETWEEN 1001 AND 1010
 GROUP BY s.student_id, s.first_name, s.last_name
 ORDER BY s.student_id;

-- 0.2b GRADE DISTRIBUTION (CS courses)
PROMPT ===== GRADE DISTRIBUTION (CS) =====
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END)                  AS grade_a,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS grade_b,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS grade_c,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS grade_d,
       COUNT(CASE WHEN e.score < 60 THEN 1 END)                   AS grade_f,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL THEN 1 END)                AS ungraded
  FROM courses c
  LEFT JOIN enrollments e
    ON c.course_id = e.course_id
 WHERE c.department = 'Computer Science'
 GROUP BY c.course_id, c.course_code
 ORDER BY c.course_code;

-- 0.2c CURRENT OBJECTS
PROMPT ===== CURRENT FUNCTIONS AND PROCEDURES =====
SELECT OBJECT_NAME, OBJECT_TYPE, STATUS
  FROM USER_OBJECTS
 WHERE OBJECT_TYPE IN ('FUNCTION', 'PROCEDURE')
 ORDER BY OBJECT_TYPE, OBJECT_NAME;
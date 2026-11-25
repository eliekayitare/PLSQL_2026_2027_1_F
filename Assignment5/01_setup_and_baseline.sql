SET SERVEROUTPUT ON

-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql (Phase 0)
-- Purpose : makes sure REGISTRAR_LOG and REGISTRAR_LOG_SEQ exist
--           (keeps them if they are already there), then runs three
--           baseline queries: tuition, grade distribution and the
--           current standalone objects
-- Params  : none
-- Returns : none
-- Rules   : R6, R8, R10
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================

-- -------------------------------------------
-- 0.1 Log table and sequence (works in both cases)
-- -------------------------------------------
DECLARE
v_count NUMBER;
BEGIN
SELECT COUNT(*)
INTO v_count
FROM user_tables
WHERE table_name = 'REGISTRAR_LOG';

IF v_count = 0 THEN
EXECUTE IMMEDIATE q'[CREATE TABLE registrar_log (
log_id     NUMBER         CONSTRAINT pk_registrar_log PRIMARY KEY,
action     VARCHAR2(30)   NOT NULL,
student_id NUMBER,
course_id  NUMBER,
details    VARCHAR2(400),
logged_by  VARCHAR2(30)   DEFAULT USER,
logged_at  DATE           DEFAULT SYSDATE,
CONSTRAINT ck_registrar_log_action
CHECK (action IN ('ENROLL', 'ENROLL_REJECTED',
'SCORE', 'SCORE_REJECTED', 'GPA_UPDATE'))
)]';
DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG created.');
ELSE
DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists, kept as it is.');
END IF;

SELECT COUNT(*)
INTO v_count
FROM user_sequences
WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

IF v_count = 0 THEN
EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ created.');
ELSE
DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists, kept as it is.');
END IF;
END;
/

-- -------------------------------------------
-- 0.2 SQL baseline 
-- -------------------------------------------

-- Query 1: Tuition baseline for students 1001 to 1010
-- Students with no Active enrollments still appear, with 0.
SELECT s.student_id,
s.first_name || ' ' || s.last_name        AS full_name,
COUNT(e.enrollment_id)                   AS active_enrollments,
NVL(SUM(c.credits), 0)                   AS total_credits,
NVL(SUM(c.credits), 0) * 150000          AS tuition
FROM students s
LEFT JOIN enrollments e
ON e.student_id = s.student_id
AND e.status     = 'Active'
LEFT JOIN courses c
ON c.course_id = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- Query 2: Grade distribution of the Computer Science courses
-- Letters are worked out from the score with CASE (rule R6),
-- not taken from the stored grade.
SELECT c.course_code,
SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END)                  AS a_count,
SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS b_count,
SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS c_count,
SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS d_count,
SUM(CASE WHEN e.score < 60 THEN 1 ELSE 0 END)                   AS f_count,
SUM(CASE WHEN e.enrollment_id IS NOT NULL
AND e.score IS NULL THEN 1 ELSE 0 END)                 AS ungraded
FROM courses c
LEFT JOIN enrollments e
ON e.course_id = c.course_id
WHERE c.department = 'Computer Science'
GROUP BY c.course_id, c.course_code
ORDER BY c.course_code;

-- Query 3: Current functions and procedures (the objects the packages replace)
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
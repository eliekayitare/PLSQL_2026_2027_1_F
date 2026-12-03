-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql   (Phase 0)
-- Purpose : make sure REGISTRAR_LOG and its sequences exist, then run the
--           three SQL baseline queries used later to verify the packages.
-- Run as  : the lecturer user in XEPDB1
-- Author  : [Uwase cathy] | ID: [29078]
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

PROMPT ===== 0.1 Log table, log sequence and enrollment sequence =====

-- Each object is created ONLY when it is missing, so the script works
-- whether or not Assignment 4 already created them.
DECLARE
  v_count NUMBER;
  v_start NUMBER;
BEGIN
  -- REGISTRAR_LOG table
  SELECT COUNT(*) INTO v_count FROM user_tables WHERE table_name = 'REGISTRAR_LOG';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE registrar_log (
        log_id     NUMBER         PRIMARY KEY,
        action     VARCHAR2(30)   NOT NULL
                   CONSTRAINT ck_registrar_log_action CHECK
                   (action IN (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',
                               ''SCORE_REJECTED'',''GPA_UPDATE'')),
        student_id NUMBER,
        course_id  NUMBER,
        details    VARCHAR2(400),
        logged_by  VARCHAR2(50)   DEFAULT USER,
        logged_at  DATE           DEFAULT SYSDATE
      )';
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists - kept as it is.');
  END IF;

  -- REGISTRAR_LOG_SEQ sequence
  SELECT COUNT(*) INTO v_count FROM user_sequences WHERE sequence_name = 'REGISTRAR_LOG_SEQ';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists - kept as it is.');
  END IF;

  -- ENROLLMENT_SEQ sequence (used by registrar_pkg to number new enrollments)
  SELECT COUNT(*) INTO v_count FROM user_sequences WHERE sequence_name = 'ENROLLMENT_SEQ';
  IF v_count = 0 THEN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_start FROM enrollments;
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_seq START WITH ' || v_start ||
                      ' INCREMENT BY 1 NOCACHE';
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_SEQ created, starting at ' || v_start);
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_SEQ already exists - kept as it is.');
  END IF;
END;
/

-- Show the structure of the log table
SELECT column_name, data_type, data_length, nullable, data_default
FROM   user_tab_columns
WHERE  table_name = 'REGISTRAR_LOG'
ORDER  BY column_id;

PROMPT ===== 0.2 SQL baseline =====

PROMPT --- Baseline 1: tuition for students 1001-1010 (rule R10) ---
SELECT s.student_id,
       s.first_name || ' ' || s.last_name        AS full_name,
       COUNT(e.enrollment_id)                    AS active_enrollments,
       NVL(SUM(c.credits), 0)                    AS total_credits,
       NVL(SUM(c.credits), 0) * 150000           AS tuition_rwf
FROM   students s
       LEFT JOIN enrollments e ON e.student_id = s.student_id
                              AND e.status = 'Active'
       LEFT JOIN courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY s.student_id;

PROMPT --- Baseline 2: grade distribution of Computer Science courses (rule R6) ---
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90                    THEN 1 END) AS a_count,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90   THEN 1 END) AS b_count,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80   THEN 1 END) AS c_count,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70   THEN 1 END) AS d_count,
       COUNT(CASE WHEN e.score <  60                    THEN 1 END) AS f_count,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL                  THEN 1 END) AS ungraded
FROM   courses c
       LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE  c.department = 'Computer Science'
GROUP  BY c.course_id, c.course_code
ORDER  BY c.course_code;

PROMPT --- Baseline 3: current standalone functions and procedures ---
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;

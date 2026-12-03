-- =====================================================================
-- FILE   : 01_setup_and_baseline.sql
-- PHASE  : 0 - Setup and SQL baseline
-- COURSE : INSY 8311 - Database Development with PL/SQL (Assignment 5)
-- Author : isingizwe hugue christopher ID: 28541
-- Run as : lecturer user, XEPDB1
-- =====================================================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- ---------------------------------------------------------------------
-- 0.1  Log table and sequence (create ONLY when missing, so the script
--      works whether or not Assignment 4 already created them)
-- ---------------------------------------------------------------------
DECLARE
  v_count NUMBER;
BEGIN
  -- Table REGISTRAR_LOG
  SELECT COUNT(*) INTO v_count
  FROM   user_tables
  WHERE  table_name = 'REGISTRAR_LOG';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE registrar_log (
        log_id     NUMBER         CONSTRAINT pk_registrar_log PRIMARY KEY,
        action     VARCHAR2(30)   NOT NULL
                   CONSTRAINT ck_registrar_log_action
                   CHECK (action IN (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',
                                     ''SCORE_REJECTED'',''GPA_UPDATE'')),
        student_id NUMBER,
        course_id  NUMBER,
        details    VARCHAR2(400),
        logged_by  VARCHAR2(30)   DEFAULT USER,
        logged_at  DATE           DEFAULT SYSDATE
      )';
    DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists - kept as is.');
  END IF;

  -- Sequence REGISTRAR_LOG_SEQ
  SELECT COUNT(*) INTO v_count
  FROM   user_sequences
  WHERE  sequence_name = 'REGISTRAR_LOG_SEQ';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
    DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists - kept as is.');
  END IF;
END;
/

-- Evidence: structure of the log table
DESC registrar_log

-- ---------------------------------------------------------------------
-- 0.2  SQL baseline (keep these outputs: later phases are compared to them)
-- ---------------------------------------------------------------------

-- Query 1: TUITION BASELINE (students 1001-1010)
--   Students with no Active enrollments show 0 (LEFT JOINs + NVL).
--   Tuition = total credits * 150,000 (R10)
COLUMN full_name FORMAT A28
SELECT s.student_id,
       s.first_name || ' ' || s.last_name        AS full_name,
       COUNT(e.enrollment_id)                    AS active_enrollments,
       NVL(SUM(c.credits), 0)                    AS total_credits,
       NVL(SUM(c.credits), 0) * 150000           AS tuition
FROM   students s
       LEFT JOIN enrollments e ON e.student_id = s.student_id
                              AND e.status = 'Active'
       LEFT JOIN courses c     ON c.course_id = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY s.student_id;

-- Query 2: GRADE DISTRIBUTION for every Computer Science course
--   Letter calculated from the SCORE with CASE (R6), not from the stored grade.
--   "ungraded" = enrollments whose score is NULL.
SELECT c.course_code,
       SUM(CASE WHEN g.letter = 'A' THEN 1 ELSE 0 END) AS a_count,
       SUM(CASE WHEN g.letter = 'B' THEN 1 ELSE 0 END) AS b_count,
       SUM(CASE WHEN g.letter = 'C' THEN 1 ELSE 0 END) AS c_count,
       SUM(CASE WHEN g.letter = 'D' THEN 1 ELSE 0 END) AS d_count,
       SUM(CASE WHEN g.letter = 'F' THEN 1 ELSE 0 END) AS f_count,
       SUM(CASE WHEN g.enrollment_id IS NOT NULL
                 AND g.letter IS NULL THEN 1 ELSE 0 END) AS ungraded
FROM   courses c
       LEFT JOIN (SELECT e.enrollment_id,
                         e.course_id,
                         CASE WHEN e.score IS NULL THEN NULL
                              WHEN e.score >= 90   THEN 'A'
                              WHEN e.score >= 80   THEN 'B'
                              WHEN e.score >= 70   THEN 'C'
                              WHEN e.score >= 60   THEN 'D'
                              ELSE 'F'
                         END AS letter
                  FROM   enrollments e) g
              ON g.course_id = c.course_id
WHERE  c.department LIKE 'Computer%'
GROUP  BY c.course_code
ORDER  BY c.course_code;

-- Query 3: CURRENT OBJECTS (what the packages will replace)
COLUMN object_name FORMAT A30
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;
 /*
SCRIPT : 01_setup_and_baseline.sql
Purpose: create REGISTRAR_LOG and REGISTRAR_LOG_SEQ, and capture SQL baselines
Author : Tuyumvire Elissa  ID: 29736
*/

SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ============================================================================
-- 0.1 Setup for REGISTRAR_LOG and REGISTRAR_LOG_SEQ
-- ============================================================================
DECLARE
    v_table_cnt NUMBER := 0;
    v_seq_cnt   NUMBER := 0;
BEGIN
    SELECT COUNT(*)
      INTO v_table_cnt
      FROM user_tables
     WHERE table_name = 'REGISTRAR_LOG';

    IF v_table_cnt = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE registrar_log (
                log_id     NUMBER PRIMARY KEY,
                action     VARCHAR2(30) NOT NULL
                           CHECK (action IN (''ENROLL'', ''ENROLL_REJECTED'', ''SCORE'', ''SCORE_REJECTED'', ''GPA_UPDATE'')),
                student_id NUMBER,
                course_id  NUMBER,
                details    VARCHAR2(400),
                logged_by  VARCHAR2(50) DEFAULT USER,
                logged_at  DATE DEFAULT SYSDATE
            )';
        DBMS_OUTPUT.PUT_LINE('Created table REGISTRAR_LOG.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists - kept intact.');
    END IF;

    SELECT COUNT(*)
      INTO v_seq_cnt
      FROM user_sequences
     WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_seq_cnt = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('Created sequence REGISTRAR_LOG_SEQ.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists - kept intact.');
    END IF;
END;
/

-- ============================================================================
-- 0.2a Tuition Baseline (Students 1001 to 1010)
-- ============================================================================
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id) AS active_enrollments,
       NVL(SUM(c.credits), 0) AS total_credits,
       NVL(SUM(c.credits), 0) * 150000 AS tuition_rwf
  FROM students s
  LEFT JOIN enrollments e
    ON s.student_id = e.student_id
   AND e.status = 'Active'
  LEFT JOIN courses c
    ON e.course_id = c.course_id
 WHERE s.student_id BETWEEN 1001 AND 1010
 GROUP BY s.student_id, s.first_name, s.last_name
 ORDER BY s.student_id;

-- ============================================================================
-- 0.2b Grade Distribution Baseline (Computer Science Courses, Rule R6 via CASE)
-- ============================================================================
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS grade_a,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS grade_b,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS grade_c,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS grade_d,
       COUNT(CASE WHEN e.score < 60 THEN 1 END) AS grade_f,
       COUNT(CASE WHEN e.score IS NULL THEN 1 END) AS ungraded
  FROM courses c
  LEFT JOIN enrollments e
    ON c.course_id = e.course_id
 WHERE c.course_code LIKE 'CS%'
 GROUP BY c.course_code
 ORDER BY c.course_code;

-- ============================================================================
-- 0.2c Current Standalone Objects Baseline
-- ============================================================================
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;
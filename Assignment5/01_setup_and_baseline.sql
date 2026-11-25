-- ============================================================================
-- FILE: 01_setup_and_baseline.sql
-- Purpose: Ensure REGISTRAR_LOG & sequence exist; capture SQL baseline queries
-- Author: Dushimimana Rukundo Bless | ID: 20251SEN476
-- ============================================================================

SET SERVEROUTPUT ON;

-- 0.1 Create REGISTRAR_LOG and REGISTRAR_LOG_SEQ only if they do not exist
DECLARE
    v_tbl_count NUMBER;
    v_seq_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_tbl_count
      FROM user_tables
     WHERE table_name = 'REGISTRAR_LOG';

    IF v_tbl_count = 0 THEN
        EXECUTE IMMEDIATE '
            CREATE TABLE registrar_log (
                log_id     NUMBER PRIMARY KEY,
                action     VARCHAR2(30) NOT NULL CHECK (action IN (
                               ''ENROLL'', ''ENROLL_REJECTED'', ''SCORE'', 
                               ''SCORE_REJECTED'', ''GPA_UPDATE''
                           )),
                student_id NUMBER,
                course_id  NUMBER,
                details    VARCHAR2(400),
                logged_by  VARCHAR2(50) DEFAULT USER,
                logged_at  DATE DEFAULT SYSDATE
            )';
        DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists.');
    END IF;

    SELECT COUNT(*) INTO v_seq_count
      FROM user_sequences
     WHERE sequence_name = 'REGISTRAR_LOG_SEQ';

    IF v_seq_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
        DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ created.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists.');
    END IF;
END;
/

-- 0.2a Tuition Baseline (Students 1001 to 1010)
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

-- 0.2b Grade Distribution for Computer Science Courses (Calculated via CASE per R6)
SELECT c.course_code,
       c.course_name,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS grade_a,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS grade_b,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS grade_c,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS grade_d,
       COUNT(CASE WHEN e.score < 60 THEN 1 END) AS grade_f,
       COUNT(CASE WHEN e.score IS NULL AND e.enrollment_id IS NOT NULL THEN 1 END) AS ungraded
  FROM courses c
  LEFT JOIN enrollments e
    ON c.course_id = e.course_id
 WHERE UPPER(c.department) = 'COMPUTER SCIENCE'
    OR c.course_code LIKE 'CS%'
 GROUP BY c.course_code, c.course_name
 ORDER BY c.course_code;

-- 0.2c Current Standalone Functions and Procedures in Schema
SELECT object_name,
       object_type,
       status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;
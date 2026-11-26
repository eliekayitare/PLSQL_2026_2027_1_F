-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql (Phase 0)
-- Purpose : make sure the log table exists, then record SQL baselines
-- Author  : [Your Name] | ID: [Your ID]
-- ASSUMED SCHEMA (adjust if yours differs):
--   STUDENTS(student_id, first_name, last_name, status, gpa)
--   COURSES(course_id, course_code, course_name, credits, max_students, semester, department_id)
--   DEPARTMENTS(department_id, department_name)
--   ENROLLMENTS(enrollment_id, student_id, course_id, score, grade, status)
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200

-- 0.1 Log table + sequence (works whether or not they already exist)
DECLARE
  v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM user_tables WHERE table_name = 'REGISTRAR_LOG';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE q'[CREATE TABLE registrar_log (
      log_id     NUMBER PRIMARY KEY,
      action     VARCHAR2(30) NOT NULL
                 CONSTRAINT chk_reglog_action CHECK (action IN
                 ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE')),
      student_id NUMBER,
      course_id  NUMBER,
      details    VARCHAR2(400),
      logged_by  VARCHAR2(60) DEFAULT USER,
      logged_at  DATE DEFAULT SYSDATE)]';
  END IF;
  SELECT COUNT(*) INTO v_cnt FROM user_sequences WHERE sequence_name = 'REGISTRAR_LOG_SEQ';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
  END IF;
END;
/

-- 0.2a Tuition baseline (students with no enrollments show 0)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name        AS full_name,
       COUNT(e.enrollment_id)                    AS active_enrollments,
       NVL(SUM(c.credits), 0)                    AS total_credits,
       NVL(SUM(c.credits), 0) * 150000           AS tuition_rwf
FROM   students s
LEFT JOIN enrollments e ON e.student_id = s.student_id AND e.status = 'Active'
LEFT JOIN courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY s.student_id;

-- 0.2b Grade distribution for Computer Science courses (from the score, via CASE)
SELECT c.course_code,
       SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END)                  AS a_count,
       SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS b_count,
       SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS c_count,
       SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS d_count,
       SUM(CASE WHEN e.score <  60 THEN 1 ELSE 0 END)                  AS f_count,
       SUM(CASE WHEN e.enrollment_id IS NOT NULL AND e.score IS NULL THEN 1 ELSE 0 END) AS ungraded
FROM   courses c
JOIN   departments d ON d.department_id = c.department_id
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE  d.department_name = 'Computer Science'
GROUP  BY c.course_code
ORDER  BY c.course_code;

-- 0.2c Current standalone objects (the ones the packages replace)
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION','PROCEDURE')
ORDER  BY object_type, object_name;

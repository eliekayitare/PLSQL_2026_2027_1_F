NAMES:UWASE QUESIE
ID:29208

-- ===================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Purpose : Phase 0 - Setup log table and baseline queries
-- Author  : [Your Name] | ID: [Your ID]
-- ===================================

SET SERVEROUTPUT ON;

-- 0.1 Log Table Setup
DECLARE
  v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM user_tables WHERE table_name = 'REGISTRAR_LOG';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE registrar_log (
        log_id     NUMBER PRIMARY KEY,
        action     VARCHAR2(30) NOT NULL,
        student_id NUMBER,
        course_id  NUMBER,
        details    VARCHAR2(400),
        logged_by  VARCHAR2(30) DEFAULT USER,
        logged_at  DATE DEFAULT SYSDATE,
        CONSTRAINT chk_reg_log_action CHECK (action IN
          ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE'))
      )]';
  END IF;

  SELECT COUNT(*) INTO v_cnt FROM user_sequences WHERE sequence_name = 'REGISTRAR_LOG_SEQ';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
  END IF;
END;
/

-- Ensure COURSES has department_id (required for Phase 4 reports)
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE courses ADD (department_id NUMBER)';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -1430 THEN RAISE; END IF; -- Ignore if column already exists
END;
/

-- 0.2 Baseline Queries
-- Query 1: Tuition Baseline
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id) AS active_enrollments,
       NVL(SUM(c.credits), 0) AS total_credits,
       NVL(SUM(c.credits), 0) * 150000 AS tuition
FROM students s
LEFT JOIN enrollments e ON e.student_id = s.student_id AND e.status = 'Active'
LEFT JOIN courses c ON c.course_id = e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id, s.first_name, s.last_name
ORDER BY s.student_id;

-- Query 2: Grade Distribution
SELECT c.course_code,
       SUM(CASE WHEN e.score >= 90 THEN 1 ELSE 0 END) AS a_cnt,
       SUM(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 ELSE 0 END) AS b_cnt,
       SUM(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 ELSE 0 END) AS c_cnt,
       SUM(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 ELSE 0 END) AS d_cnt,
       SUM(CASE WHEN e.score < 60  THEN 1 ELSE 0 END) AS f_cnt,
       SUM(CASE WHEN e.score IS NULL THEN 1 ELSE 0 END) AS ungraded
FROM courses c
JOIN departments d ON d.department_id = c.department_id
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE d.department_name = 'Computer Science'
GROUP BY c.course_code
ORDER BY c.course_code;

-- Query 3: Current Objects
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION','PROCEDURE')
ORDER BY object_type, object_name;
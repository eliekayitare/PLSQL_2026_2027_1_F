-- ASSIGNMENT 5 WORK
-- Names: Niyokwozogorwa Carmel
-- Student ID: 29559
-- ============================================
-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Purpose : Phase 0 - log table setup and SQL baseline
-- Author  : Carmel Niyokwozogorwa | ID: 29559
-- ===========================================
SET SERVEROUTPUT ON;

-- PHASE 0.1 
-- ==========================================
SET SERVEROUTPUT ON
-- ---------- Phase 0.1: log table and sequence ----------
DECLARE
  v_count NUMBER;
BEGIN
  -- Sequence
  SELECT COUNT(*) INTO v_count FROM   user_sequences
  WHERE  sequence_name = 'REGISTRAR_LOG_SEQ';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
    DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists - kept.');
  END IF;
  -- Table
  SELECT COUNT(*) INTO v_count FROM   user_tables
  WHERE  table_name = 'REGISTRAR_LOG';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE '
    CREATE TABLE registrar_log (log_id NUMBER PRIMARY KEY,action VARCHAR2(30) NOT NULL
    CHECK (action IN (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',''SCORE_REJECTED'',''GPA_UPDATE'')),
  student_id NUMBER,course_id  NUMBER,details    VARCHAR2(400),
logged_by  VARCHAR2(30) DEFAULT USER,logged_at  DATE DEFAULT SYSDATE)';
    DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists - kept.');
  END IF;
END;
/
-- -------------------------------------------
-- 0.2a Tuition baseline (students 1001 to 1010)
-- Only Active enrollments count (R10)
-- -------------------------------------------
select s.student_id,s.first_name || ' ' || s.last_name as full_name,
count(e.enrollment_id) as active_enrollments,
nvl(sum(c.credits), 0) as total_credits,
nvl(sum(c.credits), 0) * 150000 as tuition
from students s left join enrollments e on e.student_id = s.student_id
and e.status = 'Active'
left join courses c on c.course_id = e.course_id
where s.student_id between 1001 and 1010
group by s.student_id, s.first_name, s.last_name
order by s.student_id;
-- -------------------------------------------
-- 0.2b Grade distribution for Computer Science courses (R6)
-- -------------------------------------------
SELECT c.course_code,
COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS a_count,
COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS b_count,
COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS c_count,
COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS d_count,
COUNT(CASE WHEN e.score < 60 THEN 1 END) AS f_count,
COUNT(e.enrollment_id) - COUNT(e.score) AS ungraded
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE c.department = 'Computer Science' GROUP BY c.course_code
ORDER BY c.course_code;
-- -------------------------------------------
-- 0.2c Standalone functions/procedures (to be replaced)
-- -------------------------------------------
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;
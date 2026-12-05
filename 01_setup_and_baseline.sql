SET SERVEROUTPUT ON
SET LINESIZE 180
COLUMN object_name FORMAT A28
COLUMN object_type FORMAT A16
-- Phase 0: create logging objects only when absent.
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM user_tables WHERE table_name = 'REGISTRAR_LOG';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE q'[CREATE TABLE registrar_log (
      log_id NUMBER PRIMARY KEY, action VARCHAR2(30) NOT NULL,
      student_id NUMBER, course_id NUMBER, details VARCHAR2(400),
      logged_by VARCHAR2(30) DEFAULT USER, logged_at DATE DEFAULT SYSDATE,
      CONSTRAINT chk_registrar_log_action CHECK (action IN
        ('ENROLL','ENROLL_REJECTED','SCORE','SCORE_REJECTED','GPA_UPDATE')))]';
  END IF;
  SELECT COUNT(*) INTO v_count FROM user_sequences WHERE sequence_name = 'REGISTRAR_LOG_SEQ';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
  END IF;
END;
/
PROMPT === Tuition baseline: 1001-1010 ===
SELECT s.student_id, s.first_name || ' ' || s.last_name AS student_name,
       COUNT(e.enrollment_id) AS active_enrollments,
       NVL(SUM(c.credits),0) AS total_credits,
       NVL(SUM(c.credits),0)*150000 AS tuition_rwf
FROM students s
LEFT JOIN enrollments e ON e.student_id=s.student_id AND e.status='Active'
LEFT JOIN courses c ON c.course_id=e.course_id
WHERE s.student_id BETWEEN 1001 AND 1010
GROUP BY s.student_id,s.first_name,s.last_name ORDER BY s.student_id;

PROMPT === Computer Science grade baseline ===
SELECT c.course_code,
 SUM(CASE WHEN e.score>=90 THEN 1 ELSE 0 END) AS a_count,
 SUM(CASE WHEN e.score>=80 AND e.score<90 THEN 1 ELSE 0 END) AS b_count,
 SUM(CASE WHEN e.score>=70 AND e.score<80 THEN 1 ELSE 0 END) AS c_count,
 SUM(CASE WHEN e.score>=60 AND e.score<70 THEN 1 ELSE 0 END) AS d_count,
 SUM(CASE WHEN e.score<60 THEN 1 ELSE 0 END) AS f_count,
 SUM(CASE WHEN e.enrollment_id IS NOT NULL AND e.score IS NULL THEN 1 ELSE 0 END) AS ungraded
FROM courses c LEFT JOIN enrollments e ON e.course_id=c.course_id
WHERE c.department='Computer Science'
GROUP BY c.course_code ORDER BY c.course_code;

PROMPT === Standalone objects before retirement ===
SELECT object_name,object_type,status FROM user_objects
WHERE object_type IN ('FUNCTION','PROCEDURE') ORDER BY object_type,object_name;

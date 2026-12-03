-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql (Phase 0)
-- Purpose : log table + sequence (only if missing) and 3 baseline queries
-- Author  : [Umuhire Kevine] | ID: [28877]
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- 0.1 REGISTRAR_LOG and REGISTRAR_LOG_SEQ: create only when missing
DECLARE
   v_count NUMBER;
BEGIN
   SELECT COUNT(*) INTO v_count FROM user_tables WHERE table_name = 'REGISTRAR_LOG';
   IF v_count = 0 THEN
      EXECUTE IMMEDIATE '
         CREATE TABLE registrar_log (
            log_id     NUMBER PRIMARY KEY,
            action     VARCHAR2(30) NOT NULL
                       CHECK (action IN (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',
                                         ''SCORE_REJECTED'',''GPA_UPDATE'')),
            student_id NUMBER,
            course_id  NUMBER,
            details    VARCHAR2(400),
            logged_by  VARCHAR2(30) DEFAULT USER,
            logged_at  DATE DEFAULT SYSDATE)';
      DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG created');
   ELSE
      DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG already exists - kept');
   END IF;

   SELECT COUNT(*) INTO v_count FROM user_sequences WHERE sequence_name = 'REGISTRAR_LOG_SEQ';
   IF v_count = 0 THEN
      EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
      DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ created');
   ELSE
      DBMS_OUTPUT.PUT_LINE('REGISTRAR_LOG_SEQ already exists - kept');
   END IF;
END;
/

-- 0.2a Tuition baseline (plain SQL; 150000 is typed here because the
-- constants package does not exist yet at this point)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS student_name,
       COUNT(e.enrollment_id)             AS active_enrollments,
       NVL(SUM(c.credits), 0)             AS total_credits,
       NVL(SUM(c.credits), 0) * 150000    AS tuition
  FROM students s
  LEFT JOIN enrollments e ON e.student_id = s.student_id AND e.status = 'Active'
  LEFT JOIN courses c     ON c.course_id  = e.course_id
 WHERE s.student_id BETWEEN 1001 AND 1010
 GROUP BY s.student_id, s.first_name, s.last_name
 ORDER BY s.student_id;

-- 0.2b Grade distribution for Computer Science (R6 via CASE on the score)
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END)                  AS a,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS b,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS c,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS d,
       COUNT(CASE WHEN e.score <  60 THEN 1 END)                  AS f,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL THEN 1 END)                AS ungraded
  FROM courses c
  LEFT JOIN enrollments e ON e.course_id = c.course_id
 WHERE c.department = 'Computer Science'
 GROUP BY c.course_code
 ORDER BY c.course_code;

-- 0.2c Current standalone objects (the ones the packages will replace)
SELECT object_name, object_type, status
  FROM user_objects
 WHERE object_type IN ('FUNCTION', 'PROCEDURE')
 ORDER BY object_type, object_name;

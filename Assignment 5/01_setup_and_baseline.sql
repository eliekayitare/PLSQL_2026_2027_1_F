-- =====================================================
-- Assignment 5 - Phase 0 : Setup and SQL baseline
-- Author : Isaro Kelly | ID: 20251SEN153
-- Run as : lecturer user in XEPDB1
-- =====================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- 0.0 Sanity check: confirm the real column names of ENROLLMENTS.
--     The scripts assume: enrollment_id, student_id, course_id,
--     enrollment_date, score, grade, status. Adjust if yours differ.
SELECT column_name, data_type, nullable
FROM   user_tab_columns
WHERE  table_name = 'ENROLLMENTS'
ORDER  BY column_id;

DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count
  FROM   user_sequences
  WHERE  sequence_name = 'REGISTRAR_LOG_SEQ';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1 NOCACHE';
    DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Sequence REGISTRAR_LOG_SEQ already exists - kept.');
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM   user_tables
  WHERE  table_name = 'REGISTRAR_LOG';

  IF v_count = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE registrar_log (
        log_id      NUMBER PRIMARY KEY,
        action      VARCHAR2(30) NOT NULL,
        student_id  NUMBER,
        course_id   NUMBER,
        details     VARCHAR2(400),
        logged_by   VARCHAR2(30) DEFAULT USER,
        logged_at   DATE DEFAULT SYSDATE,
        CONSTRAINT chk_registrar_log_action CHECK (action IN
          (''ENROLL'',''ENROLL_REJECTED'',''SCORE'',''SCORE_REJECTED'',''GPA_UPDATE'')))';
    DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Table REGISTRAR_LOG already exists - kept.');
  END IF;
END;
/

-- 0.1b Enrollment sequence (created in Assignment 4; kept if it already exists)
DECLARE
  v_exists NUMBER;
  v_start  NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_exists FROM user_sequences WHERE sequence_name = 'ENROLLMENT_SEQ';
  IF v_exists = 0 THEN
    SELECT NVL(MAX(enrollment_id), 0) + 1 INTO v_start FROM enrollments;
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_seq START WITH ' || v_start;
  END IF;
END;
/

-- 0.2a Tuition baseline (students 1001-1010, 0 for students with no enrollments)
SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id) AS active_enrollments,
       NVL(SUM(c.credits), 0) AS total_credits,
       NVL(SUM(c.credits), 0) * 150000 AS tuition_rwf
FROM   students s
LEFT   JOIN enrollments e ON e.student_id = s.student_id
                         AND e.status     = 'Active'
LEFT   JOIN courses c     ON c.course_id  = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY s.student_id;

-- 0.2b Grade distribution for Computer Science courses (CASE on the score, R6)
--      Check the exact DEPARTMENT text with:  SELECT DISTINCT department FROM courses;
SELECT c.course_code,
       COUNT(CASE WHEN e.score >= 90 THEN 1 END) AS a_count,
       COUNT(CASE WHEN e.score >= 80 AND e.score < 90 THEN 1 END) AS b_count,
       COUNT(CASE WHEN e.score >= 70 AND e.score < 80 THEN 1 END) AS c_count,
       COUNT(CASE WHEN e.score >= 60 AND e.score < 70 THEN 1 END) AS d_count,
       COUNT(CASE WHEN e.score <  60 THEN 1 END) AS f_count,
       COUNT(CASE WHEN e.enrollment_id IS NOT NULL
                   AND e.score IS NULL THEN 1 END) AS ungraded
FROM courses c
LEFT JOIN enrollments e ON e.course_id = c.course_id
WHERE UPPER(c.department) LIKE '%COMPUTER%'
GROUP BY c.course_code
ORDER BY c.course_code;

-- 0.2c Current standalone objects (these are what the packages replace)
SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('FUNCTION', 'PROCEDURE')
ORDER BY object_type, object_name;

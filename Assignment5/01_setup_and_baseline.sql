SET SERVEROUTPUT ON SIZE UNLIMITED
SET PAGESIZE 120
SET LINESIZE 220

-- ============================================================
-- Phase 0.1  REGISTRAR_LOG and REGISTRAR_LOG_SEQ
-- The objects are created only when they are missing, so this
-- script also works when they were kept from Assignment 4.
-- ============================================================

DECLARE
  v_exists NUMBER;
BEGIN
  SELECT COUNT(*)
  INTO   v_exists
  FROM   user_tables
  WHERE  table_name = 'REGISTRAR_LOG';

  IF v_exists = 0 THEN
    EXECUTE IMMEDIATE q'[CREATE TABLE registrar_log (
      log_id     NUMBER PRIMARY KEY,
      action     VARCHAR2(30) NOT NULL,
      student_id NUMBER,
      course_id  NUMBER,
      details    VARCHAR2(400),
      logged_by  VARCHAR2(30) DEFAULT USER,
      logged_at  DATE DEFAULT SYSDATE,
      CONSTRAINT registrar_log_action_chk
        CHECK (action IN ('ENROLL', 'ENROLL_REJECTED', 'SCORE',
                          'SCORE_REJECTED', 'GPA_UPDATE'))
    )]';
    DBMS_OUTPUT.PUT_LINE('Created REGISTRAR_LOG');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Kept the existing REGISTRAR_LOG');
  END IF;
END;
/

DECLARE
  v_exists NUMBER;
BEGIN
  SELECT COUNT(*)
  INTO   v_exists
  FROM   user_sequences
  WHERE  sequence_name = 'REGISTRAR_LOG_SEQ';

  IF v_exists = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE registrar_log_seq START WITH 1 INCREMENT BY 1';
    DBMS_OUTPUT.PUT_LINE('Created REGISTRAR_LOG_SEQ');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Kept the existing REGISTRAR_LOG_SEQ');
  END IF;
END;
/

-- ============================================================
-- Phase 0.2  Baseline 1: tuition for students 1001 to 1010.
-- Plain SQL only; no package is used here. Students without an
-- Active enrollment still appear and show zero credits/tuition.
-- ============================================================

SELECT s.student_id,
       s.first_name || ' ' || s.last_name AS full_name,
       COUNT(e.enrollment_id)             AS active_enrollments,
       NVL(SUM(c.credits), 0)             AS total_credits,
       NVL(SUM(c.credits), 0) * 150000    AS tuition
FROM   students s
LEFT   JOIN enrollments e
       ON  e.student_id = s.student_id
       AND e.status = 'Active'
LEFT   JOIN courses c
       ON  c.course_id = e.course_id
WHERE  s.student_id BETWEEN 1001 AND 1010
GROUP  BY s.student_id, s.first_name, s.last_name
ORDER  BY s.student_id;

-- ============================================================
-- Phase 0.2  Baseline 2: grade distribution for Computer Science.
-- The grades are calculated from the score with CASE (R6); the
-- stored grade column is deliberately not used.
-- ============================================================

SELECT c.course_code,
       SUM(CASE WHEN e.score >= 90 AND e.score <= 100 THEN 1 ELSE 0 END) AS grade_a,
       SUM(CASE WHEN e.score >= 80 AND e.score <  90 THEN 1 ELSE 0 END) AS grade_b,
       SUM(CASE WHEN e.score >= 70 AND e.score <  80 THEN 1 ELSE 0 END) AS grade_c,
       SUM(CASE WHEN e.score >= 60 AND e.score <  70 THEN 1 ELSE 0 END) AS grade_d,
       SUM(CASE WHEN e.score <  60 THEN 1 ELSE 0 END) AS grade_f,
       SUM(CASE WHEN e.enrollment_id IS NOT NULL AND e.score IS NULL
                THEN 1 ELSE 0 END)                   AS ungraded
FROM   courses c
LEFT   JOIN enrollments e
       ON  e.course_id = c.course_id
WHERE  UPPER(c.department) = 'COMPUTER SCIENCE'
GROUP  BY c.course_id, c.course_code
ORDER  BY c.course_code;

-- ============================================================
-- Phase 0.2  Baseline 3: the standalone objects that the new
-- packages are going to replace (see script 07).
-- ============================================================

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('FUNCTION', 'PROCEDURE')
ORDER  BY object_type, object_name;

-- ===========================================
-- Assignment 6 - Phase 0 : Setup and SQL baseline
-- Author : Ingabire Alicia | ID: 20251SEN126
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- 0.1 Audit table and sequence (created only if they do not exist yet)
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM user_tables WHERE table_name = 'ENROLLMENT_AUDIT';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE enrollment_audit (
        audit_id NUMBER PRIMARY KEY,
        enrollment_id  NUMBER,
        student_id NUMBER,
        course_id NUMBER,
        action CHAR(1) NOT NULL,
        old_status VARCHAR2(20),
        new_status VARCHAR2(20),
        old_score NUMBER(5,2),
        new_score NUMBER(5,2),
        old_grade VARCHAR2(2),
        new_grade VARCHAR2(2),
        changed_by VARCHAR2(30) DEFAULT USER,
        changed_at TIMESTAMP DEFAULT SYSTIMESTAMP,
        CONSTRAINT chk_audit_action CHECK (action IN ('I', 'U', 'D'))
      )]';
    DBMS_OUTPUT.PUT_LINE('Table ENROLLMENT_AUDIT created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Table ENROLLMENT_AUDIT already exists - kept.');
  END IF;

  SELECT COUNT(*) INTO v_count FROM user_sequences WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE';
    DBMS_OUTPUT.PUT_LINE('Sequence ENROLLMENT_AUDIT_SEQ created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Sequence ENROLLMENT_AUDIT_SEQ already exists - kept.');
  END IF;
END;
/

-- 0.2a Grade mismatches
SELECT enrollment_id, student_name, course_code, score, stored_grade, correct_grade
FROM (
  SELECT e.enrollment_id,
         s.first_name || ' ' || s.last_name AS student_name,
         c.course_code,
         e.score,
         e.grade AS stored_grade,
         CASE WHEN e.score >= 90 THEN 'A'
              WHEN e.score >= 80 THEN 'B'
              WHEN e.score >= 70 THEN 'C'
              WHEN e.score >= 60 THEN 'D'
              ELSE 'F' END AS correct_grade
  FROM   enrollments e
  JOIN   students s ON s.student_id = e.student_id
  JOIN   courses  c ON c.course_id  = e.course_id
  WHERE  e.score IS NOT NULL
)
WHERE stored_grade IS NULL OR stored_grade <> correct_grade
ORDER BY enrollment_id;

-- 0.2b Capacity check (an empty result is a valid answer)
SELECT c.course_id, c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;

-- 0.2c Formatting check (e-mail not lower case, names not in proper case)
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER BY student_id;
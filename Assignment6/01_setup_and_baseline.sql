-- ===========================================
-- SCRIPT  : 01_setup_and_baseline.sql
-- Purpose : Phase 0 - audit table (0.1) and SQL baseline (0.2)
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
SET SERVEROUTPUT ON

-- ===========================================
-- Phase 0.1: ENROLLMENT_AUDIT and ENROLLMENT_AUDIT_SEQ
-- ===========================================
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count
  FROM   user_sequences WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1';
    DBMS_OUTPUT.PUT_LINE('Sequence ENROLLMENT_AUDIT_SEQ created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Sequence ENROLLMENT_AUDIT_SEQ already exists - kept.');
  END IF;

  SELECT COUNT(*) INTO v_count
  FROM   user_tables WHERE table_name = 'ENROLLMENT_AUDIT';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE '
      CREATE TABLE enrollment_audit (
        audit_id      NUMBER PRIMARY KEY,
        enrollment_id NUMBER,
        student_id    NUMBER,
        course_id     NUMBER,
        action        CHAR(1) CHECK (action IN (''I'',''U'',''D'')),
        old_status    VARCHAR2(20),
        new_status    VARCHAR2(20),
        old_score     NUMBER(5,2),
        new_score     NUMBER(5,2),
        old_grade     CHAR(1),
        new_grade     CHAR(1),
        changed_by    VARCHAR2(30) DEFAULT USER,
        changed_at    TIMESTAMP DEFAULT SYSTIMESTAMP
      )';
    DBMS_OUTPUT.PUT_LINE('Table ENROLLMENT_AUDIT created.');
  ELSE
    DBMS_OUTPUT.PUT_LINE('Table ENROLLMENT_AUDIT already exists - kept.');
  END IF;
END;
/

-- ===========================================
-- Phase 0.2: SQL baseline (keep the output; record the row counts in the README)
-- ===========================================

-- Query a: grade mismatches (correct grade calculated with CASE, rule R5)
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade                            AS stored_grade,
       CASE WHEN e.score >= 90 THEN 'A'
            WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C'
            WHEN e.score >= 60 THEN 'D'
            ELSE 'F' END                  AS correct_grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '?') <>
       CASE WHEN e.score >= 90 THEN 'A'
            WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C'
            WHEN e.score >= 60 THEN 'D'
            ELSE 'F' END
ORDER  BY e.enrollment_id;

-- Query b: capacity check (an empty result is a valid answer)
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students;

-- Query c: formatting check (e-mail not lower case, names not proper case)
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;
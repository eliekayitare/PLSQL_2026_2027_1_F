-- Phase 0: audit table and SQL baseline
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 100

-- 0.1 ENROLLMENT_AUDIT table + sequence (created only if missing)
DECLARE
  v_cnt NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_cnt FROM user_sequences WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE';
  END IF;

  SELECT COUNT(*) INTO v_cnt FROM user_tables WHERE table_name = 'ENROLLMENT_AUDIT';
  IF v_cnt = 0 THEN
    EXECUTE IMMEDIATE
      'CREATE TABLE enrollment_audit ('
      || 'audit_id NUMBER CONSTRAINT pk_enrollment_audit PRIMARY KEY, '
      || 'enrollment_id NUMBER, '
      || 'student_id NUMBER, '
      || 'course_id NUMBER, '
      || 'action CHAR(1) NOT NULL CONSTRAINT ck_enr_audit_action CHECK (action IN (''I'',''U'',''D'')), '
      || 'old_status VARCHAR2(20), '
      || 'new_status VARCHAR2(20), '
      || 'old_score NUMBER(5,2), '
      || 'new_score NUMBER(5,2), '
      || 'old_grade VARCHAR2(2), '
      || 'new_grade VARCHAR2(2), '
      || 'changed_by VARCHAR2(30) DEFAULT USER, '
      || 'changed_at TIMESTAMP DEFAULT SYSTIMESTAMP)';
  END IF;
END;
/

-- Information only: triggers that already exist in your schema (from earlier work)
SELECT trigger_name, table_name, status FROM user_triggers ORDER BY table_name, trigger_name;

-- Information only: status values currently stored (R1 allows Active, Inactive, Suspended, Graduated)
SELECT status, COUNT(*) AS students FROM students GROUP BY status ORDER BY status;

-- 0.2a Grade mismatches (correct grade calculated with CASE, rule R5)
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
AND    NVL(e.grade, '~') <> CASE WHEN e.score >= 90 THEN 'A'
                                 WHEN e.score >= 80 THEN 'B'
                                 WHEN e.score >= 70 THEN 'C'
                                 WHEN e.score >= 60 THEN 'D'
                                 ELSE 'F' END
ORDER  BY e.enrollment_id;

-- 0.2b Capacity check: courses with more Active enrollments than max_students
-- (an empty result is a valid answer)
SELECT c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- 0.2c Formatting check: e-mail not lower case, or names not in proper case
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;

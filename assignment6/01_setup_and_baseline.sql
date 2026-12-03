-- ===========================================
-- FILE    : 01_setup_and_baseline.sql   (Phase 0)
-- Purpose : 0.1 ENROLLMENT_AUDIT table and ENROLLMENT_AUDIT_SEQ
--           0.2 three SQL baseline queries (run again in 07)
-- Run as  : lecturer on XEPDB1, F5 (Run Script)
-- Author  : Rwigamba Irakoze Corban 20251SEN254
-- ===========================================
SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 100

-- -------------------------------------------
-- 0.1 Audit table and sequence (created only when missing, so the
--     script can be run again without an error)
-- -------------------------------------------
DECLARE
  v_count NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_count FROM user_tables WHERE table_name = 'ENROLLMENT_AUDIT';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE enrollment_audit (
        audit_id      NUMBER        CONSTRAINT pk_enrollment_audit PRIMARY KEY,
        enrollment_id NUMBER,
        student_id    NUMBER,
        course_id     NUMBER,
        action        CHAR(1)       NOT NULL
                      CONSTRAINT ck_enrollment_audit_action CHECK (action IN ('I','U','D')),
        old_status    VARCHAR2(20),
        new_status    VARCHAR2(20),
        old_score     NUMBER(5,2),
        new_score     NUMBER(5,2),
        old_grade     VARCHAR2(2),
        new_grade     VARCHAR2(2),
        changed_by    VARCHAR2(30)  DEFAULT USER,
        changed_at    TIMESTAMP     DEFAULT SYSTIMESTAMP)]';
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT created');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT already exists - kept');
  END IF;

  SELECT COUNT(*) INTO v_count FROM user_sequences WHERE sequence_name = 'ENROLLMENT_AUDIT_SEQ';
  IF v_count = 0 THEN
    EXECUTE IMMEDIATE 'CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE';
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ created');
  ELSE
    DBMS_OUTPUT.PUT_LINE('ENROLLMENT_AUDIT_SEQ already exists - kept');
  END IF;
END;
/

-- The audit columns copy the data types of ENROLLMENTS
SELECT table_name, column_name, data_type, data_length, data_precision, data_scale
FROM   user_tab_columns
WHERE  table_name IN ('ENROLLMENTS', 'ENROLLMENT_AUDIT')
AND    column_name IN ('STATUS', 'SCORE', 'GRADE', 'OLD_STATUS', 'NEW_STATUS',
                       'OLD_SCORE', 'NEW_SCORE', 'OLD_GRADE', 'NEW_GRADE')
ORDER  BY table_name, column_name;

-- The Assignment 5 packages reused by this project must be VALID
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('REG_CONSTANTS_PKG', 'REG_UTIL_PKG', 'REPORT_PKG')
ORDER  BY object_name, object_type;

-- -------------------------------------------
-- 0.2a Grade mismatches: stored grade is not the grade R5 gives
--      (lab data: 13 rows)
-- -------------------------------------------
SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade                            AS stored_grade,
       CASE
         WHEN e.score >= 90 THEN 'A'
         WHEN e.score >= 80 THEN 'B'
         WHEN e.score >= 70 THEN 'C'
         WHEN e.score >= 60 THEN 'D'
         ELSE 'F'
       END                                AS correct_grade
FROM   enrollments e
JOIN   students s ON s.student_id = e.student_id
JOIN   courses  c ON c.course_id  = e.course_id
WHERE  e.score IS NOT NULL
AND    NVL(e.grade, '-') <> CASE
                              WHEN e.score >= 90 THEN 'A'
                              WHEN e.score >= 80 THEN 'B'
                              WHEN e.score >= 70 THEN 'C'
                              WHEN e.score >= 60 THEN 'D'
                              ELSE 'F'
                            END
ORDER  BY e.enrollment_id;

-- -------------------------------------------
-- 0.2b Capacity check: courses with more Active enrollments than seats
--      (lab data: no rows selected - an empty result is the right answer)
-- -------------------------------------------
SELECT c.course_code,
       c.max_students,
       COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

-- -------------------------------------------
-- 0.2c Formatting check: e-mail not in lower case or names not in proper case
--      (lab data: no rows selected)
-- -------------------------------------------
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;

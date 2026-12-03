-- ===========================================================
-- Author : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- Project: Assignment 6 - Guarding the Registrar Data (Triggers)
-- ===========================================================

-- PHASE 0: SETUP AND SQL BASELINE
SET SERVEROUTPUT ON
SET LINESIZE 220

-- CTAS copies ENROLLMENTS datatypes for the required old/new columns.
CREATE TABLE enrollment_audit AS
SELECT enrollment_id, student_id, course_id,
       CAST(NULL AS CHAR(1)) action,
       status old_status, status new_status,
       score old_score, score new_score,
       grade old_grade, grade new_grade,
       CAST(USER AS VARCHAR2(30)) changed_by,
       CAST(SYSTIMESTAMP AS TIMESTAMP) changed_at
FROM enrollments WHERE 1=0;

ALTER TABLE enrollment_audit ADD (audit_id NUMBER);
ALTER TABLE enrollment_audit MODIFY (changed_by DEFAULT USER,
                                     changed_at DEFAULT SYSTIMESTAMP);
ALTER TABLE enrollment_audit ADD CONSTRAINT pk_enrollment_audit PRIMARY KEY(audit_id);
ALTER TABLE enrollment_audit ADD CONSTRAINT ck_enrollment_audit_action
    CHECK (action IN ('I','U','D'));

CREATE SEQUENCE enrollment_audit_seq START WITH 1 INCREMENT BY 1 NOCACHE NOCYCLE;

-- 0.2(a) Grade mismatches.
SELECT e.enrollment_id, s.first_name || ' ' || s.last_name student_name,
       c.course_code, e.score, e.grade stored_grade,
       CASE WHEN e.score >= 90 THEN 'A'
            WHEN e.score >= 80 THEN 'B'
            WHEN e.score >= 70 THEN 'C'
            WHEN e.score >= 60 THEN 'D'
            WHEN e.score IS NOT NULL THEN 'F' END correct_grade
FROM enrollments e
JOIN students s ON s.student_id=e.student_id
JOIN courses c ON c.course_id=e.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade,'#') <> CASE WHEN e.score >= 90 THEN 'A'
                              WHEN e.score >= 80 THEN 'B'
                              WHEN e.score >= 70 THEN 'C'
                              WHEN e.score >= 60 THEN 'D'
                              ELSE 'F' END
ORDER BY e.enrollment_id;

-- 0.2(b) Courses over capacity.
SELECT c.course_id,c.course_code,c.course_name,c.max_students,
       COUNT(*) active_enrollments
FROM courses c JOIN enrollments e ON e.course_id=c.course_id
WHERE e.status='Active'
GROUP BY c.course_id,c.course_code,c.course_name,c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;

-- 0.2(c) Names and email not in required format.
SELECT student_id,first_name,last_name,email,status
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(first_name)
   OR last_name <> INITCAP(last_name)
ORDER BY student_id;

-- Record actual row counts from all three queries in your own README.

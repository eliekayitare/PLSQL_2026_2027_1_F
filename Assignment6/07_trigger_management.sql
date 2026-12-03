-- ===========================================================
-- Author : HABYARIMANA NSHUTI Remy | ID: 20252SEN075
-- Course : INSY 8311 - Database Development with PL/SQL
-- Project: Assignment 6 - Guarding the Registrar Data (Triggers)
-- ===========================================================

-- PHASE 5.2: TRIGGER MANAGEMENT
SET LINESIZE 220
SET PAGESIZE 100

SELECT trigger_name,table_name,trigger_type,triggering_event,status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_%'
ORDER BY trigger_name;

ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments SET score=score WHERE enrollment_id=1;

SELECT COUNT(*) audit_rows_while_disabled
FROM enrollment_audit
WHERE enrollment_id=1 AND changed_at>=TRUNC(SYSTIMESTAMP);

ROLLBACK;
ALTER TRIGGER trg_enrollments_audit ENABLE;

SELECT object_name,object_type,status
FROM user_objects
WHERE object_type IN ('TRIGGER','PACKAGE','PACKAGE BODY')
  AND object_name IN ('TRG_STUDENTS_VALIDATE','TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE','TRG_COURSES_PROTECT','TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE','TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE','TRG_SUPPORT_PKG','REPORT_PKG')
ORDER BY object_type,object_name;

-- Repeat the three Phase 0 baseline queries.
SELECT e.enrollment_id,s.first_name||' '||s.last_name student_name,c.course_code,
       e.score,e.grade stored_grade,
       CASE WHEN e.score>=90 THEN 'A' WHEN e.score>=80 THEN 'B'
            WHEN e.score>=70 THEN 'C' WHEN e.score>=60 THEN 'D'
            WHEN e.score IS NOT NULL THEN 'F' END correct_grade
FROM enrollments e JOIN students s ON s.student_id=e.student_id
JOIN courses c ON c.course_id=e.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade,'#')<>CASE WHEN e.score>=90 THEN 'A' WHEN e.score>=80 THEN 'B'
    WHEN e.score>=70 THEN 'C' WHEN e.score>=60 THEN 'D' ELSE 'F' END
ORDER BY e.enrollment_id;

SELECT c.course_id,c.course_code,c.course_name,c.max_students,COUNT(*) active_enrollments
FROM courses c JOIN enrollments e ON e.course_id=c.course_id
WHERE e.status='Active'
GROUP BY c.course_id,c.course_code,c.course_name,c.max_students
HAVING COUNT(*)>c.max_students ORDER BY c.course_code;

SELECT student_id,first_name,last_name,email,status
FROM students
WHERE email<>LOWER(email) OR first_name<>INITCAP(first_name)
   OR last_name<>INITCAP(last_name)
ORDER BY student_id;

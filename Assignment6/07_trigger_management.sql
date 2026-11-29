SET SERVEROUTPUT ON
SET LINESIZE 200
SET PAGESIZE 60

COLUMN trigger_name     FORMAT A32
COLUMN table_name       FORMAT A12
COLUMN trigger_type     FORMAT A18
COLUMN triggering_event FORMAT A32
COLUMN object_name      FORMAT A32
COLUMN object_type      FORMAT A14
COLUMN object_status    FORMAT A14
COLUMN trigger_status   FORMAT A14

SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

SELECT COUNT(*) AS audit_rows_before FROM enrollment_audit WHERE enrollment_id = 1;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_after_update FROM enrollment_audit WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

SELECT o.object_name,
       o.object_type,
       o.status AS object_status,
       t.status AS trigger_status
FROM   user_objects o
       LEFT JOIN user_triggers t ON t.trigger_name = o.object_name
WHERE  (o.object_type = 'TRIGGER'
        AND o.object_name IN ('TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
                              'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT',
                              'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                              'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE'))
OR     (o.object_type IN ('PACKAGE', 'PACKAGE BODY') AND o.object_name = 'TRG_SUPPORT_PKG')
ORDER  BY o.object_type, o.object_name;

COLUMN student_name  FORMAT A20
COLUMN course_code   FORMAT A11
COLUMN stored_grade  FORMAT A12
COLUMN correct_grade FORMAT A13
COLUMN first_name    FORMAT A12
COLUMN last_name     FORMAT A12
COLUMN email         FORMAT A30
COLUMN proper_first  FORMAT A12
COLUMN proper_last   FORMAT A12
COLUMN lower_email   FORMAT A30

SELECT *
FROM  (SELECT e.enrollment_id,
              s.first_name || ' ' || s.last_name AS student_name,
              c.course_code,
              e.score,
              e.grade AS stored_grade,
              CASE WHEN e.score >= 90 THEN 'A'
                   WHEN e.score >= 80 THEN 'B'
                   WHEN e.score >= 70 THEN 'C'
                   WHEN e.score >= 60 THEN 'D'
                   ELSE 'F'
              END AS correct_grade
       FROM   enrollments e
              JOIN students s ON s.student_id = e.student_id
              JOIN courses  c ON c.course_id  = e.course_id
       WHERE  e.score IS NOT NULL)
WHERE  NVL(stored_grade, '-') <> correct_grade
ORDER  BY enrollment_id;

SELECT c.course_id,
       c.course_code,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
FROM   courses c
       JOIN enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER  BY c.course_code;

SELECT student_id,
       first_name,
       last_name,
       email,
       INITCAP(first_name) AS proper_first,
       INITCAP(last_name)  AS proper_last,
       LOWER(email)        AS lower_email
FROM   students
WHERE  email      <> LOWER(email)
OR     first_name <> INITCAP(first_name)
OR     last_name  <> INITCAP(last_name)
ORDER  BY student_id;

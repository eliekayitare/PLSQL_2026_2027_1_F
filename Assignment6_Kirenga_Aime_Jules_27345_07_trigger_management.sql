-- ================================================================
-- ASSIGNMENT 6 - PHASE 5.2
-- FILE: 07_trigger_management.sql
-- PURPOSE: TRIGGER MANAGEMENT AND VERIFICATION
-- AUTHOR: Kirenga Aime Jules | ID: 27345
-- ================================================================

SET SERVEROUTPUT ON;

-- ================================================================
-- 1. LIST ALL TRIGGERS
-- ================================================================
PROMPT
PROMPT 1. ALL USER TRIGGERS
PROMPT

SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
FROM user_triggers
ORDER BY table_name, trigger_name;


-- ================================================================
-- 2. RECORD THE CURRENT MAXIMUM AUDIT ID
-- ================================================================
PROMPT
PROMPT 2. RECORD STARTING AUDIT ID
PROMPT

VARIABLE v_audit_before NUMBER;

BEGIN
    SELECT NVL(MAX(audit_id), 0)
    INTO :v_audit_before
    FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE(
        'Starting audit ID: ' || :v_audit_before
    );
END;
/


-- ================================================================
-- 3. DISABLE THE ENROLLMENT AUDIT TRIGGER
-- ================================================================
PROMPT
PROMPT 3. DISABLE AUDIT TRIGGER
PROMPT

ALTER TRIGGER trg_enrollments_audit DISABLE;


-- ================================================================
-- 4. UPDATE ENROLLMENT 1
-- ================================================================
PROMPT
PROMPT 4. UPDATE ENROLLMENT 1

UPDATE enrollments
SET score = score
WHERE enrollment_id = 1;

PROMPT UPDATE COMPLETED


-- ================================================================
-- 5. PROVE THAT NO AUDIT ROW WAS WRITTEN
-- ================================================================
PROMPT
PROMPT 5. VERIFY NO NEW AUDIT ROW
PROMPT

SELECT COUNT(*) AS new_audit_rows
FROM enrollment_audit
WHERE audit_id > :v_audit_before
  AND enrollment_id = 1;


-- ================================================================
-- 6. ROLLBACK THE TEST UPDATE
-- ================================================================
PROMPT
PROMPT 6. ROLLBACK TEST UPDATE
PROMPT

ROLLBACK;


-- ================================================================
-- 7. ENABLE THE AUDIT TRIGGER AGAIN
-- ================================================================
PROMPT
PROMPT 7. ENABLE AUDIT TRIGGER
PROMPT

ALTER TRIGGER trg_enrollments_audit ENABLE;


-- ================================================================
-- 8. VERIFY ALL TRIGGERS ARE VALID AND ENABLED
-- ================================================================
PROMPT
PROMPT 8. TRIGGER VALIDITY AND STATUS
PROMPT

SELECT t.trigger_name,
       t.table_name,
       t.status AS trigger_status,
       o.status AS object_status
FROM user_triggers t
JOIN user_objects o
  ON o.object_name = t.trigger_name
 AND o.object_type = 'TRIGGER'
ORDER BY t.trigger_name;


-- ================================================================
-- 9. VERIFY PACKAGES ARE VALID
-- ================================================================
PROMPT
PROMPT 9. PACKAGE VALIDITY
PROMPT

SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
ORDER BY object_name, object_type;


-- ================================================================
-- 10. PHASE 0 BASELINE QUERY 1: GRADE MISMATCHES
-- ================================================================
PROMPT
PROMPT 10. PHASE 0 - GRADE MISMATCHES
PROMPT

SELECT e.enrollment_id,
       s.first_name || ' ' || s.last_name AS student_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       CASE
           WHEN e.score >= 90 THEN 'A'
           WHEN e.score >= 80 THEN 'B'
           WHEN e.score >= 70 THEN 'C'
           WHEN e.score >= 60 THEN 'D'
           ELSE 'F'
       END AS correct_grade
FROM enrollments e
JOIN students s
  ON s.student_id = e.student_id
JOIN courses c
  ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, '~') <>
      CASE
          WHEN e.score >= 90 THEN 'A'
          WHEN e.score >= 80 THEN 'B'
          WHEN e.score >= 70 THEN 'C'
          WHEN e.score >= 60 THEN 'D'
          ELSE 'F'
      END
ORDER BY e.enrollment_id;


-- ================================================================
-- 11. PHASE 0 BASELINE QUERY 2: COURSE CAPACITY
-- ================================================================
PROMPT
PROMPT 11. PHASE 0 - COURSE CAPACITY
PROMPT

SELECT c.course_id,
       c.course_code,
       COUNT(e.enrollment_id) AS active_enrollments,
       c.max_students
FROM courses c
JOIN enrollments e
  ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY c.course_id,
         c.course_code,
         c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students;


-- ================================================================
-- 12. PHASE 0 BASELINE QUERY 3: STUDENT FORMATTING
-- ================================================================
PROMPT
PROMPT 12. PHASE 0 - STUDENT FORMATTING
PROMPT

SELECT student_id,
       first_name,
       last_name,
       email
FROM students
WHERE email <> LOWER(email)
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name <> INITCAP(TRIM(last_name))
ORDER BY student_id;


-- ================================================================
-- END OF PHASE 5.2
-- ================================================================
PROMPT
PROMPT PHASE 5.2 SCRIPT COMPLETED
PROMPT

-- ===========================================
-- Assignment 6 - Phase 5.2 : Trigger management (DBA script)
-- Author : Ingabire Alicia| ID: 20251SEN126
-- Run this AFTER the Go-Live test. ALTER TRIGGER is DDL, so it is
-- kept out of the test script.
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- 1. All my triggers
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER BY table_name, trigger_name;

-- 2. Disable the audit trigger and show that nothing is written
ALTER TRIGGER trg_enrollments_audit DISABLE;

SELECT trigger_name, status FROM user_triggers WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

SELECT COUNT(*) AS audit_rows_before FROM enrollment_audit WHERE enrollment_id = 1;

UPDATE enrollments SET score = score WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_after FROM enrollment_audit WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Everything is VALID and ENABLED
SELECT object_name, object_type, status
FROM   user_objects
WHERE  (object_type = 'TRIGGER' AND object_name LIKE 'TRG\_%' ESCAPE '\')
   OR  object_name = 'TRG_SUPPORT_PKG'
ORDER BY object_type, object_name;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_%' ESCAPE '\'
ORDER BY trigger_name;

-- 4. Phase 0 baseline queries, run again

-- 4a Grade mismatches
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

-- 4b Capacity check
SELECT c.course_id, c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id
WHERE  e.status = 'Active'
GROUP BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER BY c.course_code;

-- 4c Formatting check
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  email <> LOWER(email)
   OR  first_name <> INITCAP(first_name)
   OR  last_name  <> INITCAP(last_name)
ORDER BY student_id;



--mutating experiment
-- ===========================================
-- README question 1 experiment (NOT part of the 01-07 run order)
-- Capacity check (R4) inside a ROW-level trigger, tested with INSERT ... SELECT
-- Author : Ingabire Alicia| ID: 20251SEN126
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE TRIGGER trg_exp_capacity_row
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_taken NUMBER;
  v_max   NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_taken
  FROM   enrollments
  WHERE  course_id = :NEW.course_id
  AND    status    = reg_constants_pkg.c_enroll_active;

  SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;

  IF v_taken >= v_max THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'experiment');
  END IF;
END;
/

-- more than one row in one statement: expect ORA-04091 (table is mutating)
INSERT INTO enrollments (enrollment_id, student_id, course_id)
SELECT enrollment_seq.NEXTVAL, student_id, 115
FROM   students
WHERE  student_id IN (1010, 1020);

ROLLBACK;

-- clean up: remove the experiment trigger
DROP TRIGGER trg_exp_capacity_row;
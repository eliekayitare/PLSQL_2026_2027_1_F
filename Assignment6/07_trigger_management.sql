-- =====================================================================
-- Assignment 6 - Phase 5 : Trigger management for the DBA
-- Author : Qketzia Mpole | ID: 29027
-- Branch : 29027_qketzia_mpole_assignment6
-- NOTE   : ALTER TRIGGER is DDL and causes an implicit COMMIT. This script
--          is therefore kept separate from the Go-Live transaction.
-- =====================================================================
SET SERVEROUTPUT ON;

PROMPT '--- All assignment triggers from USER_TRIGGERS ---'
SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG_%'
ORDER  BY trigger_name;

PROMPT '--- Disable audit trigger and prove no audit row is written ---'
DECLARE
  v_before NUMBER;
  v_after  NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_before
  FROM   enrollment_audit
  WHERE  enrollment_id = 1;
  DBMS_OUTPUT.PUT_LINE('Audit rows for enrollment 1 before UPDATE: ' || v_before);
END;
/

ALTER TRIGGER trg_enrollments_audit DISABLE;

DECLARE
  v_before NUMBER;
  v_after  NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_before
  FROM   enrollment_audit
  WHERE  enrollment_id = 1;

  UPDATE enrollments
  SET    score = score
  WHERE  enrollment_id = 1;

  SELECT COUNT(*) INTO v_after
  FROM   enrollment_audit
  WHERE  enrollment_id = 1;

  IF v_after = v_before THEN
    DBMS_OUTPUT.PUT_LINE('PASS: trigger disabled - no audit row written (' || v_after || ')');
  ELSE
    DBMS_OUTPUT.PUT_LINE('FAIL: audit rows changed from ' || v_before || ' to ' || v_after);
  END IF;
END;
/

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

PROMPT '--- Object validity ---'
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN (
         'TRG_SUPPORT_PKG', 'REG_UTIL_PKG', 'REPORT_PKG',
         'TRG_STUDENTS_VALIDATE', 'TRG_ENROLLMENTS_BEFORE_INSERT',
         'TRG_ENROLLMENTS_SCORE', 'TRG_COURSES_PROTECT',
         'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
         'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE'
       )
ORDER  BY object_type, object_name;

SELECT trigger_name, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG_%'
ORDER  BY trigger_name;

PROMPT '--- Baseline query 1 again : grade mismatches ---'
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
  JOIN   courses c   ON c.course_id  = e.course_id
  WHERE  e.score IS NOT NULL
)
WHERE NVL(stored_grade, '#') <> NVL(correct_grade, '#')
ORDER BY enrollment_id;

PROMPT '--- Baseline query 2 again : capacity check ---'
SELECT c.course_id, c.course_code, c.max_students, COUNT(*) AS active_enrollments
FROM   courses c
JOIN   enrollments e ON e.course_id = c.course_id AND e.status = 'Active'
GROUP  BY c.course_id, c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
ORDER  BY c.course_code;

PROMPT '--- Baseline query 3 again : formatting check ---'
SELECT student_id, first_name, last_name, email
FROM   students
WHERE  NVL(email, '#')      <> NVL(LOWER(email), '#')
   OR  NVL(first_name, '#') <> NVL(INITCAP(first_name), '#')
   OR  NVL(last_name, '#')  <> NVL(INITCAP(last_name), '#')
ORDER  BY student_id;

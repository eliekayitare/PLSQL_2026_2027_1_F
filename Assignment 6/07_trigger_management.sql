SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================================
-- Phase 5.2: Trigger Management and Post-Test Baseline Verification
-- ============================================================================

-- 1. List all project triggers from USER_TRIGGERS
SELECT
    trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY trigger_name;

-- 2. Disable trg_enrollments_audit, run UPDATE on enrollment_id = 1, verify 0 audit rows, ROLLBACK, re-enable
ALTER TRIGGER trg_enrollments_audit DISABLE;

UPDATE enrollments
   SET score = score
 WHERE enrollment_id = 1;

SELECT COUNT(*) AS audit_rows_while_disabled
  FROM enrollment_audit
 WHERE enrollment_id = 1;

ROLLBACK;

ALTER TRIGGER trg_enrollments_audit ENABLE;

-- 3. Confirm all triggers and packages are VALID and ENABLED
SELECT
    trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY trigger_name;

SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name IN (
    'TRG_SUPPORT_PKG',
    'REPORT_PKG',
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY object_type, object_name;

-- 4. Re-run the three Phase 0 baseline queries
SELECT
    e.enrollment_id,
    s.first_name || ' ' || s.last_name AS student_name,
    c.course_code,
    e.score,
    e.grade AS stored_grade,
    CASE
        WHEN e.score IS NULL THEN NULL
        WHEN e.score >= 90   THEN 'A'
        WHEN e.score >= 80   THEN 'B'
        WHEN e.score >= 70   THEN 'C'
        WHEN e.score >= 60   THEN 'D'
        ELSE 'F'
    END AS correct_grade
FROM enrollments e
JOIN students s
  ON s.student_id = e.student_id
JOIN courses c
  ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, '##') <> CASE
        WHEN e.score >= 90 THEN 'A'
        WHEN e.score >= 80 THEN 'B'
        WHEN e.score >= 70 THEN 'C'
        WHEN e.score >= 60 THEN 'D'
        ELSE 'F'
    END
ORDER BY e.enrollment_id;

SELECT
    c.course_id,
    c.course_code,
    c.max_students,
    COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e
  ON e.course_id = c.course_id
WHERE e.status = 'Active'
GROUP BY
    c.course_id,
    c.course_code,
    c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_id;

SELECT
    student_id,
    first_name,
    INITCAP(TRIM(first_name)) AS expected_first_name,
    last_name,
    INITCAP(TRIM(last_name))  AS expected_last_name,
    email,
    LOWER(TRIM(email))        AS expected_email
FROM students
WHERE email      <> LOWER(TRIM(email))
   OR first_name <> INITCAP(TRIM(first_name))
   OR last_name  <> INITCAP(TRIM(last_name))
ORDER BY student_id;
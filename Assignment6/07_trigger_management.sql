
SET SERVEROUTPUT ON SIZE UNLIMITED;

PROMPT ============================================
PROMPT ASSIGNMENT 6 - PHASE 5.2 TRIGGER MANAGEMENT
PROMPT ============================================

----------------------------------------------------------------
-- 1. List all triggers and their current status
----------------------------------------------------------------

PROMPT
PROMPT 1. CURRENT TRIGGER STATUS

SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
FROM user_triggers
ORDER BY table_name, trigger_name;


----------------------------------------------------------------
-- 2. Disable audit trigger and test an update
----------------------------------------------------------------

PROMPT
PROMPT 2. DISABLE AUDIT TRIGGER AND TEST

DECLARE
    v_before NUMBER;
    v_after  NUMBER;
    v_rows   NUMBER;
BEGIN
    -- Record the audit count before the test.
    SELECT COUNT(*)
    INTO v_before
    FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE(
        'Audit rows before test: ' || v_before
    );

    -- Disable the audit trigger.
    EXECUTE IMMEDIATE
        'ALTER TRIGGER trg_enrollments_audit DISABLE';

    DBMS_OUTPUT.PUT_LINE(
        'TRG_ENROLLMENTS_AUDIT disabled.'
    );

    -- Perform a normal SQL update.
    UPDATE enrollments
    SET score = score
    WHERE enrollment_id = 1;

    v_rows := SQL%ROWCOUNT;

    DBMS_OUTPUT.PUT_LINE(
        'Enrollment rows updated: ' || v_rows
    );

    -- Check whether the audit trigger created a record.
    SELECT COUNT(*)
    INTO v_after
    FROM enrollment_audit;

    DBMS_OUTPUT.PUT_LINE(
        'Audit rows after update: ' || v_after
    );

    IF v_rows = 1 AND v_after = v_before THEN
        DBMS_OUTPUT.PUT_LINE(
            'PASS: No audit record was created while trigger was disabled.'
        );
    ELSE
        DBMS_OUTPUT.PUT_LINE(
            'FAIL: Unexpected update or audit record count.'
        );
    END IF;

    -- Undo the enrollment update.
    ROLLBACK;

    DBMS_OUTPUT.PUT_LINE(
        'Test transaction rolled back.'
    );

    -- Enable the audit trigger again.
    EXECUTE IMMEDIATE
        'ALTER TRIGGER trg_enrollments_audit ENABLE';

    DBMS_OUTPUT.PUT_LINE(
        'TRG_ENROLLMENTS_AUDIT enabled again.'
    );

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;

        -- Make sure the audit trigger is enabled again.
        BEGIN
            EXECUTE IMMEDIATE
                'ALTER TRIGGER trg_enrollments_audit ENABLE';
        EXCEPTION
            WHEN OTHERS THEN
                DBMS_OUTPUT.PUT_LINE(
                    'WARNING: Could not re-enable audit trigger: ' ||
                    SQLERRM
                );
        END;

        DBMS_OUTPUT.PUT_LINE(
            'Trigger management test failed: ' || SQLERRM
        );
END;
/

----------------------------------------------------------------
-- 3. Verify audit trigger is enabled
----------------------------------------------------------------

PROMPT
PROMPT 3. AUDIT TRIGGER STATUS AFTER TEST

SELECT trigger_name,
       status
FROM user_triggers
WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';


----------------------------------------------------------------
-- 4. Verify all triggers are ENABLED and VALID
----------------------------------------------------------------

PROMPT
PROMPT 4. VERIFY ALL TRIGGERS

SELECT t.trigger_name,
       t.table_name,
       t.status AS trigger_status,
       o.status AS compilation_status
FROM user_triggers t
JOIN user_objects o
  ON o.object_name = t.trigger_name
 AND o.object_type = 'TRIGGER'
ORDER BY t.table_name, t.trigger_name;


----------------------------------------------------------------
-- 5. Verify all Assignment 5 and 6 packages are VALID
----------------------------------------------------------------

PROMPT
PROMPT 5. VERIFY PACKAGE STATUS

SELECT object_name,
       object_type,
       status
FROM user_objects
WHERE object_type IN ('PACKAGE', 'PACKAGE BODY')
  AND object_name IN (
      'REG_CONSTANTS_PKG',
      'REG_UTIL_PKG',
      'REGISTRAR_PKG',
      'REPORT_PKG',
      'TRG_SUPPORT_PKG'
  )
ORDER BY object_name, object_type;


----------------------------------------------------------------
-- 6. Check for compilation errors
----------------------------------------------------------------

PROMPT
PROMPT 6. CHECK COMPILATION ERRORS

SELECT name,
       type,
       line,
       position,
       text
FROM user_errors
WHERE name IN (
    'REG_CONSTANTS_PKG',
    'REG_UTIL_PKG',
    'REGISTRAR_PKG',
    'REPORT_PKG',
    'TRG_SUPPORT_PKG',
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_SCORE',
    'TRG_COURSES_PROTECT',
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY name, sequence;


----------------------------------------------------------------
-- 7. Phase 0 baseline query 1: Grade mismatches
----------------------------------------------------------------

PROMPT
PROMPT 7. PHASE 0 BASELINE - GRADE MISMATCHES

SELECT e.enrollment_id,
       s.first_name,
       s.last_name,
       c.course_code,
       e.score,
       e.grade AS stored_grade,
       reg_util_pkg.letter_grade(e.score) AS expected_grade
FROM enrollments e
JOIN students s
  ON s.student_id = e.student_id
JOIN courses c
  ON c.course_id = e.course_id
WHERE e.score IS NOT NULL
  AND NVL(e.grade, '?') <>
      NVL(reg_util_pkg.letter_grade(e.score), '?')
ORDER BY e.enrollment_id;


----------------------------------------------------------------
-- 8. Phase 0 baseline query 2: Course capacity violations
----------------------------------------------------------------

PROMPT
PROMPT 8. PHASE 0 BASELINE - COURSE CAPACITY

SELECT c.course_id,
       c.course_code,
       c.max_students,
       COUNT(e.enrollment_id) AS active_enrollments
FROM courses c
JOIN enrollments e
  ON e.course_id = c.course_id
WHERE UPPER(e.status) = 'ACTIVE'
GROUP BY c.course_id,
         c.course_code,
         c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students
ORDER BY c.course_code;


----------------------------------------------------------------
-- 9. Phase 0 baseline query 3: Student formatting violations
----------------------------------------------------------------

PROMPT
PROMPT 9. PHASE 0 BASELINE - STUDENT FORMATTING

SELECT student_id,
       first_name,
       last_name,
       email,
       status
FROM students
WHERE first_name <> INITCAP(TRIM(first_name))
   OR last_name <> INITCAP(TRIM(last_name))
   OR (
       email IS NOT NULL
       AND email <> LOWER(TRIM(email))
   )
ORDER BY student_id;


----------------------------------------------------------------
-- 10. Final audit table check
----------------------------------------------------------------

PROMPT
PROMPT 10. FINAL AUDIT TABLE CHECK

SELECT COUNT(*) AS remaining_audit_rows
FROM enrollment_audit;


PROMPT
PROMPT ============================================
PROMPT END OF TRIGGER MANAGEMENT TEST
PROMPT ============================================

-- ============================================================================
-- SCRIPT  : 04_audit_cascade_triggers.sql
-- PURPOSE : Phase 3 - Audit Trail, Cascading Status, and Statement-Level
--           Capacity & Maintenance Mode Triggers
-- MODULE  : Registrar Module 2.0 - Triggers
-- Author  : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================

-- ============================================================================
-- TRIGGER: trg_enrollments_audit
-- Table  : ENROLLMENTS
-- Timing : AFTER  Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R7
-- Author : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action CHAR(1);
BEGIN
    IF INSERTING THEN
        v_action := 'I';
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade
        ) VALUES (
            enrollment_audit_seq.NEXTVAL,
            :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, v_action,
            NULL, :NEW.status, NULL, :NEW.score, NULL, :NEW.grade
        );

    ELSIF UPDATING THEN
        v_action := 'U';
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade
        ) VALUES (
            enrollment_audit_seq.NEXTVAL,
            :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, v_action,
            :OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade
        );

    ELSIF DELETING THEN
        v_action := 'D';
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade
        ) VALUES (
            enrollment_audit_seq.NEXTVAL,
            :OLD.enrollment_id, :OLD.student_id, :OLD.course_id, v_action,
            :OLD.status, NULL, :OLD.score, NULL, :OLD.grade, NULL
        );
    END IF;
END trg_enrollments_audit;
/

-- ============================================================================
-- TRIGGER: trg_students_status_cascade
-- Table  : STUDENTS
-- Timing : AFTER  Level: ROW (with WHEN clause)
-- Events : UPDATE OF status
-- Rules  : R8
-- Author : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
    SET status = 'Dropped'
    WHERE student_id = :OLD.student_id
      AND status = reg_constants_pkg.c_status_active;

    DBMS_OUTPUT.PUT_LINE(
        'Cascade (R8): Student ' || :OLD.student_id || ' changed from Active to ' ||
        :NEW.status || ' -> ' || SQL%ROWCOUNT || ' Active enrollment(s) set to Dropped.'
    );
END trg_students_status_cascade;
/

-- ============================================================================
-- TRIGGER: trg_enrollments_capacity
-- Table  : ENROLLMENTS
-- Timing : AFTER  Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules  : R4
-- Author : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code  courses.course_code%TYPE;
    v_active_count NUMBER;
    v_max_students courses.max_students%TYPE;
BEGIN
    -- Statement-level check: table is no longer mutating, so querying ENROLLMENTS is safe
    SELECT course_code, active_cnt, max_students
    INTO v_course_code, v_active_count, v_max_students
    FROM (
        SELECT c.course_code,
               COUNT(e.enrollment_id) AS active_cnt,
               c.max_students
        FROM courses c
        JOIN enrollments e
            ON c.course_id = e.course_id
           AND e.status = reg_constants_pkg.c_status_active
        GROUP BY c.course_id, c.course_code, c.max_students
        HAVING COUNT(e.enrollment_id) > c.max_students
        ORDER BY c.course_id
    )
    WHERE ROWNUM = 1;

    -- If a course exceeded capacity, raise standardized error to undo the whole statement
    trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_full,
        v_course_code || ' has ' || v_active_count || ' of ' || v_max_students || ' seats taken'
    );
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        NULL; -- All courses are within max_students capacity
END trg_enrollments_capacity;
/
-- ============================================================================
-- TRIGGER: trg_enrollments_maintenance
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R10
-- Author : Diane Iradukunda  ID: 20251SEN123
-- ============================================================================
/*
WHY STATEMENT-LEVEL IS THE RIGHT LEVEL FOR RULE R10 (Maintenance Mode):
1. Fail-Fast Efficiency: Maintenance mode is a global system switch, not a
   row-dependent rule. Checking it once BEFORE any row processing begins rejects
   the entire statement immediately—even if a bulk INSERT/UPDATE/DELETE touches
   thousands of rows—without wasting CPU/undo on row-level trigger executions.
2. Zero-Row Protection: Even if a DML statement matches 0 rows (e.g., UPDATE
   enrollments SET score = 90 WHERE enrollment_id = -999), a statement-level
   BEFORE trigger still fires and enforces the maintenance lock consistently.
*/
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'ENROLLMENTS is locked while maintenance mode is enabled'
        );
    END IF;
END trg_enrollments_maintenance;
/

-- Verification query confirming all 8 triggers are ENABLED and VALID
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM user_triggers
WHERE trigger_name LIKE 'TRG_%'
ORDER BY table_name, trigger_type, trigger_name;
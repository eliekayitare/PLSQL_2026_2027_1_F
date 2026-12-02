-- ===========================================
-- Phase 3: Audit, Cascade and Statement-Level Triggers
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================

SET SERVEROUTPUT ON;

PROMPT ============================================
PROMPT Creating Audit and Cascade Triggers
PROMPT ============================================
PROMPT

-- ===========================================
-- TRIGGER: trg_enrollments_audit
-- Table: ENROLLMENTS
-- Timing: AFTER | Level: ROW
-- Events: INSERT OR UPDATE OR DELETE
-- Rules: R7
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON ENROLLMENTS
FOR EACH ROW
DECLARE
    v_action CHAR(1);
BEGIN
    -- Determine action type
    IF INSERTING THEN
        v_action := 'I';
    ELSIF UPDATING THEN
        v_action := 'U';
    ELSIF DELETING THEN
        v_action := 'D';
    END IF;
    
    -- Insert audit record
    INSERT INTO ENROLLMENT_AUDIT (
        audit_id,
        enrollment_id,
        student_id,
        course_id,
        action,
        old_status,
        new_status,
        old_score,
        new_score,
        old_grade,
        new_grade
    ) VALUES (
        ENROLLMENT_AUDIT_SEQ.NEXTVAL,
        COALESCE(:NEW.enrollment_id, :OLD.enrollment_id),
        COALESCE(:NEW.student_id, :OLD.student_id),
        COALESCE(:NEW.course_id, :OLD.course_id),
        v_action,
        :OLD.status,
        :NEW.status,
        :OLD.score,
        :NEW.score,
        :OLD.grade,
        :NEW.grade
    );
END;
/

PROMPT trg_enrollments_audit created.
PROMPT

-- ===========================================
-- TRIGGER: trg_students_status_cascade
-- Table: STUDENTS
-- Timing: AFTER | Level: ROW (with WHEN clause)
-- Events: UPDATE OF status
-- Rules: R8
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON STUDENTS
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status != 'Active')
DECLARE
    v_rows_updated NUMBER;
BEGIN
    -- Drop all active enrollments for this student
    UPDATE ENROLLMENTS
    SET status = 'Dropped'
    WHERE student_id = :NEW.student_id
    AND status = 'Active';
    
    v_rows_updated := SQL%ROWCOUNT;
    
    IF v_rows_updated > 0 THEN
        DBMS_OUTPUT.PUT_LINE(
            'Student ' || :NEW.student_id || ' status changed to ' || :NEW.status ||
            ': ' || v_rows_updated || ' enrollment(s) set to Dropped'
        );
    END IF;
END;
/

PROMPT trg_students_status_cascade created.
PROMPT

-- ===========================================
-- TRIGGER: trg_enrollments_capacity
-- Table: ENROLLMENTS
-- Timing: AFTER | Level: STATEMENT
-- Events: INSERT OR UPDATE OF status
-- Rules: R4
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON ENROLLMENTS
DECLARE
    v_course_code VARCHAR2(20);
    v_active_count NUMBER;
    v_max_students NUMBER;
BEGIN
    -- Check for any course that exceeds capacity
    FOR rec IN (
        SELECT 
            c.course_id,
            c.course_code,
            c.max_students,
            COUNT(*) AS active_enrollments
        FROM COURSES c
        JOIN ENROLLMENTS e ON c.course_id = e.course_id
        WHERE e.status = 'Active'
        GROUP BY c.course_id, c.course_code, c.max_students
        HAVING COUNT(*) > c.max_students
    ) LOOP
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            rec.course_code || ' has ' || rec.active_enrollments || 
            ' of ' || rec.max_students || ' seats'
        );
    END LOOP;
END;
/

PROMPT trg_enrollments_capacity created.
PROMPT

-- ===========================================
-- TRIGGER: trg_enrollments_maintenance
-- Table: ENROLLMENTS
-- Timing: BEFORE | Level: STATEMENT
-- Events: INSERT OR UPDATE OR DELETE
-- Rules: R10
-- Author: [Your Name] | ID: [Your ID]
-- ===========================================
-- This is a statement-level trigger because we only need to check
-- the maintenance mode flag once per statement, not for each row.
-- Checking per row would be inefficient and unnecessary.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON ENROLLMENTS
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'No changes allowed during maintenance'
        );
    END IF;
END;
/

PROMPT trg_enrollments_maintenance created.
PROMPT

SHOW ERRORS;

PROMPT ============================================
PROMPT All audit and cascade triggers created
PROMPT ============================================
PROMPT
PROMPT README Question 1: Testing mutating table error
PROMPT Attempting to put capacity check in row-level trigger...
PROMPT

-- Demonstrate the mutating table problem
PROMPT This would cause ORA-04091 (mutating table error):
PROMPT When a row-level trigger tries to query the same table it's modifying,
PROMPT Oracle cannot guarantee data consistency because other rows might
PROMPT still be changing. The statement-level trigger solves this by
PROMPT running AFTER all rows have been modified, when it's safe to query.

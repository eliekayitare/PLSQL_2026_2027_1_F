
-- ============================================================
-- - Triggers
-- Phase 3: Audit, Cascade and Statement-Level Triggers
-- ============================================================

SET SERVEROUTPUT ON;
SET FEEDBACK ON;

-- ============================================================
-- TRIGGER 1: TRG_ENROLLMENTS_AUDIT
-- Table: ENROLLMENTS
-- Timing: AFTER | Level: ROW
-- Events: INSERT OR UPDATE OR DELETE
-- Rule: R7
-- ============================================================

CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
BEGIN
    IF INSERTING THEN

        INSERT INTO enrollment_audit (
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
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL,
            :NEW.enrollment_id,
            :NEW.student_id,
            :NEW.course_id,
            'I',
            NULL,
            :NEW.status,
            NULL,
            :NEW.score,
            NULL,
            :NEW.grade
        );

    ELSIF UPDATING THEN

        INSERT INTO enrollment_audit (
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
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL,
            :NEW.enrollment_id,
            :NEW.student_id,
            :NEW.course_id,
            'U',
            :OLD.status,
            :NEW.status,
            :OLD.score,
            :NEW.score,
            :OLD.grade,
            :NEW.grade
        );

    ELSIF DELETING THEN

        INSERT INTO enrollment_audit (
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
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL,
            :OLD.enrollment_id,
            :OLD.student_id,
            :OLD.course_id,
            'D',
            :OLD.status,
            NULL,
            :OLD.score,
            NULL,
            :OLD.grade,
            NULL
        );

    END IF;
END;
/

SHOW ERRORS TRIGGER trg_enrollments_audit;


-- ============================================================
-- TRIGGER 2: TRG_STUDENTS_STATUS_CASCADE
-- Table: STUDENTS
-- Timing: AFTER | Level: ROW
-- Event: UPDATE OF status
-- Rule: R8
-- ============================================================

CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (
    OLD.status = 'Active'
    AND NEW.status <> 'Active'
)
BEGIN
    UPDATE enrollments
    SET status = 'Dropped'
    WHERE student_id = :NEW.student_id
      AND UPPER(status) = 'ACTIVE';

    DBMS_OUTPUT.PUT_LINE(
        'Student ' || :NEW.student_id ||
        ': ' || SQL%ROWCOUNT ||
        ' active enrollment(s) changed to Dropped.'
    );
END;
/

SHOW ERRORS TRIGGER trg_students_status_cascade;


-- ============================================================
-- TRIGGER 3: TRG_ENROLLMENTS_CAPACITY
-- Table: ENROLLMENTS
-- Timing: AFTER | Level: STATEMENT
-- Events: INSERT OR UPDATE OF status
-- Rule: R4
-- ============================================================

CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code courses.course_code%TYPE;
    v_active_count NUMBER;
    v_max_students courses.max_students%TYPE;
BEGIN
    -- This is a statement-level trigger because it checks
    -- the final enrollment counts after the whole statement.
    -- It can safely query ENROLLMENTS without a mutating-table
    -- error, unlike a row-level trigger.

    FOR r IN (
        SELECT
            c.course_code,
            c.max_students,
            COUNT(e.enrollment_id) AS active_count
        FROM courses c
        JOIN enrollments e
          ON e.course_id = c.course_id
        WHERE UPPER(e.status) = 'ACTIVE'
        GROUP BY
            c.course_id,
            c.course_code,
            c.max_students
        HAVING COUNT(e.enrollment_id) > c.max_students
    )
    LOOP
        v_course_code := r.course_code;
        v_active_count := r.active_count;
        v_max_students := r.max_students;

        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            v_course_code || ' has ' ||
            v_active_count || ' active enrollments; maximum is ' ||
            v_max_students
        );
    END LOOP;
END;
/

SHOW ERRORS TRIGGER trg_enrollments_capacity;


-- ============================================================
-- TRIGGER 4: TRG_ENROLLMENTS_MAINTENANCE
-- Table: ENROLLMENTS
-- Timing: BEFORE | Level: STATEMENT
-- Events: INSERT OR UPDATE OR DELETE
-- Rule: R10
-- ============================================================

CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    -- Statement-level timing checks maintenance mode before
    -- the SQL statement changes any enrollment rows.

    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'Enrollment changes are blocked during maintenance'
        );
    END IF;
END;
/

SHOW ERRORS TRIGGER trg_enrollments_maintenance;


-- ============================================================
-- PHASE 3: VERIFY TRIGGER OBJECTS
-- ============================================================

SELECT
    trigger_name,
    table_name,
    triggering_event,
    trigger_type,
    status
FROM user_triggers
WHERE trigger_name IN (
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY trigger_name;


-- Check compilation errors
SELECT
    name,
    type,
    line,
    position,
    text
FROM user_errors
WHERE name IN (
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY name, sequence;

-- ============================================================
-- END OF PHASE 3
-- ============================================================

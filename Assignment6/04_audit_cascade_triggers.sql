
-- ============================================
-- Trigger: trg_enrollments_audit
-- Purpose: Record all enrollment changes
-- Table: ENROLLMENTS
-- Timing: AFTER
-- Level: ROW
-- Events: INSERT OR UPDATE OR DELETE
-- Rule: R7
-- Author: Sheja Sandra
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
BEGIN
    IF INSERTING THEN

        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id,
            action, old_status, new_status,
            old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL,
            :NEW.enrollment_id, :NEW.student_id, :NEW.course_id,
            'I', NULL, :NEW.status,
            NULL, :NEW.score, NULL, :NEW.grade,
            USER, SYSTIMESTAMP
        );

    ELSIF UPDATING THEN

        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id,
            action, old_status, new_status,
            old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL,
            :NEW.enrollment_id, :NEW.student_id, :NEW.course_id,
            'U', :OLD.status, :NEW.status,
            :OLD.score, :NEW.score, :OLD.grade, :NEW.grade,
            USER, SYSTIMESTAMP
        );

    ELSIF DELETING THEN

        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id,
            action, old_status, new_status,
            old_score, new_score, old_grade, new_grade,
            changed_by, changed_at
        )
        VALUES (
            enrollment_audit_seq.NEXTVAL,
            :OLD.enrollment_id, :OLD.student_id, :OLD.course_id,
            'D', :OLD.status, NULL,
            :OLD.score, NULL, :OLD.grade, NULL,
            USER, SYSTIMESTAMP
        );

    END IF;
END;
/
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';


-- ============================================
-- Trigger: trg_students_status_cascade
-- Purpose: Drop active enrollments when a student
--          changes from Active to another status
-- Table: STUDENTS
-- Timing: AFTER
-- Level: ROW
-- Events: UPDATE OF status
-- Rule: R8
-- Author: Sheja Sandra
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
    SET status = 'Dropped'
    WHERE student_id = :NEW.student_id
      AND status = 'Active';

    DBMS_OUTPUT.PUT_LINE(
        'Active enrollments changed to Dropped: ' || SQL%ROWCOUNT
    );
END;
/
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_STUDENTS_STATUS_CASCADE';


-- ============================================
-- Trigger: trg_enrollments_capacity
-- Purpose: Prevent courses from exceeding capacity
-- Table: ENROLLMENTS
-- Timing: AFTER
-- Level: STATEMENT
-- Events: INSERT OR UPDATE OF status
-- Rule: R4
-- Author: Sheja Sandra
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_violations NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_violations
    FROM (
        SELECT c.course_id
        FROM courses c
        JOIN enrollments e
          ON e.course_id = c.course_id
        WHERE e.status = 'Active'
        GROUP BY c.course_id, c.max_students
        HAVING COUNT(*) > c.max_students
    );

    IF v_violations > 0 THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_course_full,
            'One or more courses have exceeded their capacity'
        );
    END IF;
END;
/
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_ENROLLMENTS_CAPACITY';


-- ============================================
-- Trigger: trg_enrollments_maintenance
-- Purpose: Block enrollment changes during maintenance
-- Table: ENROLLMENTS
-- Timing: BEFORE
-- Level: STATEMENT
-- Events: INSERT OR UPDATE OR DELETE
-- Rule: R10
-- Author: Sheja Sandra
-- Student ID: 29549
-- ============================================

CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'Enrollment changes are blocked during maintenance'
        );
    END IF;
END;
/
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_ENROLLMENTS_MAINTENANCE';

SELECT trigger_name, status, trigger_type, triggering_event
FROM user_triggers
WHERE trigger_name IN (
    'TRG_ENROLLMENTS_AUDIT',
    'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY',
    'TRG_ENROLLMENTS_MAINTENANCE'
)
ORDER BY trigger_name;

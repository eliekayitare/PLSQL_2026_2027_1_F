-- =============================================================================
-- ASSIGNMENT 6: GUARDING THE REGISTRAR DATA - TRIGGERS
-- PHASE 3: AUDIT, CASCADE & STATEMENT-LEVEL TRIGGERS (04_audit_cascade_triggers.sql)
-- Student: Cyuzuzo Lydivine | ID: 29670
-- =============================================================================

-- =============================================================================
-- TRIGGER: trg_enrollments_audit
-- Table  : ENROLLMENTS
-- Timing : AFTER  Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R7
-- Author : Cyuzuzo Lydivine | ID: 29670
-- =============================================================================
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
            enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, v_action,
            NULL, :NEW.status, NULL, :NEW.score, NULL, :NEW.grade
        );
    ELSIF UPDATING THEN
        v_action := 'U';
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade
        ) VALUES (
            enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, v_action,
            :OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade
        );
    ELSIF DELETING THEN
        v_action := 'D';
        INSERT INTO enrollment_audit (
            audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade
        ) VALUES (
            enrollment_audit_seq.NEXTVAL, :OLD.enrollment_id, :OLD.student_id, :OLD.course_id, v_action,
            :OLD.status, NULL, :OLD.score, NULL, :OLD.grade, NULL
        );
    END IF;
END;
/

-- =============================================================================
-- TRIGGER: trg_students_status_cascade
-- Table  : STUDENTS
-- Timing : AFTER  Level: ROW (with WHEN clause)
-- Events : UPDATE OF status
-- Rules  : R8
-- Author : Cyuzuzo Lydivine | ID: 29670
-- =============================================================================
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
        'Cascade R8: Student ' || :NEW.student_id || ' changed from Active to ' ||
        :NEW.status || ' -> ' || SQL%ROWCOUNT || ' Active enrollment(s) set to Dropped.'
    );
END;
/

-- =============================================================================
-- TRIGGER: trg_enrollments_capacity
-- Table  : ENROLLMENTS
-- Timing : AFTER  Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules  : R4
-- Author : Cyuzuzo Lydivine | ID: 29670
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code courses.course_code%TYPE;
    v_active_cnt  NUMBER;
    v_max_seats   courses.max_students%TYPE;
BEGIN
    SELECT c.course_code, COUNT(e.enrollment_id), c.max_students
    INTO v_course_code, v_active_cnt, v_max_seats
    FROM courses c
    JOIN enrollments e ON c.course_id = e.course_id
    WHERE e.status = 'Active'
    GROUP BY c.course_id, c.course_code, c.max_students
    HAVING COUNT(e.enrollment_id) > c.max_students
    FETCH FIRST 1 ROWS ONLY;

    trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_full,
        v_course_code || ' has ' || v_active_cnt || ' of ' || v_max_seats || ' seats taken'
    );
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        NULL; -- All courses are within max_students capacity
END;
/

-- =============================================================================
-- TRIGGER: trg_enrollments_maintenance
-- Table  : ENROLLMENTS
-- Timing : BEFORE  Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R10
-- Note   : A statement-level trigger is the right level for maintenance mode
--          because the flag applies globally to the entire table operation,
--          not to individual column values. Blocking at BEFORE STATEMENT stops
--          the DML immediately before any row is processed (even 0-row DML).
-- Author : Cyuzuzo Lydivine | ID: 29670
-- =============================================================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'ENROLLMENTS table is locked for maintenance'
        );
    END IF;
END;
/

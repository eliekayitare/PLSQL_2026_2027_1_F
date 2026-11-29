-- ===========================================
-- SCRIPT  : 04_audit_cascade_triggers.sql
-- Phase   : 3 - Audit, cascade and statement-level triggers
-- Purpose : records every enrollment change, cascades a student's
--           non-Active status to enrollments, enforces capacity and
--           blocks enrollment DML during maintenance
-- Objects : trg_enrollments_audit, trg_students_status_cascade,
--           trg_enrollments_capacity, trg_enrollments_maintenance
-- Rules   : R7, R8, R4, R10
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
-- R4 and R10 are statement-level because they need the state after a
-- whole statement, not one row. A row-level trigger on ENROLLMENTS
-- that queried ENROLLMENTS would raise ORA-04091 (mutating table).
-- ===========================================

SET ECHO ON
SET SERVEROUTPUT ON SIZE UNLIMITED
SET SQLBLANKLINES ON
SET DEFINE OFF
SET LINESIZE 220
SET PAGESIZE 300
SET FEEDBACK ON
SET VERIFY OFF

COLUMN trigger_name FORMAT A32 HEADING 'TRIGGER'
COLUMN trigger_type FORMAT A18 HEADING 'TYPE'
COLUMN triggering_event FORMAT A34 HEADING 'EVENT'
COLUMN status FORMAT A10 HEADING 'STATUS'


-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    -- INSERTING, UPDATING and DELETING are PL/SQL booleans: they can
    -- drive IF, but they cannot appear inside the SQL VALUES clause.
    -- The row is therefore assembled in PL/SQL variables first.
    v_enrollment_id enrollments.enrollment_id%TYPE;
    v_student_id    enrollments.student_id%TYPE;
    v_course_id     enrollments.course_id%TYPE;
    v_action        CHAR(1);
    v_old_status    enrollments.status%TYPE;
    v_new_status    enrollments.status%TYPE;
    v_old_score     enrollments.score%TYPE;
    v_new_score     enrollments.score%TYPE;
    v_old_grade     enrollments.grade%TYPE;
    v_new_grade     enrollments.grade%TYPE;
BEGIN
    IF INSERTING THEN
        v_enrollment_id := :NEW.enrollment_id;
        v_student_id    := :NEW.student_id;
        v_course_id     := :NEW.course_id;
        v_action        := 'I';
        v_new_status    := :NEW.status;
        v_new_score     := :NEW.score;
        v_new_grade     := :NEW.grade;
    ELSIF UPDATING THEN
        v_enrollment_id := :NEW.enrollment_id;
        v_student_id    := :NEW.student_id;
        v_course_id     := :NEW.course_id;
        v_action        := 'U';
        v_old_status    := :OLD.status;
        v_new_status    := :NEW.status;
        v_old_score     := :OLD.score;
        v_new_score     := :NEW.score;
        v_old_grade     := :OLD.grade;
        v_new_grade     := :NEW.grade;
    ELSE
        v_enrollment_id := :OLD.enrollment_id;
        v_student_id    := :OLD.student_id;
        v_course_id     := :OLD.course_id;
        v_action        := 'D';
        v_old_status    := :OLD.status;
        v_old_score     := :OLD.score;
        v_old_grade     := :OLD.grade;
    END IF;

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
    ) VALUES (
        enrollment_audit_seq.NEXTVAL,
        v_enrollment_id,
        v_student_id,
        v_course_id,
        v_action,
        v_old_status,
        v_new_status,
        v_old_score,
        v_new_score,
        v_old_grade,
        v_new_grade
    );
    -- changed_by and changed_at come from the column defaults
    -- (USER and SYSTIMESTAMP), exactly as R7 requires.
END;
/


-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (UPPER(NVL(OLD.status, 'X')) = UPPER('Active')
      AND UPPER(NVL(NEW.status, 'X')) <> UPPER('Active'))
BEGIN
    UPDATE enrollments
    SET    status = trg_support_pkg.c_status_dropped
    WHERE  student_id = :OLD.student_id
    AND    UPPER(status) = UPPER(reg_constants_pkg.c_status_active);

    DBMS_OUTPUT.PUT_LINE(
        'Student ' || :OLD.student_id || ': ' || SQL%ROWCOUNT ||
        ' Active enrollment(s) set to ' ||
        trg_support_pkg.c_status_dropped);
END;
/


-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT (no FOR EACH ROW clause)
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    v_course_code courses.course_code%TYPE;
    v_max         courses.max_students%TYPE;
    v_active      NUMBER;
BEGIN
    -- One query for the whole statement. The table is no longer
    -- mutating at this point, so this is legal at statement level.
    SELECT c.course_code, c.max_students, COUNT(*)
    INTO   v_course_code, v_max, v_active
    FROM   courses c
           JOIN enrollments e ON e.course_id = c.course_id
    WHERE  UPPER(e.status) = UPPER(reg_constants_pkg.c_status_active)
    GROUP  BY c.course_code, c.max_students
    HAVING COUNT(*) > c.max_students
    ORDER  BY c.course_code
    FETCH FIRST 1 ROW ONLY;

    trg_support_pkg.raise_error(
        trg_support_pkg.c_err_course_full,
        v_course_code || ' has ' || v_active || ' of ' ||
        v_max || ' seats taken');
EXCEPTION
    WHEN NO_DATA_FOUND THEN
        NULL;   -- no course is over capacity
END;
/


-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT (no FOR EACH ROW clause)
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : GIRUMUGISHA UWURUKUNDO Leonce | ID: 20251SEN473
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    -- Statement level is the right level here: the flag does not vary
    -- by row, one check covers every row of the statement, and the
    -- check also blocks a statement that happens to match no rows.
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(
            trg_support_pkg.c_err_maintenance_mode,
            'No INSERT, UPDATE or DELETE on ENROLLMENTS is allowed');
    END IF;
END;
/


-- All eight triggers must compile and be ENABLED.
ALTER TRIGGER trg_enrollments_audit ENABLE;
ALTER TRIGGER trg_students_status_cascade ENABLE;
ALTER TRIGGER trg_enrollments_capacity ENABLE;
ALTER TRIGGER trg_enrollments_maintenance ENABLE;

SELECT trigger_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_ENROLLMENTS_AUDIT',
                        'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY',
                        'TRG_ENROLLMENTS_MAINTENANCE')
ORDER  BY trigger_name;

SELECT COUNT(*) AS compile_errors
FROM   user_errors
WHERE  type = 'TRIGGER'
AND    name IN ('TRG_ENROLLMENTS_AUDIT',
                'TRG_STUDENTS_STATUS_CASCADE',
                'TRG_ENROLLMENTS_CAPACITY',
                'TRG_ENROLLMENTS_MAINTENANCE');
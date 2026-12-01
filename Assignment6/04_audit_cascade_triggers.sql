-- ===========================================
-- FILE: 04_audit_cascade_triggers.sql (Phase 3)
-- Author : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Purpose : Record every enrollment change in ENROLLMENT_AUDIT
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action CHAR(1);
BEGIN
    v_action := CASE WHEN INSERTING THEN 'I'
                     WHEN UPDATING  THEN 'U'
                     ELSE 'D' END;

    -- :OLD is NULL on INSERT and :NEW is NULL on DELETE, so COALESCE picks the live side
    INSERT INTO enrollment_audit
        (audit_id, enrollment_id, student_id, course_id, action,
         old_status, new_status, old_score, new_score, old_grade, new_grade)
    VALUES
        (enrollment_audit_seq.NEXTVAL,
         COALESCE(:NEW.enrollment_id, :OLD.enrollment_id),
         COALESCE(:NEW.student_id,    :OLD.student_id),
         COALESCE(:NEW.course_id,     :OLD.course_id),
         v_action,
         :OLD.status, :NEW.status,
         :OLD.score,  :NEW.score,
         :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Purpose : Drop a student's Active enrollments when the student stops being Active
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN clause)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
    SET    status = 'Dropped'
    WHERE  student_id = :NEW.student_id
    AND    status     = reg_constants_pkg.c_enroll_active;

    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': '
                         || SQL%ROWCOUNT || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Purpose : After the statement, reject any course above max_students
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_cnt
              FROM   courses c
              JOIN   enrollments e ON e.course_id = c.course_id
              WHERE  e.status = reg_constants_pkg.c_enroll_active
              GROUP  BY c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students
              ORDER  BY c.course_code)
    LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            r.course_code || ' has ' || r.active_cnt || ' of ' || r.max_students
            || ' seats taken');
    END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Purpose : Block all changes to ENROLLMENTS while maintenance mode is on
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : MBABAZI KEZA Fidelis | ID: 20251SEN178
-- ===========================================
-- Why statement level: maintenance mode is one switch for the whole table, not
-- a property of any row. A statement trigger runs once, before any row is
-- touched, so the statement is stopped immediately and no row work is wasted.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                    'ENROLLMENTS cannot be changed right now');
    END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS
-- ============================================================
-- Project : INSY 8311 - Assignment 6: Triggers
-- File    : 04_audit_cascade_triggers.sql
-- Phase   : 3 - Audit, cascade and statement-level triggers
-- Author  : Munana Leslie | ID: 29638
-- Run as  : lecturer, connected to XEPDB1
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ============================================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_action CHAR(1);
BEGIN
    IF INSERTING THEN
        v_action := 'I';
    ELSIF UPDATING THEN
        v_action := 'U';
    ELSE
        v_action := 'D';
    END IF;

    -- For an INSERT the :OLD values are NULL, for a DELETE the :NEW
    -- values are NULL. User and time come from the column defaults.
    INSERT INTO enrollment_audit (audit_id, enrollment_id, student_id, course_id, action,
                                  old_status, new_status, old_score, new_score,
                                  old_grade, new_grade)
    VALUES (enrollment_audit_seq.NEXTVAL,
            NVL(:NEW.enrollment_id, :OLD.enrollment_id),
            NVL(:NEW.student_id, :OLD.student_id),
            NVL(:NEW.course_id, :OLD.course_id),
            v_action,
            :OLD.status, :NEW.status,
            :OLD.score,  :NEW.score,
            :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
-- The WHEN clause can only use plain SQL, not package constants, so the
-- value 'Active' is written in it. The body only runs when a student
-- changes from Active to any other status.
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
    v_dropped NUMBER;
BEGIN
    -- These updates fire the ENROLLMENTS triggers too (audit, capacity,
    -- maintenance), so every dropped enrollment is audited.
    UPDATE enrollments
    SET    status     = trg_support_pkg.c_enrollment_dropped
    WHERE  student_id = :OLD.student_id
    AND    status     = reg_constants_pkg.c_enrollment_active;

    v_dropped := SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE(v_dropped || ' enrollment(s) set to Dropped for student '
                         || :OLD.student_id);
END trg_students_status_cascade;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- README question 1: first try the capacity check (R4) inside a
-- BEFORE INSERT ROW trigger and test it with INSERT ... SELECT.
-- trg_try_capacity is only an experiment: it is dropped right after.
-- ------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_try_capacity
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_active NUMBER;
    v_max    courses.max_students%TYPE;
BEGIN
    -- a row trigger reading its own table: this is the mistake
    SELECT COUNT(*)
    INTO   v_active
    FROM   enrollments
    WHERE  course_id = :NEW.course_id
    AND    status    = reg_constants_pkg.c_enrollment_active;

    SELECT max_students
    INTO   v_max
    FROM   courses
    WHERE  course_id = :NEW.course_id;

    IF v_active >= v_max THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'experiment');
    END IF;
END trg_try_capacity;
/
SHOW ERRORS

BEGIN
    DBMS_OUTPUT.PUT_LINE('--- README question 1: INSERT ... SELECT with the row-level capacity check');
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    SELECT enrollment_seq.NEXTVAL, s.student_id, 105
    FROM   students s
    WHERE  s.student_id IN (1021, 1022);

    DBMS_OUTPUT.PUT_LINE('UNEXPECTED: no error was raised');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
        DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
        ROLLBACK;
END;
/

DROP TRIGGER trg_try_capacity;

-- ============================================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
-- Statement level, so it runs once after the whole statement is done.
-- At that moment ENROLLMENTS is not mutating, so one query can look at
-- all the rows. If a course is over capacity the statement is undone.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    FOR r IN (SELECT c.course_code,
                     c.max_students,
                     COUNT(*) AS active_count
              FROM   courses c
                     JOIN enrollments e ON e.course_id = c.course_id
              WHERE  e.status = reg_constants_pkg.c_enrollment_active
              GROUP  BY c.course_id, c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students
              ORDER  BY c.course_code)
    LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    r.course_code || ' has ' || r.active_count
                                    || ' active enrollments for ' || r.max_students
                                    || ' seats');
    END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Munana Leslie | ID: 29638
-- ============================================================
-- Why statement level is the right level for R10: the rule is about the
-- statement as a whole ("no INSERT, UPDATE or DELETE is allowed"), not
-- about the data of any row. A statement-level BEFORE trigger runs once,
-- before the first row is touched, and it also stops statements that
-- affect zero rows. A row trigger would run once per row, only after
-- the statement had started, and would need the same check again and
-- again.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                    'ENROLLMENTS cannot be changed now');
    END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

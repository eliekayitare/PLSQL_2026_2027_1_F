-- ============================================================================
-- SCRIPT: 04_audit_cascade_triggers.sql
-- PHASE : Phase 3 - Audit, cascade and statement-level triggers
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Purpose : writes one ENROLLMENT_AUDIT row for every inserted,
--           updated or deleted enrollment (old and new values)
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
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

    -- for an INSERT the :OLD values are NULL, for a DELETE the :NEW values are NULL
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

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Purpose : when a student stops being 'Active', all of the
--           student's Active enrollments become 'Dropped'
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
-- Note: the WHEN clause is plain SQL, so it cannot read package constants;
-- this is the only place where 'Active' is typed as a literal.
-- The UPDATE below fires the ENROLLMENTS triggers too (audit, capacity,
-- maintenance), so the dropped enrollments are also audited.
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
       SET status = trg_support_pkg.c_status_dropped
     WHERE student_id = :NEW.student_id
       AND status = reg_constants_pkg.c_enroll_active;

    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status
                         || ': ' || SQL%ROWCOUNT || ' enrollment(s) set to '
                         || trg_support_pkg.c_status_dropped);
END trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Purpose : after the whole statement, checks that no course has
--           more Active enrollments than max_students
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
-- Note: a statement-level trigger is allowed to query ENROLLMENTS because
-- the statement is finished, so the table is no longer "mutating".
-- If the error is raised, the whole INSERT/UPDATE statement is undone.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    FOR r IN (SELECT c.course_code,
                     c.max_students,
                     COUNT(*) AS active_count
                FROM enrollments e
                JOIN courses c ON c.course_id = e.course_id
               WHERE e.status = reg_constants_pkg.c_enroll_active
               GROUP BY c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students)
    LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    r.course_code || ' would have ' || r.active_count
                                    || ' Active enrollments for ' || r.max_students || ' seats');
    END LOOP;
END trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Purpose : blocks every INSERT, UPDATE and DELETE on ENROLLMENTS
--           while maintenance mode is on
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Hirwa Elysee | ID: 29058
-- ===========================================
-- Why statement level: the rule does not depend on any row's values, only on
-- the maintenance flag. A statement trigger checks the flag once per
-- statement (not once per row), stops the statement before any row is
-- touched, and even fires when the statement affects 0 rows.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                    'ENROLLMENTS cannot be changed right now');
    END IF;
END trg_enrollments_maintenance;
/

SELECT trigger_name, table_name, trigger_type, status
  FROM user_triggers
 WHERE trigger_name IN ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
 ORDER BY trigger_name;

-- ============================================================================
-- README question 1 experiment: the capacity check (R4) in a ROW trigger
-- First I put the R4 check in a BEFORE INSERT row trigger (the same check I
-- tried in trg_enrollments_before_insert). It reads ENROLLMENTS, the table
-- the trigger is on. With INSERT ... SELECT this gives ORA-04091.
-- The experiment trigger is dropped right after the test.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_r4_row_experiment
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_active NUMBER;
    v_max    NUMBER;
BEGIN
    SELECT COUNT(*)
      INTO v_active
      FROM enrollments
     WHERE course_id = :NEW.course_id
       AND status = reg_constants_pkg.c_enroll_active;

    SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;

    IF v_active >= v_max THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full);
    END IF;
END;
/

BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    SELECT enrollment_seq.NEXTVAL, 1010, 103 FROM dual;
    DBMS_OUTPUT.PUT_LINE('Insert worked (not expected)');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('INSERT ... SELECT failed: ' || SQLERRM);
END;
/

DROP TRIGGER trg_r4_row_experiment;

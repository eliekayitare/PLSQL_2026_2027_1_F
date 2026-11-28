SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Purpose : writes one ENROLLMENT_AUDIT row for every inserted, updated
--           or deleted enrollment, with the old and new values
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Kalisa Jedidia | ID: 29565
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

    -- For an INSERT every :OLD value is NULL, for a DELETE every :NEW value is NULL
    INSERT INTO enrollment_audit
           (audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade)
    VALUES (enrollment_audit_seq.NEXTVAL,
            COALESCE(:NEW.enrollment_id, :OLD.enrollment_id),
            COALESCE(:NEW.student_id,    :OLD.student_id),
            COALESCE(:NEW.course_id,     :OLD.course_id),
            v_action,
            :OLD.status, :NEW.status,
            :OLD.score,  :NEW.score,
            :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Purpose : when a student stops being Active, drops all of his or her
--           Active enrollments and prints how many were changed
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
-- A WHEN clause cannot use package constants, so 'Active' is written out there.
-- These updates fire the ENROLLMENTS triggers too (audit, capacity, maintenance).
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
    v_changed NUMBER;
BEGIN
    UPDATE enrollments
    SET    status     = 'Dropped'
    WHERE  student_id = :NEW.student_id
    AND    status     = reg_constants_pkg.c_enrollment_active;

    v_changed := SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status
                         || ': ' || v_changed || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/

-- -------------------------------------------
-- README question 1: the capacity check in a ROW trigger.
-- I use a temporary trigger on the same event as trg_enrollments_before_insert
-- (BEFORE INSERT, row level) so that the real trigger stays untouched.
-- It reads ENROLLMENTS, which a row trigger must NOT do. The INSERT ... SELECT
-- below must fail with ORA-04091 (table is mutating). Screenshot this output.
-- -------------------------------------------
CREATE OR REPLACE TRIGGER trg_try_capacity_in_row
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_taken NUMBER;
    v_max   NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO   v_taken
    FROM   enrollments
    WHERE  course_id = :NEW.course_id
    AND    status    = reg_constants_pkg.c_enrollment_active;

    SELECT max_students
    INTO   v_max
    FROM   courses
    WHERE  course_id = :NEW.course_id;

    IF v_taken >= v_max THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'try');
    END IF;
END trg_try_capacity_in_row;
/

BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    SELECT enrollment_seq.NEXTVAL, student_id, 115
    FROM   students
    WHERE  student_id IN (1021, 1022);

    DBMS_OUTPUT.PUT_LINE('No error (this should NOT happen)');
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('SQLCODE : ' || SQLCODE);
        DBMS_OUTPUT.PUT_LINE('SQLERRM : ' || SQLERRM);
END;
/

-- The experiment is over, the temporary trigger is removed
DROP TRIGGER trg_try_capacity_in_row;

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Purpose : after the statement has finished, looks for any course with
--           more Active enrollments than max_students and refuses the
--           whole statement if it finds one
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
-- Statement level is the right level: when it runs the table is no longer
-- mutating, so one GROUP BY / HAVING query can look at every row at once.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    FOR r IN (SELECT c.course_code,
                     c.max_students,
                     COUNT(*) AS taken
              FROM   enrollments e
              JOIN   courses c ON c.course_id = e.course_id
              WHERE  e.status = reg_constants_pkg.c_enrollment_active
              GROUP  BY c.course_id, c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students)
    LOOP
        -- the error undoes the whole INSERT or UPDATE statement
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    r.course_code || ' has ' || r.taken
                                    || ' Active enrollments for ' || r.max_students || ' seats');
    END LOOP;
END trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Purpose : refuses every change to ENROLLMENTS while maintenance mode is on
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Kalisa Jedidia | ID: 29565
-- ===========================================
-- Why statement level: the rule is about the whole statement, not about one
-- row. The switch is the same for every row, so it is checked once, before any
-- row is touched (even a statement that would change 0 rows is refused),
-- instead of once for every row.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                    'ENROLLMENTS cannot be changed right now');
    END IF;
END trg_enrollments_maintenance;
/

-- Check that the four triggers compiled and are enabled
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
ORDER  BY trigger_name;
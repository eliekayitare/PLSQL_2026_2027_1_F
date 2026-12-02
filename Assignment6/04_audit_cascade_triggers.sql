-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Henriette Uwamariya | ID: 29585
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
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
    SET    status = 'Dropped'
    WHERE  student_id = :NEW.student_id
    AND    status = 'Active';

    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': '
        || SQL%ROWCOUNT || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    -- Statement level: the statement has finished, so ENROLLMENTS is no
    -- longer mutating and all Active enrollments can be counted safely.
    FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS taken
              FROM   courses c
              JOIN   enrollments e ON e.course_id = c.course_id
              WHERE  e.status = 'Active'
              GROUP  BY c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students
              FETCH FIRST 1 ROW ONLY)
    LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            r.course_code || ' has ' || r.taken || ' of '
            || r.max_students || ' seats taken');
    END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Henriette Uwamariya | ID: 29585
-- ===========================================
-- Why statement level: maintenance mode is a switch for the whole table,
-- not a property of any row. It is checked once before the statement
-- starts, so nothing is touched and the check is not repeated per row.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
            'No changes to ENROLLMENTS are allowed right now');
    END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

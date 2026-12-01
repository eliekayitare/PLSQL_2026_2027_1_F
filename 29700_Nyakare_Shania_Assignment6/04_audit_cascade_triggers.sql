-- ============================================================================
-- SCRIPT: 04_audit_cascade_triggers.sql
-- PHASE : Phase 3 - Audit, Cascade and Statement-Level Triggers
-- Author: Nyakare Shania | ID: 29700
-- ============================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- One row in ENROLLMENT_AUDIT for every inserted, updated or deleted enrollment.
-- :OLD is NULL for an INSERT and :NEW is NULL for a DELETE, so the columns fill themselves.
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

    INSERT INTO enrollment_audit
        (audit_id, enrollment_id, student_id, course_id, action,
         old_status, new_status, old_score, new_score, old_grade, new_grade)
    VALUES
        (enrollment_audit_seq.NEXTVAL,
         NVL(:NEW.enrollment_id, :OLD.enrollment_id),
         NVL(:NEW.student_id,    :OLD.student_id),
         NVL(:NEW.course_id,     :OLD.course_id),
         v_action,
         :OLD.status, :NEW.status,
         :OLD.score,  :NEW.score,
         :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW, with WHEN
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- The WHEN clause keeps the body from running unless the student changes from Active to another status.
-- A WHEN clause is plain SQL and cannot read a package constant, so 'Active' is typed there.
-- The updates on ENROLLMENTS fire the ENROLLMENTS triggers (audit, capacity, maintenance).
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
    v_rows NUMBER;
BEGIN
    UPDATE enrollments
       SET status = 'Dropped'
     WHERE student_id = :NEW.student_id
       AND status = reg_constants_pkg.c_status_active;

    v_rows := SQL%ROWCOUNT;
    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': ' || v_rows
                         || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- Runs once, after the whole statement. At that moment ENROLLMENTS is no longer mutating, so it can be read.
-- One query (GROUP BY and HAVING) looks for a course with more Active enrollments than max_students.
-- If one is found the error undoes the whole statement.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_count
                FROM enrollments e
                JOIN courses c ON c.course_id = e.course_id
               WHERE e.status = reg_constants_pkg.c_status_active
               GROUP BY c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students)
    LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    r.course_code || ' has ' || r.active_count
                                    || ' of ' || r.max_students || ' seats taken');
    END LOOP;
END trg_enrollments_capacity;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Nyakare Shania | ID: 29700
-- ===========================================
-- Rule R10 is about the statement, not about a row: while maintenance mode is on, nothing may run on ENROLLMENTS.
-- A statement-level trigger fires once, before any row is touched, even when the statement affects zero rows.
-- A row-level trigger would not fire at all for a statement that matches no row.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                    'ENROLLMENTS cannot be changed now');
    END IF;
END trg_enrollments_maintenance;
/

-- Check: all four triggers must be ENABLED and VALID
SELECT t.trigger_name, t.table_name, t.status AS trigger_status, o.status AS object_status
  FROM user_triggers t
  JOIN user_objects  o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
 WHERE t.trigger_name IN ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                          'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
 ORDER BY t.trigger_name;

-- ============================================================================
-- README question 1: the experiment (kept as a comment so the script runs without error)
-- 1) Remove the comment marks from the block below, run it alone and take the screenshot.
-- 2) The error is ORA-04091 (table ENROLLMENTS is mutating). The ROLLBACK and the
--    DROP TRIGGER at the end remove everything of the experiment.
-- 3) Put the comment marks back before you commit the file.
-- ============================================================================
-- CREATE OR REPLACE TRIGGER trg_enrollments_capacity_try
-- BEFORE INSERT ON enrollments
-- FOR EACH ROW
-- DECLARE
--     v_active NUMBER;
-- BEGIN
--     SELECT COUNT(*) INTO v_active FROM enrollments WHERE course_id = :NEW.course_id;
-- END;
-- /
--
-- INSERT INTO enrollments (enrollment_id, student_id, course_id, status)
-- SELECT (SELECT MAX(enrollment_id) FROM enrollments) + ROWNUM, s.student_id, 103, 'Active'
--   FROM students s
--  WHERE s.student_id IN (1011, 1012);
--
-- ROLLBACK;
-- DROP TRIGGER trg_enrollments_capacity_try;
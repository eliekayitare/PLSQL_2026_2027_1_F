-- ============================================================
-- Assignment 6 | Phase 3 : Audit, cascade and statement-level triggers
-- Author   : Uwera Justine | ID: 28866
-- ============================================================

-- ============================================================
-- TRIGGER : trg_enrollments_audit
-- Purpose : Log all INSERT, UPDATE, and DELETE operations on ENROLLMENTS
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Uwera Justine | ID: 28866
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

  -- :OLD is NULL on INSERT and :NEW is NULL on DELETE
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
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_students_status_cascade
-- Purpose : Drop all Active enrollments when a student leaves Active status
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Uwera Justine | ID: 28866
-- ============================================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
  v_changed NUMBER;
BEGIN
  -- These updates fire the ENROLLMENTS triggers too (audit, capacity, maintenance)
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND    status     = 'Active';

  v_changed := SQL%ROWCOUNT;
  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status
                       || ': ' || v_changed || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_enrollments_capacity
-- Purpose : Enforce course max_students limit after statement completion (avoids ORA-04091)
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Uwera Justine | ID: 28866
-- ============================================================
-- Statement level on purpose: a row-level trigger may not read ENROLLMENTS
-- (ORA-04091), but after the statement has finished the table can be queried.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_count
            FROM   courses c
            JOIN   enrollments e ON e.course_id = c.course_id
            WHERE  e.status = 'Active'
            GROUP BY c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students)
  LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
      r.course_code || ' has ' || r.active_count || ' of ' || r.max_students || ' seats taken');
  END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ============================================================
-- TRIGGER : trg_enrollments_maintenance
-- Purpose : Block all DML on ENROLLMENTS when maintenance mode is enabled
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Uwera Justine | ID: 28866
-- ============================================================
-- Statement level is right here because the decision does not depend on any
-- row: it is one yes/no check on the maintenance flag. It runs once, before
-- any row is touched, and it also blocks statements that would affect 0 rows.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

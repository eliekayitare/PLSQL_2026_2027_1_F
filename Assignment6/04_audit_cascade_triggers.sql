-- =====================================================================
-- Assignment 6 - Phase 3 : Audit, cascade and statement-level triggers
-- Author : Qketzia Mpole | ID: 29027
-- Branch : 29027_qketzia_mpole_assignment6
-- =====================================================================
SET SERVEROUTPUT ON;

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Qketzia Mpole | ID: 29027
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

  INSERT INTO enrollment_audit (
    audit_id, enrollment_id, student_id, course_id, action,
    old_status, new_status, old_score, new_score, old_grade, new_grade,
    changed_by, changed_at
  ) VALUES (
    enrollment_audit_seq.NEXTVAL,
    NVL(:NEW.enrollment_id, :OLD.enrollment_id),
    NVL(:NEW.student_id,    :OLD.student_id),
    NVL(:NEW.course_id,     :OLD.course_id),
    v_action,
    :OLD.status, :NEW.status,
    :OLD.score,  :NEW.score,
    :OLD.grade,  :NEW.grade,
    USER, SYSTIMESTAMP
  );
END;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
  v_rows NUMBER;
BEGIN
  -- This UPDATE fires the ENROLLMENTS triggers (maintenance, audit, capacity).
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND    status     = 'Active';

  v_rows := SQL%ROWCOUNT;
  DBMS_OUTPUT.PUT_LINE('Cascade: ' || v_rows ||
                       ' Active enrollment(s) dropped for student ' || :NEW.student_id);
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
-- Statement level is required: the rule needs to see ALL rows of the
-- table after the statement finishes. A row-level trigger would hit
-- ORA-04091 (mutating table) if it queried ENROLLMENTS during INSERT ... SELECT.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
  CURSOR c_over IS
    SELECT c.course_code,
           COUNT(*)     AS cnt,
           c.max_students
    FROM   enrollments e
    JOIN   courses c ON c.course_id = e.course_id
    WHERE  e.status = 'Active'
    GROUP  BY c.course_id, c.course_code, c.max_students
    HAVING COUNT(*) > c.max_students;

  r_over c_over%ROWTYPE;
BEGIN
  OPEN c_over;
  FETCH c_over INTO r_over;

  IF c_over%FOUND THEN
    CLOSE c_over;
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_course_full,
      r_over.course_code || ' has ' || r_over.cnt || ' of ' ||
      r_over.max_students || ' seats taken');
  END IF;

  CLOSE c_over;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Qketzia Mpole | ID: 29027
-- ===========================================
-- Statement level is correct: the maintenance flag is a session/statement
-- gate, not row data. One check per statement is enough, it covers INSERT ...
-- SELECT and multi-row DML, and it does not need :NEW or :OLD.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
DECLARE
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(
      trg_support_pkg.c_err_maintenance_mode,
      'ENROLLMENTS is locked while maintenance mode is ON');
  END IF;
END;
/

-- Phase 3: audit, cascade and statement-level triggers

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Inema Laure | ID: 28954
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
-- Author  : [Laure Inema] | ID: 28954
-- ===========================================

CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND (NEW.status IS NULL OR NEW.status <> 'Active'))
DECLARE
  c_dropped CONSTANT VARCHAR2(20) := 'Dropped';
BEGIN
  UPDATE enrollments
  SET    status = c_dropped
  WHERE  student_id = :NEW.student_id
  AND    status = reg_constants_pkg.c_enrollment_active;

  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': ' || SQL%ROWCOUNT ||
                       ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : [Inema Laure] | ID: [28954]
-- ===========================================

CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_count
            FROM   courses c
            JOIN   enrollments e ON e.course_id = c.course_id
            WHERE  e.status = reg_constants_pkg.c_enrollment_active
            GROUP  BY c.course_id, c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students) LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
      r.course_code || ' has ' || r.active_count || ' of ' || r.max_students ||
      ' seats taken');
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
-- Author  : [Inema Laure] | ID: 28954
-- ===========================================

CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
      'ENROLLMENTS is read-only during maintenance');
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

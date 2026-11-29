-- ===========================================
-- Assignment 6 - Phase 3: Audit, cascade and statement-level triggers
-- Author : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
SET SERVEROUTPUT ON SIZE UNLIMITED

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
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

  -- R7: old values are NULL on INSERT, new values are NULL on DELETE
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
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN

  -- R8: only runs when the student stops being Active (WHEN clause)
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND    status = 'Active';

  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status ||
                       ': ' || SQL%ROWCOUNT || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
  v_code  courses.course_code%TYPE;
  v_max   courses.max_students%TYPE;
  v_taken PLS_INTEGER;
BEGIN

  -- R4: one query for any course with more Active enrollments than seats
  BEGIN
    SELECT course_code, max_students, taken
    INTO   v_code, v_max, v_taken
    FROM  (SELECT c.course_code, c.max_students, COUNT(*) AS taken
           FROM   courses c
           JOIN   enrollments e ON e.course_id = c.course_id
           WHERE  e.status = 'Active'
           GROUP  BY c.course_id, c.course_code, c.max_students
           HAVING COUNT(*) > c.max_students
           ORDER  BY c.course_code)
    WHERE ROWNUM = 1;

    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
      v_code || ' has ' || v_taken || ' of ' || v_max || ' seats taken');
  EXCEPTION WHEN NO_DATA_FOUND THEN
    NULL;   -- no course is over capacity
  END;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Kamikazi Carmen Mignonne | ID: 28848
-- ===========================================
-- Why statement level: maintenance mode does not depend on the data of any row.
-- It is one yes/no check, so running it once per statement, before any row is
-- touched, is cheaper than per row. It also blocks statements that affect zero rows.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                'ENROLLMENTS is locked by the Registrar');
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

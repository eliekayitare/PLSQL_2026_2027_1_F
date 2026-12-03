-- ===========================================
-- FILE    : 04_audit_cascade_triggers.sql   (Phase 3)
-- Purpose : audit trail, status cascade and the two statement-level
--           triggers; includes the README question 1 experiment
-- Run as  : lecturer, F5 (after 03)
-- Author  : Rwigamba Irakoze Corban 20251SEN254
-- ===========================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Rwigamba Irakoze Corban 20251SEN254
-- ===========================================
-- AFTER, so it records the final values (after rounding and grading).
-- On INSERT the :OLD values are NULL, on DELETE the :NEW values are NULL.
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action enrollment_audit.action%TYPE;
BEGIN
  v_action := CASE
                WHEN INSERTING THEN 'I'
                WHEN UPDATING  THEN 'U'
                ELSE 'D'
              END;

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
SHOW ERRORS TRIGGER trg_enrollments_audit

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Rwigamba Irakoze Corban 20251SEN254
-- ===========================================
-- The WHEN clause is plain SQL and cannot read package constants, so
-- 'Active' is written here; it is the same value as
-- reg_constants_pkg.c_student_active. The body only runs when a student
-- leaves 'Active'. Its UPDATE fires the ENROLLMENTS triggers too
-- (audit, capacity, maintenance), none of which reads STUDENTS.
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
  SET    status     = trg_support_pkg.c_enroll_dropped
  WHERE  student_id = :NEW.student_id
  AND    status     = reg_constants_pkg.c_enroll_active;

  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ' is now ' || :NEW.status
                       || ': ' || SQL%ROWCOUNT || ' enrollment(s) set to '
                       || trg_support_pkg.c_enroll_dropped);
END trg_students_status_cascade;
/
SHOW ERRORS TRIGGER trg_students_status_cascade

-- ===========================================
-- README question 1 experiment
-- Step 1: put the R4 capacity check inside the ROW-level insert trigger.
--         It has to count ENROLLMENTS, the table the trigger is on.
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
  v_max    courses.max_students%TYPE;
  v_taken  NUMBER;
BEGIN
  :NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
  :NEW.status          := NVL(:NEW.status, reg_constants_pkg.c_enroll_active);

  SELECT status, gpa INTO v_status, v_gpa
  FROM   students WHERE student_id = :NEW.student_id;

  SELECT course_code, max_students INTO v_code, v_max
  FROM   courses WHERE course_id = :NEW.course_id;

  IF v_status <> reg_constants_pkg.c_student_active THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
        'student ' || :NEW.student_id || ' is ' || v_status);
  END IF;

  IF TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) / 100) * 100 = reg_constants_pkg.c_level_500
     AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
        'student ' || :NEW.student_id || ' has GPA ' || TO_CHAR(v_gpa, 'FM0.00')
        || ', ' || v_code || ' needs ' || TO_CHAR(reg_constants_pkg.c_min_gpa_500, 'FM0.0'));
  END IF;

  -- R4 attempt: count the Active enrollments of this course
  SELECT COUNT(*) INTO v_taken
  FROM   enrollments
  WHERE  course_id = :NEW.course_id
  AND    status    = reg_constants_pkg.c_enroll_active;

  IF v_taken >= v_max THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
        v_code || ' has ' || v_taken || ' of ' || v_max || ' seats taken');
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    NULL;
END trg_enrollments_before_insert;
/

-- Step 2: test it with INSERT ... SELECT (take the screenshot of this output)
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  SELECT enrollment_seq.NEXTVAL, 1020, 104 FROM dual;
  DBMS_OUTPUT.PUT_LINE('Inserted - no error');
  ROLLBACK;
EXCEPTION
  WHEN OTHERS THEN
    DBMS_OUTPUT.PUT_LINE('README Q1 - SQLCODE = ' || SQLCODE);
    DBMS_OUTPUT.PUT_LINE(SQLERRM);
END;
/

-- Step 3: put back the real trigger from Phase 2 (without the capacity
--         check); rule R4 moves to the statement-level trigger below.
CREATE OR REPLACE TRIGGER trg_enrollments_before_insert
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_status students.status%TYPE;
  v_gpa    students.gpa%TYPE;
  v_code   courses.course_code%TYPE;
BEGIN
  -- R2: defaults
  :NEW.enrollment_date := NVL(:NEW.enrollment_date, TRUNC(SYSDATE));
  :NEW.status          := NVL(:NEW.status, reg_constants_pkg.c_enroll_active);

  SELECT status, gpa INTO v_status, v_gpa
  FROM   students WHERE student_id = :NEW.student_id;

  SELECT course_code INTO v_code
  FROM   courses WHERE course_id = :NEW.course_id;

  -- R3: only Active students
  IF v_status <> reg_constants_pkg.c_student_active THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_student_not_active,
        'student ' || :NEW.student_id || ' is ' || v_status);
  END IF;

  -- R11: 500-level courses need GPA 3.0 (level = number in the code / 100)
  IF TRUNC(TO_NUMBER(REGEXP_SUBSTR(v_code, '[0-9]+')) / 100) * 100 = reg_constants_pkg.c_level_500
     AND NVL(v_gpa, 0) < reg_constants_pkg.c_min_gpa_500 THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_gpa_too_low,
        'student ' || :NEW.student_id || ' has GPA ' || TO_CHAR(v_gpa, 'FM0.00')
        || ', ' || v_code || ' needs ' || TO_CHAR(reg_constants_pkg.c_min_gpa_500, 'FM0.0'));
  END IF;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    NULL;   -- unknown student or course: the foreign key rejects the row
END trg_enrollments_before_insert;
/
SHOW ERRORS TRIGGER trg_enrollments_before_insert

-- trg_enrollments_score FOLLOWS this trigger, so recompile it now
ALTER TRIGGER trg_enrollments_score COMPILE;

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Rwigamba Irakoze Corban 20251SEN254
-- ===========================================
-- Runs once, after the whole statement. ENROLLMENTS is no longer
-- mutating, so it may be queried. Raising an error undoes the statement.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS taken
            FROM   enrollments e
            JOIN   courses c ON c.course_id = e.course_id
            WHERE  e.status = reg_constants_pkg.c_enroll_active
            GROUP  BY c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students) LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
        r.course_code || ' has ' || r.taken || ' of ' || r.max_students || ' seats taken');
  END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS TRIGGER trg_enrollments_capacity

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Rwigamba Irakoze Corban 20251SEN254
-- ===========================================
-- Why statement level: the rule is about the statement, not about any
-- row. It needs no :NEW/:OLD values, it must block the statement even
-- when it touches 0 rows, and it is checked once instead of once per
-- row. BEFORE means nothing has changed yet when the error is raised.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
        'no changes to ENROLLMENTS until the Registrar switches it off');
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS TRIGGER trg_enrollments_maintenance

SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

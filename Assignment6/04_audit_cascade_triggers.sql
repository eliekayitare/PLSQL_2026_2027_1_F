-- ============================================================
-- INSY 8311 - Assignment 6 : Guarding the Registrar Data
-- File    : 04_audit_cascade_triggers.sql   (Phase 3)
-- Author  : Munezero Sandra | ID: 28759
-- Purpose : audit, cascade and statement-level triggers
-- Note    : no COMMIT / ROLLBACK inside any trigger
-- ============================================================
SET SERVEROUTPUT ON SIZE UNLIMITED


-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
-- Purpose : one ENROLLMENT_AUDIT row for every inserted, updated or deleted
--           enrollment. AFTER, because we only want to log what was really
--           saved (the BEFORE triggers may still change or reject the row).
--           For an INSERT :OLD is NULL, for a DELETE :NEW is NULL, so the
--           old/new columns are filled correctly without extra IFs.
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
  ELSIF DELETING THEN
    v_action := 'D';
  END IF;

  INSERT INTO enrollment_audit
         (audit_id, enrollment_id, student_id, course_id, action,
          old_status, new_status, old_score, new_score, old_grade, new_grade)
  VALUES (enrollment_audit_seq.NEXTVAL,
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
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
-- Purpose : when a student changes from 'Active' to any other status, that
--           student's Active enrollments become 'Dropped'.
-- Note    : the UPDATE below is a new statement, so it fires the ENROLLMENTS
--           triggers too (maintenance, audit, capacity). It does not fire
--           trg_enrollments_score because that trigger only watches score, grade.
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
  v_dropped PLS_INTEGER;
BEGIN
  UPDATE enrollments
     SET status = 'Dropped'
   WHERE student_id = :OLD.student_id
     AND status = 'Active';

  v_dropped := SQL%ROWCOUNT;
  DBMS_OUTPUT.PUT_LINE('Student ' || :OLD.student_id || ' is now ' || :NEW.status || ': '
                       || v_dropped || ' active enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS TRIGGER trg_students_status_cascade

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
-- Purpose : after the whole statement, no course may have more Active
--           enrollments than max_students. Raising the error undoes the
--           complete statement.
-- Note    : it is statement-level because counting the rows of ENROLLMENTS
--           from a row-level trigger on ENROLLMENTS gives ORA-04091 (mutating
--           table). It checks every course, not only the ones touched.
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code,
                   c.max_students,
                   COUNT(*) AS active_count
              FROM courses c
              JOIN enrollments e ON e.course_id = c.course_id
             WHERE e.status = 'Active'
             GROUP BY c.course_id, c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students
             ORDER BY c.course_code) LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                r.course_code || ' has ' || r.active_count
                                || ' of ' || r.max_students || ' seats taken');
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
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
-- Why statement-level: the rule does not depend on any row value. It is a
-- yes/no decision for the whole statement, so it is checked ONCE, before any
-- row is touched. A row-level trigger would repeat the same check for every
-- row, and would not run at all when the statement matches zero rows.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                'ENROLLMENTS cannot be changed while the Registrar is in maintenance');
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS TRIGGER trg_enrollments_maintenance

-- ============================================================
-- EXPERIMENT FOR README QUESTION 1 (keep the screenshot of the output)
-- Rule R4 written as a ROW-level BEFORE INSERT trigger on ENROLLMENTS.
-- The temporary trigger is dropped again at the end of this section.
-- ============================================================

-- ===========================================
-- TRIGGER : trg_exp_capacity_row   (TEMPORARY - experiment only)
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: ROW
-- Events  : INSERT
-- Rules   : R4 (wrong level on purpose)
-- Author  : Munezero Sandra | ID: 28759
-- ===========================================
CREATE OR REPLACE TRIGGER trg_exp_capacity_row
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
  v_active NUMBER;
  v_max    courses.max_students%TYPE;
BEGIN
  SELECT COUNT(*) INTO v_active             
    FROM enrollments
   WHERE course_id = :NEW.course_id AND status = 'Active';

  SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;

  IF v_active >= v_max THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'experiment');
  END IF;
END trg_exp_capacity_row;
/

PROMPT === Experiment: a single-row INSERT ... VALUES, then a multi-row INSERT ... SELECT ===
BEGIN
  INSERT INTO enrollments (enrollment_id, student_id, course_id)
  SELECT enrollment_seq.NEXTVAL, student_id, 104
    FROM (SELECT student_id
            FROM students
           WHERE status = 'Active' AND gpa >= 3.0
             AND student_id NOT IN (SELECT student_id FROM enrollments WHERE course_id = 104)
             AND ROWNUM <= 2);
  DBMS_OUTPUT.PUT_LINE('INSERT ... SELECT worked: ' || SQL%ROWCOUNT || ' row(s)');
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
  DBMS_OUTPUT.PUT_LINE('SQLERRM = ' || SQLERRM);
END;
/
ROLLBACK;

DROP TRIGGER trg_exp_capacity_row;

SELECT trigger_name FROM user_triggers WHERE trigger_name = 'TRG_EXP_CAPACITY_ROW';  
COLUMN trigger_name FORMAT A30
COLUMN table_name FORMAT A40
COLUMN trigger_type FORMAT A40
COLUMN triggering_event FORMAT A40
COLUMN status FORMAT A10
PROMPT === Phase 3 triggers created ===
SELECT trigger_name, table_name, trigger_type, triggering_event, status
  FROM user_triggers
 ORDER BY table_name, trigger_name;

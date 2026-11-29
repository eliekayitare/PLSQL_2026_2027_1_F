-- =====================================================
-- 04_audit_cascade_triggers.sql  |  Phase 3
-- Audit, cascade and statement-level triggers
-- Author: Sharangabo Marvin Joseph | ID: 29729
-- =====================================================
SET SERVEROUTPUT ON

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action CHAR(1);
BEGIN
  -- Which event fired the trigger?
  IF INSERTING THEN
    v_action := 'I';
  ELSIF UPDATING THEN
    v_action := 'U';
  ELSE
    v_action := 'D';
  END IF;

  -- On INSERT the :OLD values are NULL, on DELETE the :NEW values are NULL.
  -- changed_by and changed_at are filled by their DEFAULTs.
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
END;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')   -- no colons in WHEN
BEGIN
  -- Drop all Active enrollments of this student
  -- (this UPDATE fires the ENROLLMENTS triggers too, e.g. the audit)
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND    status = 'Active';

  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) of student ' ||
                       :NEW.student_id || ' set to Dropped');
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  -- Runs once, after the whole statement, so reading ENROLLMENTS is safe here.
  -- One query finds any course with too many Active enrollments.
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS active_count
            FROM   enrollments e
            JOIN   courses c ON c.course_id = e.course_id
            WHERE  e.status = 'Active'
            GROUP  BY c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students)
  LOOP
    -- Raising the error undoes the whole statement
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                r.course_code || ' has ' || r.active_count ||
                                ' of ' || r.max_students || ' seats taken');
  END LOOP;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Sharangabo Marvin Joseph | ID: 29729
-- ===========================================
-- Why statement level: the rule does not depend on any row's values.
-- It only needs to be checked once per statement, before any row is touched,
-- and it blocks the statement even when it would change 0 rows.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                'no changes to ENROLLMENTS allowed');
  END IF;
END;
/

-- ---------- Check that all 8 triggers compiled ----------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

SELECT name, line, text
FROM   user_errors
WHERE  type = 'TRIGGER';

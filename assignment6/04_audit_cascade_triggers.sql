---Phase 3 – 04_audit_cascade_triggers.sql---
-- TRIGGER : trg_enrollments_audit | ENROLLMENTS | AFTER | ROW | INSERT OR UPDATE OR DELETE | R7
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action CHAR(1);
BEGIN
  v_action := CASE WHEN INSERTING THEN 'I' WHEN UPDATING THEN 'U' ELSE 'D' END;
  INSERT INTO enrollment_audit
    (audit_id, enrollment_id, student_id, course_id, action,
     old_status, new_status, old_score, new_score, old_grade, new_grade)
  VALUES
    (enrollment_audit_seq.NEXTVAL,
     COALESCE(:NEW.enrollment_id, :OLD.enrollment_id),
     COALESCE(:NEW.student_id,    :OLD.student_id),
     COALESCE(:NEW.course_id,     :OLD.course_id),
     v_action,
     :OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade);
END;
/
-- TRIGGER : trg_students_status_cascade | STUDENTS | AFTER | ROW + WHEN | UPDATE OF status | R8
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments SET status = 'Dropped'
  WHERE student_id = :NEW.student_id AND status = 'Active';
  DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': ' || SQL%ROWCOUNT ||
                       ' enrollment(s) set to Dropped');
END;
/
-- TRIGGER : trg_enrollments_capacity | ENROLLMENTS | AFTER | STATEMENT | INSERT OR UPDATE OF status | R4
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS n
            FROM enrollments e JOIN courses c ON c.course_id = e.course_id
            WHERE e.status = 'Active'
            GROUP BY c.course_code, c.max_students
            HAVING COUNT(*) > c.max_students) LOOP
    trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
      r.course_code || ' has ' || r.n || ' of ' || r.max_students || ' seats taken');
  END LOOP;
END;
/
-- TRIGGER : trg_enrollments_maintenance | ENROLLMENTS | BEFORE | STATEMENT | INSERT OR UPDATE OR DELETE | R10
-- Why statement level: the rule depends on a global switch, not on any row's data.
-- It should fire exactly once, even for a statement that touches 0 rows or 10,000,
-- and it should block before any row work or other trigger runs.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
  END IF;
END;
/
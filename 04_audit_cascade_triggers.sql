-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table : ENROLLMENTS
-- Timing : AFTER | Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules : R7
-- Author : Uwase Quesie | ID: 29208
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
  v_action CHAR(1);
BEGIN
  IF INSERTING THEN v_action := 'I';
  ELSIF UPDATING THEN v_action := 'U';
  ELSIF DELETING THEN v_action := 'D';
  END IF;
  INSERT INTO enrollment_audit (
    audit_id, enrollment_id, student_id, course_id, action,
    old_status, new_status, old_score, new_score, old_grade, new_grade
  ) VALUES (
    enrollment_audit_seq.NEXTVAL, NVL(:NEW.enrollment_id, :OLD.enrollment_id), NVL(:NEW.student_id, :OLD.student_id), NVL(:NEW.course_id, :OLD.course_id),
    v_action, :OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade
  );
END;
/

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table : STUDENTS
-- Timing : AFTER | Level: ROW
-- Events : UPDATE OF status
-- Rules : R8
-- Author : Uwase Quesie | ID: 29208
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status != 'Active')
BEGIN
  UPDATE enrollments
     SET status = 'Dropped'
   WHERE student_id = :NEW.student_id
     AND status = 'Active';
  DBMS_OUTPUT.PUT_LINE('Cascade: ' || SQL%ROWCOUNT || ' enrollments dropped for student ' || :NEW.student_id);
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table : ENROLLMENTS
-- Timing : AFTER | Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules : R4
-- Author : Uwase Quesie | ID: 29208
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
  v_course_code courses.course_code%TYPE;
BEGIN
  SELECT c.course_code INTO v_course_code
    FROM courses c
    JOIN enrollments e ON e.course_id = c.course_id
   WHERE e.status = 'Active'
   GROUP BY c.course_code, c.max_students
  HAVING COUNT(e.enrollment_id) > c.max_students
     AND ROWNUM = 1;
  trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'Course ' || v_course_code || ' exceeded capacity');
EXCEPTION
  WHEN NO_DATA_FOUND THEN NULL;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules : R10
-- Author : Uwase Quesie | ID: 29208
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode, 'No changes allowed');
  END IF;
END;
/
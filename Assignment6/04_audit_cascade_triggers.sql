-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Carmel Niyokwizigirwa | ID: 29559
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

  -- INSERT: :OLD values are NULL; DELETE: :NEW values are NULL
  INSERT INTO enrollment_audit (audit_id, enrollment_id, student_id, course_id, action,
  old_status, new_status, old_score, new_score, old_grade, new_grade)
  VALUES (enrollment_audit_seq.NEXTVAL,NVL(:NEW.enrollment_id, :OLD.enrollment_id),
 NVL(:NEW.student_id,:OLD.student_id),NVL(:NEW.course_id,     :OLD.course_id),
 v_action,
:OLD.status, :NEW.status,:OLD.score,  :NEW.score,:OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- Note    : a WHEN clause cannot call package constants, so the
--           status literal 'Active' is written there.
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
  UPDATE enrollments
  SET    status = 'Dropped'
  WHERE  student_id = :NEW.student_id
  AND  status = reg_constants_pkg.c_enroll_active;
  DBMS_OUTPUT.PUT_LINE('Cascade: ' || SQL%ROWCOUNT || ' enrollment(s) dropped for student ' || :NEW.student_id);
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
  FOR r IN (SELECT c.course_code, c.max_students, COUNT(*) AS taken
 FROM   courses c JOIN   enrollments e ON e.course_id = c.course_id WHERE  e.status = reg_constants_pkg.c_enroll_active
 GROUP  BY c.course_id, c.course_code, c.max_students HAVING COUNT(*) > c.max_students) LOOP
 trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,r.course_code || ' has ' || r.taken || ' of ' || r.max_students || ' seats taken');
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
-- Author  : Carmel Niyokwizigirwa | ID: 29559
-- ===========================================
-- WHY STATEMENT LEVEL: maintenance mode is a property of the whole
-- operation, not of any row. The flag is checked once, before any row is
-- touched, so nothing is changed and no work is wasted, and the statement
-- is blocked even when it would have affected zero rows.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
  IF trg_support_pkg.is_maintenance_mode THEN
    trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode, 'ENROLLMENTS cannot be changed right now');
  END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

-- ===========================================
-- README question 1 experiment (run by hand, NOT part of the clean run)
-- 1. create this temporary trigger
-- 2. run the INSERT ... SELECT and screenshot the ORA-04091 error
-- 3. ROLLBACK and drop the trigger
-- ===========================================
 CREATE OR REPLACE TRIGGER trg_try_capacity
 BEFORE INSERT ON enrollments
 FOR EACH ROW
 DECLARE
  v_cnt NUMBER; v_max NUMBER;
 BEGIN
  SELECT COUNT(*) INTO v_cnt FROM enrollments
  WHERE  course_id = :NEW.course_id AND status = 'Active';
   SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;
   IF v_cnt >= v_max THEN
     trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'test');
   END IF;
 END;
 /
 INSERT INTO enrollments (enrollment_id, student_id, course_id)
   SELECT 9001, 1010, 103 FROM dual
   UNION ALL
   SELECT 9002, 1011, 103 FROM dual;
 ROLLBACK;
 DROP TRIGGER trg_try_capacity;
 
 -- ---------- Check that all 8 triggers compiled ----------
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;
SELECT name, line, text
FROM   user_errors
WHERE  type = 'TRIGGER';
-- ===========================================
-- SCRIPT : 04_audit_cascade_triggers.sql (Phase 3)
-- Author  : Nadia Niyompano | ID: 29124
-- Firing order for INSERT on ENROLLMENTS:
--   1 trg_enrollments_maintenance (BEFORE statement)
--   2 trg_enrollments_before_insert, 3 trg_enrollments_score (BEFORE row)
--   4 trg_enrollments_audit (AFTER row)
--   5 trg_enrollments_capacity (AFTER statement)
-- ===========================================
--
-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : Nadia Niyompano | ID: 29124
-- ===========================================
--3.1:trg_enrollments_audit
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

--   :OLD is NULL on INSERT and :NEW is NULL on DELETE, so no extra IFs needed
INSERT INTO enrollment_audit(audit_id, enrollment_id, student_id, course_id, action,
old_status, new_status, old_score, new_score, old_grade, new_grade)
VALUES
(enrollment_audit_seq.NEXTVAL,
NVL(:NEW.enrollment_id, :OLD.enrollment_id),
NVL(:NEW.student_id,    :OLD.student_id),
NVL(:NEW.course_id,     :OLD.course_id),
v_action,
:OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade);
END trg_enrollments_audit;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : Nadia Niyompano | ID: 29124
-- (A WHEN clause cannot call package constants, so 'Active' is a literal there.)
-- ===========================================
--3.2:trg_students_status_cascade
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
UPDATE enrollments SET  status = trg_support_pkg.c_enroll_dropped
WHERE  student_id = :NEW.student_id
AND  status   = reg_constants_pkg.c_enroll_active;
DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': '
|| SQL%ROWCOUNT || ' enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : Nadia Niyompano | ID: 29124
-- Statement level, because a row trigger may not read ENROLLMENTS (ORA-04091).
-- It checks every course, so a course that is already over capacity blocks
-- the statement too (the Phase 0 capacity query should return 0 rows).
-- ===========================================
--3.3: trg_enrollments_capacity
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
v_code courses.course_code%TYPE;
v_max  courses.max_students%TYPE;
v_n  NUMBER;
BEGIN
SELECT c.course_code, c.max_students, COUNT(*) INTO v_code, v_max, v_n
FROM enrollments e JOIN courses c ON c.course_id = e.course_id
WHERE  e.status = reg_constants_pkg.c_enroll_active
GROUP  BY c.course_code, c.max_students
HAVING COUNT(*) > c.max_students
FETCH FIRST 1 ROW ONLY;

trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
v_code || ' has ' || v_n || ' of ' || v_max || ' seats taken');
EXCEPTION
WHEN NO_DATA_FOUND THEN NULL;   -- no course over capacity: fine
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : Nadia Niyompano | ID: 29124
-- Why statement level: the rule depends on one global flag, not on row data,
-- so one check per statement is enough, and it stops the statement before any
-- row is touched (no per-row cost, and it also covers statements affecting 0 rows).
-- ===========================================
--3.4: trg_enrollments_maintenance
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
IF trg_support_pkg.is_maintenance_mode THEN
trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode);
END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

-- ---------------------------------------------------------------
-- README question 1 demo (NOT part of the final script, run by hand):
-- temporarily put the R4 check in a ROW trigger, then run an INSERT ... SELECT
-- and screenshot the ORA-04091 error. Always drop the demo trigger afterwards.
--
-- CREATE OR REPLACE TRIGGER trg_demo_mutating
-- BEFORE INSERT ON enrollments FOR EACH ROW
-- DECLARE v_n NUMBER;
-- BEGIN
--   SELECT COUNT(*) INTO v_n FROM enrollments WHERE course_id = :NEW.course_id;
-- END;
-- /
-- INSERT INTO enrollments (enrollment_id, student_id, course_id)
--   SELECT (SELECT MAX(enrollment_id) FROM enrollments) + 1, 1010, 103 FROM dual;
-- ROLLBACK;
-- DROP TRIGGER trg_demo_mutating;
-- ---------------------------------------------------------------


SET SERVEROUTPUT ON;

--Phase 3: Audit, Cascade and Statement-Level Triggers 

-- TRIGGER : trg_enrollments_audit
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
--author: atete simbi aliyah samuella|29538


CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE
ON ENROLLMENTS
FOR EACH ROW

DECLARE
v_action CHAR(1);
BEGIN
-- Identify the operation
IF INSERTING THEN
v_action := 'I';
ELSIF UPDATING THEN
v_action := 'U';
ELSIF DELETING THEN
v_action := 'D';
END IF;

-- Insert audit record
INSERT INTO ENROLLMENT_AUDIT (audit_id,enrollment_id,student_id,course_id,action,old_status,
new_status,old_score,new_score,old_grade,new_grade)
VALUES (ENROLLMENT_AUDIT_SEQ.NEXTVAL, NVL(:NEW.enrollment_id, :OLD.enrollment_id),NVL(:NEW.student_id, :OLD.student_id),
NVL(:NEW.course_id, :OLD.course_id), v_action, :OLD.status,:NEW.status,:OLD.score,:NEW.score, :OLD.grade, :NEW.grade);
END;
/

-- TRIGGER : trg_students_status_cascade
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW
-- Events  : UPDATE OF status
-- Rules   : R8
--author: atete simbi aliyah samuella|29538


CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status
ON STUDENTS
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
-- Drop all Active enrollments of this student
UPDATE ENROLLMENTS
SET status = 'Dropped'
WHERE student_id = :NEW.student_id
AND status = 'Active';
    -- Display the number of changed enrollments

DBMS_OUTPUT.PUT_LINE( 'Student ID: ' || :NEW.student_id || ' - Enrollments dropped: ' || SQL%ROWCOUNT );
END;
/


-- TRIGGER : trg_enrollments_capacity
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
--author: atete simbi aliyah samuella|29538


CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status
ON ENROLLMENTS
DECLARE

v_course_code COURSES.course_code%TYPE;
v_max_students COURSES.max_students%TYPE;
v_active_count NUMBER;

BEGIN

-- Check all courses after the statement finishes.
-- Statement-level avoids the mutating-table problem.

FOR course_rec IN ( SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_count
FROM COURSES c JOIN ENROLLMENTS e ON c.course_id = e.course_id WHERE e.status = 'Active'
GROUP BY c.course_id,c.course_code,c.max_students
HAVING COUNT(e.enrollment_id) > c.max_students) LOOP

v_course_code := course_rec.course_code;
v_max_students := course_rec.max_students;
v_active_count := course_rec.active_count;
trg_support_pkg.raise_error( trg_support_pkg.c_err_course_full, 'Course ' || v_course_code || ' has ' || v_active_count ||' Active enrollments, maximum capacity is ' ||
v_max_students );
END LOOP;
END;
/

-- TRIGGER : trg_enrollments_maintenance
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
--author: atete simbi aliyah samuella|29538

CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE
ON ENROLLMENTS
BEGIN
-- Statement-level is used because maintenance mode
-- must block the entire SQL statement before any rows
-- are processed, not just individual rows.

IF trg_support_pkg.is_maintenance_mode THEN
trg_support_pkg.raise_error( trg_support_pkg.c_err_maintenance_mode, 'Enrollment changes are temporarily disabled' );
END IF;
END;
/


-- FINAL VERIFICATION
SELECT trigger_name,table_name,triggering_event,trigger_type, status
FROM USER_TRIGGERS WHERE trigger_name IN (
'TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE','TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
ORDER BY trigger_name;


-- Check trigger compilation errors

SHOW ERRORS TRIGGER trg_enrollments_audit;
SHOW ERRORS TRIGGER trg_students_status_cascade;
SHOW ERRORS TRIGGER trg_enrollments_capacity;
SHOW ERRORS TRIGGER trg_enrollments_maintenance;

SELECT name, line, text
FROM user_source
WHERE name IN (
    'TRG_STUDENTS_VALIDATE',
    'TRG_ENROLLMENTS_BEFORE_INSERT',
    'TRG_ENROLLMENTS_CAPACITY'
)
AND type = 'TRIGGER'
ORDER BY name, line;
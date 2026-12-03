----==========================================================
----FILE   : 04_audit_cascade_triggers.sql
----Phase  : 3 (Audit, cascade and statement-level triggers)
----Author : Nurssah Ufitinema | ID: 29584
----Run    : after 01, 02 and 03
----==========================================================
SET SERVEROUTPUT ON;
-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Table : ENROLLMENTS
-- Timing : AFTER | Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules : R7
-- Author : Nurssah Ufitinema | ID: 29584
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_audit
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
BEGIN
---- new row: the old values are NULL
    IF INSERTING THEN
        INSERT INTO enrollment_audit (audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade)
        VALUES (enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, 'I',
            NULL, :NEW.status, NULL, :NEW.score, NULL, :NEW.grade);
----- changed row: keep the old and the new values
ELSIF UPDATING THEN 
INSERT INTO enrollment_audit (audit_id, enrollment_id, student_id, course_id, action,
old_status, new_status, old_score, new_score, old_grade, new_grade)
VALUES (enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id, :NEW.student_id, :NEW.course_id, 'U',
:OLD.status, :NEW.status, :OLD.score, :NEW.score, :OLD.grade, :NEW.grade);
ELSIF DELETING THEN
------- deleted row: the new values are NULL
INSERT INTO enrollment_audit (audit_id, enrollment_id, student_id, course_id, action,
old_status, new_status, old_score, new_score, old_grade, new_grade)
VALUES (enrollment_audit_seq.NEXTVAL, :OLD.enrollment_id, :OLD.student_id, :OLD.course_id, 'D',
:OLD.status, NULL, :OLD.score, NULL, :OLD.grade, NULL);
END IF;
END trg_enrollments_audit;
/
-- ===========================================
-- TRIGGER : trg_students_status_cascade
-- Table : STUDENTS
-- Timing : AFTER | Level: ROW (with WHEN clause)
-- Events : UPDATE OF status
-- Rules : R8
-- Author : Nurssah Ufitinema | ID: 29584
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
----- runs only from Active to another status (WHEN needs a text value)
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
    c_dropped_status CONSTANT VARCHAR2(20) := 'Dropped';
BEGIN
---- -- this fires the ENROLLMENTS triggers too
    UPDATE enrollments SET status = c_dropped_status
    WHERE enrollments.student_id = :NEW.student_id
    AND enrollments.status = reg_constants_pkg.c_active_status;
----- SQL%ROWCOUNT = rows changed by the UPDATE
    DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' enrollment(s) set to Dropped for student '
        || :NEW.student_id);
END trg_students_status_cascade;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Table : ENROLLMENTS
-- Timing : AFTER | Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules : R4
-- Author : Nurssah Ufitinema | ID: 29584
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
---- one query, after the whole statement
FOR r IN (SELECT courses.course_code AS course_code, courses.max_students AS max_students, 
COUNT(*) AS active_enrollments FROM courses JOIN enrollments ON enrollments.course_id = courses.course_id
WHERE enrollments.status = reg_constants_pkg.c_active_status
GROUP BY courses.course_id, courses.course_code, courses.max_students
-------a course with too many Active enrollments
 HAVING COUNT(*) > courses.max_students)
 LOOP
---- the whole statement is undone
trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 
r.course_code || ' has ' || r.active_enrollments || ' of ' || r.max_students || ' seats taken');
END LOOP;
END trg_enrollments_capacity;
/
-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules : R10
-- Author : Nurssah Ufitinema | ID: 29584
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
----Statement level: the answer is the same for every row, so we check once before any row is touched.
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode, 'ENROLLMENTS cannot be changed now');
    END IF;
END trg_enrollments_maintenance;
/
SELECT trigger_name, table_name, trigger_type, triggering_event, status FROM user_triggers
WHERE trigger_name IN ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
    'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE') ORDER BY trigger_name;
------ must return no rows
SELECT name, line, text FROM user_errors WHERE type = 'TRIGGER' ORDER BY name, sequence; 
-- ===========================================
-- TESTS for Phase 3 (all changes are undone with ROLLBACK at the end)
-- ===========================================
-- Test 3.1: audit rows for an insert, an update and a delete

DECLARE
    v_id NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 3.1: audit ---');

    v_id := enrollment_seq.NEXTVAL;

    -- insert a new enrollment
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    VALUES (v_id, 1005, 103);

    -- update the score
    UPDATE enrollments
    SET score = 87.3
    WHERE enrollment_id = v_id;

    -- delete the enrollment
    DELETE FROM enrollments
    WHERE enrollment_id = v_id;

    -- display the audit records
    FOR r IN (
        SELECT action, old_status, new_status,
               old_score, new_score, old_grade, new_grade
        FROM enrollment_audit
        WHERE enrollment_id = v_id
        ORDER BY audit_id
    )
    LOOP
        DBMS_OUTPUT.PUT_LINE(
            r.action || ' | status ' ||
            NVL(r.old_status, 'NULL') || ' -> ' ||
            NVL(r.new_status, 'NULL') ||
            ' | score ' ||
            NVL(TO_CHAR(r.old_score), 'NULL') || ' -> ' ||
            NVL(TO_CHAR(r.new_score), 'NULL') ||
            ' | grade ' ||
            NVL(r.old_grade, 'NULL') || ' -> ' ||
            NVL(r.new_grade, 'NULL')
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(
        'Expected: I, then U (score 87.5, grade B), then D'
    );
END;
/

-- Test 3.2: a student who stops being Active loses the Active enrollments
DECLARE
    v_dropped NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 3.2: cascade ---');
    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;
    SELECT COUNT(*) INTO v_dropped FROM enrollments
    WHERE enrollments.student_id = 1049 AND enrollments.status = 'Dropped';
    DBMS_OUTPUT.PUT_LINE('Dropped enrollments of student 1049: ' || v_dropped);
END;
/
-- Test 3.3: course 115 is full, the insert is rejected and undone, expect -20103
DECLARE
    v_id NUMBER;
    v_count NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('====Test 3.3: course full=====');
    UPDATE courses SET max_students = 3 WHERE course_id = 115;
    v_id := enrollment_seq.NEXTVAL;
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1020, 115);
        DBMS_OUTPUT.PUT_LINE('FAIL: no error');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_course_full THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
            ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
    END;
----- the insert must be undone
    SELECT COUNT(*) INTO v_count FROM enrollments WHERE enrollments.enrollment_id = v_id; 
    DBMS_OUTPUT.PUT_LINE('Rows with the new id (expected 0): ' || v_count);
END;
/
-----Test 3.4: maintenance mode ON, a delete is rejected, expect -20108
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- Test 3.4: maintenance mode ---');
    trg_support_pkg.set_maintenance_mode(TRUE);
    BEGIN
        DELETE FROM enrollments WHERE enrollment_id = 75;
        DBMS_OUTPUT.PUT_LINE('FAIL: no error');
    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = trg_support_pkg.c_err_maintenance_mode THEN DBMS_OUTPUT.PUT_LINE('PASS: ' || SQLERRM);
            ELSE DBMS_OUTPUT.PUT_LINE('FAIL: ' || SQLERRM); END IF;
    END;
----- always switch it OFF again
    trg_support_pkg.set_maintenance_mode(FALSE); 
END;
/
ROLLBACK; -- undo every test change
-- ===========================================
-- README QUESTION 1 EXPERIMENT (temporary trigger, dropped after the test)
-- ===========================================
-- ===========================================
-- TRIGGER : trg_enrollments_capacity_experiment
-- Table : ENROLLMENTS
-- Timing : BEFORE | Level: ROW
-- Events : INSERT
-- Rules : R4 (experiment only, dropped after the test)
-- Author : Nurssah Ufitinema | ID: 29584
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity_experiment
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_active NUMBER;
BEGIN
------ a row trigger reading its own table
SELECT COUNT(*) INTO v_active FROM enrollments 
WHERE enrollments.course_id = :NEW.course_id AND enrollments.status = reg_constants_pkg.c_active_status;
END trg_enrollments_capacity_experiment;
/
BEGIN
    DBMS_OUTPUT.PUT_LINE('--- README question 1: INSERT ... SELECT ---');
----- two rows in one statement
    INSERT INTO enrollments (enrollment_id, student_id, course_id) 
    SELECT enrollment_seq.NEXTVAL, students.student_id, 103 FROM students WHERE students.student_id IN (1010, 1020);
    DBMS_OUTPUT.PUT_LINE('No error (not expected)');
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('SQLCODE: ' || SQLCODE);
        DBMS_OUTPUT.PUT_LINE('SQLERRM: ' || SQLERRM);
END;
/
ROLLBACK;
----- the experiment trigger must not stay
DROP TRIGGER trg_enrollments_capacity_experiment; 
SELECT trigger_name, table_name, trigger_type, triggering_event, status FROM user_triggers
------- must show the 8 triggers of this project
WHERE table_name IN ('STUDENTS', 'COURSES', 'ENROLLMENTS') ORDER BY table_name, trigger_name; 

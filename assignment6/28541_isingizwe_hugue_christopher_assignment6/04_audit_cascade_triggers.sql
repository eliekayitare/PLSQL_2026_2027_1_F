-- ============================================================
-- File   : 04_audit_cascade_triggers.sql
-- Phase  : 3 - Audit, cascade and statement-level triggers
-- Course : INSY 8311 - Database Development with PL/SQL
-- Author : isingizwe hugue christophe  ID: 28541
-- Needs  : 01 (audit table + sequence), 02, 03
-- ============================================================
SET SERVEROUTPUT ON
SET LINESIZE 200

-- ============================================================
-- PART A: THE FOUR TRIGGERS
-- ============================================================

-- ------------------------------------------------------------
-- TRIGGER: trg_enrollments_audit
-- Table  : ENROLLMENTS
-- Timing : AFTER    Level: ROW
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R7
-- Author : isingizwe hugue christophe  ID: 28541
-- Purpose: One ENROLLMENT_AUDIT row per inserted/updated/deleted
--          enrollment, with old and new values, user and time.
-- Note   : AFTER, so only changes that passed every BEFORE check are logged.
-- ------------------------------------------------------------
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

    -- changed_by and changed_at come from the column defaults.
    -- On INSERT the :OLD values are NULL, on DELETE the :NEW values are NULL.
    INSERT INTO enrollment_audit
           (audit_id, enrollment_id, student_id, course_id, action,
            old_status, new_status, old_score, new_score, old_grade, new_grade)
    VALUES (enrollment_audit_seq.NEXTVAL,
            CASE v_action WHEN 'D' THEN :OLD.enrollment_id ELSE :NEW.enrollment_id END,
            CASE v_action WHEN 'D' THEN :OLD.student_id    ELSE :NEW.student_id    END,
            CASE v_action WHEN 'D' THEN :OLD.course_id     ELSE :NEW.course_id     END,
            v_action,
            :OLD.status, :NEW.status,
            :OLD.score,  :NEW.score,
            :OLD.grade,  :NEW.grade);
END trg_enrollments_audit;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- TRIGGER: trg_students_status_cascade
-- Table  : STUDENTS
-- Timing : AFTER    Level: ROW (with WHEN clause)
-- Events : UPDATE OF status
-- Rules  : R8
-- Author : isingizwe hugue christophe  ID: 28541
-- Purpose: When a student stops being 'Active', set all of his or her
--          Active enrollments to 'Dropped'.
-- Note   : The UPDATE below fires the ENROLLMENTS triggers (audit,
--          capacity, maintenance) like any other update.
-- ------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
    SET    status = 'Dropped'
    WHERE  student_id = :NEW.student_id
    AND    status     = 'Active';

    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': ' || SQL%ROWCOUNT ||
                         ' Active enrollment(s) set to Dropped');
END trg_students_status_cascade;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- TRIGGER: trg_enrollments_capacity
-- Table  : ENROLLMENTS
-- Timing : AFTER    Level: STATEMENT
-- Events : INSERT OR UPDATE OF status
-- Rules  : R4
-- Author : isingizwe hugue christophe  ID: 28541
-- Purpose: After the statement, reject it if any course has more Active
--          enrollments than max_students (the statement is undone).
-- Note   : Statement level, so ENROLLMENTS may be queried safely
--          (a row-level trigger would raise ORA-04091).
-- ------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
BEGIN
    FOR r IN (SELECT c.course_code,
                     c.max_students,
                     COUNT(*) AS active_cnt
              FROM   courses c
              JOIN   enrollments e ON e.course_id = c.course_id
              WHERE  e.status = 'Active'
              GROUP  BY c.course_code, c.max_students
              HAVING COUNT(*) > c.max_students
              ORDER  BY c.course_code)
    LOOP
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
                                    r.course_code || ' has ' || r.active_cnt ||
                                    ' of ' || r.max_students || ' seats taken');
    END LOOP;
END trg_enrollments_capacity;
/
SHOW ERRORS

-- ------------------------------------------------------------
-- TRIGGER: trg_enrollments_maintenance
-- Table  : ENROLLMENTS
-- Timing : BEFORE   Level: STATEMENT
-- Events : INSERT OR UPDATE OR DELETE
-- Rules  : R10
-- Author : isingizwe hugue christophe  ID: 28541
-- Purpose: Reject any change to ENROLLMENTS while maintenance mode is ON.
-- Why statement level: the rule does not depend on the data of any row.
--   It is checked once per statement instead of once per row, it stops the
--   statement before any row work is done, and it also blocks statements
--   that would touch 0 rows.
-- ------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
                                    CASE WHEN INSERTING THEN 'INSERT'
                                         WHEN UPDATING  THEN 'UPDATE'
                                         ELSE 'DELETE' END ||
                                    ' on ENROLLMENTS is not allowed');
    END IF;
END trg_enrollments_maintenance;
/
SHOW ERRORS

-- Compile status
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
WHERE  trigger_name IN ('TRG_ENROLLMENTS_AUDIT', 'TRG_STUDENTS_STATUS_CASCADE',
                        'TRG_ENROLLMENTS_CAPACITY', 'TRG_ENROLLMENTS_MAINTENANCE')
ORDER  BY trigger_name;

-- ============================================================
-- PART B: README QUESTION 1 (row-level capacity check fails)
-- A throw-away trigger tries rule R4 at row level. It is dropped at
-- the end, so the real trg_enrollments_before_insert stays untouched.
-- ============================================================
CREATE OR REPLACE TRIGGER trg_demo_capacity_row
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_active PLS_INTEGER;
    v_max    courses.max_students%TYPE;
BEGIN
    SELECT COUNT(*) INTO v_active
    FROM   enrollments                      -- the table being changed!
    WHERE  course_id = :NEW.course_id AND status = 'Active';

    SELECT max_students INTO v_max FROM courses WHERE course_id = :NEW.course_id;

    IF v_active >= v_max THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full, 'demo');
    END IF;
END;
/
SHOW ERRORS

-- INSERT ... SELECT of several rows into course 115
BEGIN
    INSERT INTO enrollments (enrollment_id, student_id, course_id)
    SELECT (SELECT MAX(enrollment_id) FROM enrollments) + ROWNUM, s.student_id, 115
    FROM   students s
    WHERE  s.status = 'Active' AND ROWNUM <= 3;
    DBMS_OUTPUT.PUT_LINE('No error, rows inserted: ' || SQL%ROWCOUNT);
    ROLLBACK;
EXCEPTION
    WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE('SQLCODE = ' || SQLCODE);
        DBMS_OUTPUT.PUT_LINE('SQLERRM  = ' || SQLERRM);
        ROLLBACK;
END;
/

DROP TRIGGER trg_demo_capacity_row;

-- ============================================================
-- PART C: TESTS (every test ends with ROLLBACK, nothing is kept)
-- Run each block separately (select it, press F5).
-- ============================================================

-- TEST E: trg_enrollments_audit (INSERT, UPDATE, DELETE of one enrollment)
DECLARE
    v_id enrollments.enrollment_id%TYPE;
    v_n  PLS_INTEGER;
BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;

    INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1010, 103);
    UPDATE enrollments SET score = 87.3 WHERE enrollment_id = v_id;
    DELETE FROM enrollments WHERE enrollment_id = v_id;

    FOR r IN (SELECT action, old_status, new_status, old_score, new_score,
                     old_grade, new_grade, changed_by
              FROM   enrollment_audit
              WHERE  enrollment_id = v_id
              ORDER  BY audit_id)
    LOOP
        DBMS_OUTPUT.PUT_LINE(r.action ||
            ' | status ' || NVL(r.old_status, 'NULL') || ' -> ' || NVL(r.new_status, 'NULL') ||
            ' | score '  || NVL(TO_CHAR(r.old_score), 'NULL') || ' -> ' || NVL(TO_CHAR(r.new_score), 'NULL') ||
            ' | grade '  || NVL(r.old_grade, 'NULL') || ' -> ' || NVL(r.new_grade, 'NULL') ||
            ' | by ' || r.changed_by);
    END LOOP;

    SELECT COUNT(*) INTO v_n FROM enrollment_audit WHERE enrollment_id = v_id;
    DBMS_OUTPUT.PUT_LINE('Audit rows = ' || v_n || CASE WHEN v_n = 3 THEN ' -> PASS' ELSE ' -> FAIL' END);
    ROLLBACK;
END;
/

-- TEST F: trg_students_status_cascade
DECLARE
    v_before  PLS_INTEGER;
    v_after   PLS_INTEGER;
    v_audit   PLS_INTEGER;
BEGIN
    SELECT COUNT(*) INTO v_before FROM enrollments WHERE student_id = 1049 AND status = 'Active';
    DBMS_OUTPUT.PUT_LINE('Active enrollments of 1049 before: ' || v_before);

    UPDATE students SET status = 'Suspended' WHERE student_id = 1049;   -- trigger prints a line

    SELECT COUNT(*) INTO v_after FROM enrollments WHERE student_id = 1049 AND status = 'Active';
    SELECT COUNT(*) INTO v_audit FROM enrollment_audit
    WHERE  student_id = 1049 AND action = 'U' AND new_status = 'Dropped';
    DBMS_OUTPUT.PUT_LINE('Active enrollments of 1049 after : ' || v_after);
    DBMS_OUTPUT.PUT_LINE('Audit rows written by the cascade: ' || v_audit ||
        CASE WHEN v_after = 0 AND v_audit = v_before THEN ' -> PASS' ELSE ' -> FAIL' END);

    -- Suspended -> Inactive: OLD.status is no longer 'Active', so the WHEN clause is false
    DBMS_OUTPUT.PUT_LINE('Now Suspended -> Inactive (no cascade message expected):');
    UPDATE students SET status = 'Inactive' WHERE student_id = 1049;
    ROLLBACK;
END;
/

-- TEST G: trg_enrollments_capacity (statement level, also with INSERT ... SELECT)
DECLARE
    v_id enrollments.enrollment_id%TYPE;
    v_n  PLS_INTEGER;

    PROCEDURE chk(p_lbl VARCHAR2, p_exp PLS_INTEGER, p_code PLS_INTEGER, p_msg VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_lbl || ' -> ' ||
            CASE WHEN p_code = p_exp THEN 'PASS' ELSE 'FAIL' END ||
            ' (' || p_code || ') ' || p_msg);
    END;
BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;

    -- make course 115 exactly full (it has 3 Active enrollments)
    UPDATE courses SET max_students = 3 WHERE course_id = 115;

    -- G-a: single-row insert into the full course
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1020, 115);
        chk('Ga single insert', trg_support_pkg.c_err_course_full, 0, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
        chk('Ga single insert', trg_support_pkg.c_err_course_full, SQLCODE, SQLERRM);
    END;

    -- G-b: multi-row INSERT ... SELECT into the full course
    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id)
        SELECT v_id + ROWNUM, s.student_id, 115
        FROM   students s
        WHERE  s.status = 'Active' AND ROWNUM <= 2;
        chk('Gb insert-select', trg_support_pkg.c_err_course_full, 0, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
        chk('Gb insert-select', trg_support_pkg.c_err_course_full, SQLCODE, SQLERRM);
    END;

    SELECT COUNT(*) INTO v_n FROM enrollments WHERE course_id = 115 AND status = 'Active';
    DBMS_OUTPUT.PUT_LINE('Active enrollments in 115 after both attempts = ' || v_n ||
        CASE WHEN v_n = 3 THEN ' -> PASS (inserts undone)' ELSE ' -> FAIL' END);
    ROLLBACK;
END;
/

-- TEST H: trg_enrollments_maintenance
DECLARE
    v_id enrollments.enrollment_id%TYPE;

    PROCEDURE chk(p_lbl VARCHAR2, p_exp PLS_INTEGER, p_code PLS_INTEGER, p_msg VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_lbl || ' -> ' ||
            CASE WHEN p_code = p_exp THEN 'PASS' ELSE 'FAIL' END ||
            ' (' || p_code || ') ' || p_msg);
    END;
BEGIN
    SELECT MAX(enrollment_id) + 1 INTO v_id FROM enrollments;
    trg_support_pkg.set_maintenance_mode(TRUE);

    BEGIN
        INSERT INTO enrollments (enrollment_id, student_id, course_id) VALUES (v_id, 1010, 103);
        chk('H1 INSERT', trg_support_pkg.c_err_maintenance_mode, 0, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
        chk('H1 INSERT', trg_support_pkg.c_err_maintenance_mode, SQLCODE, SQLERRM);
    END;

    BEGIN
        UPDATE enrollments SET score = score WHERE enrollment_id = 1;
        chk('H2 UPDATE', trg_support_pkg.c_err_maintenance_mode, 0, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
        chk('H2 UPDATE', trg_support_pkg.c_err_maintenance_mode, SQLCODE, SQLERRM);
    END;

    BEGIN
        DELETE FROM enrollments WHERE enrollment_id = 75;
        chk('H3 DELETE', trg_support_pkg.c_err_maintenance_mode, 0, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
        chk('H3 DELETE', trg_support_pkg.c_err_maintenance_mode, SQLCODE, SQLERRM);
    END;

    BEGIN
        UPDATE enrollments SET score = score WHERE 1 = 0;   -- touches 0 rows
        chk('H4 0-row UPDATE', trg_support_pkg.c_err_maintenance_mode, 0, 'no error raised');
    EXCEPTION WHEN OTHERS THEN
        chk('H4 0-row UPDATE', trg_support_pkg.c_err_maintenance_mode, SQLCODE, SQLERRM);
    END;

    trg_support_pkg.set_maintenance_mode(FALSE);

    UPDATE enrollments SET score = score WHERE enrollment_id = 1;
    DBMS_OUTPUT.PUT_LINE('H5 after mode OFF, rows updated = ' || SQL%ROWCOUNT ||
        CASE WHEN SQL%ROWCOUNT = 1 THEN ' -> PASS' ELSE ' -> FAIL' END);
    ROLLBACK;
END;
/


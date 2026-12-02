-- ===========================================
-- Assignment 6 - Phase 3: Audit, Cascade and Statement-Level Triggers
-- Author : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================

-- ===========================================
-- TRIGGER : trg_enrollments_audit
-- Purpose : Record every INSERT/UPDATE/DELETE on ENROLLMENTS
--           in ENROLLMENT_AUDIT (old and new values)
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: ROW
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R7
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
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

    -- changed_by and changed_at are filled by the column defaults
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
-- Purpose : When a student stops being Active, drop all of
--           his/her Active enrollments
-- Table   : STUDENTS
-- Timing  : AFTER | Level: ROW (with WHEN clause)
-- Events  : UPDATE OF status
-- Rules   : R8
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
DECLARE
    v_dropped PLS_INTEGER;
BEGIN
    UPDATE enrollments
       SET status = 'Dropped'
     WHERE student_id = :NEW.student_id
       AND status = 'Active';
    v_dropped := SQL%ROWCOUNT;

    DBMS_OUTPUT.PUT_LINE('Student ' || :NEW.student_id || ': ' ||
                         v_dropped || ' enrollment(s) set to Dropped');
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_capacity
-- Purpose : No course may have more Active enrollments than
--           max_students (checked once the statement is done)
-- Table   : ENROLLMENTS
-- Timing  : AFTER | Level: STATEMENT
-- Events  : INSERT OR UPDATE OF status
-- Rules   : R4
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    CURSOR c_over IS
        SELECT c.course_code, c.max_students,
               COUNT(e.enrollment_id) AS active_count
          FROM courses c
          JOIN enrollments e ON e.course_id = c.course_id
         WHERE e.status = 'Active'
         GROUP BY c.course_id, c.course_code, c.max_students
        HAVING COUNT(e.enrollment_id) > c.max_students
         ORDER BY c.course_code;
    v_over  c_over%ROWTYPE;
    v_found BOOLEAN;
BEGIN
    OPEN c_over;
    FETCH c_over INTO v_over;
    v_found := c_over%FOUND;
    CLOSE c_over;

    IF v_found THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            v_over.course_code || ' has ' || v_over.active_count ||
            ' of ' || v_over.max_students || ' seats taken');
    END IF;
END;
/

-- ===========================================
-- TRIGGER : trg_enrollments_maintenance
-- Purpose : Block all changes to ENROLLMENTS in maintenance mode
-- Table   : ENROLLMENTS
-- Timing  : BEFORE | Level: STATEMENT
-- Events  : INSERT OR UPDATE OR DELETE
-- Rules   : R10
-- Author  : NIYOYITA Larissa Daniella | ID: 29556
-- Why statement level: the rule does not depend on any row's data,
-- so it is checked once per statement instead of once per row, and
-- it fires even when the statement would affect zero rows. Running
-- BEFORE means nothing is touched at all.
-- ===========================================
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
            'ENROLLMENTS is locked');
    END IF;
END;
/

-- Verify all triggers compiled
SELECT trigger_name, status
  FROM user_triggers
 ORDER BY trigger_name;
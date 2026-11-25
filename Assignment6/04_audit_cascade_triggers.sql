-- ===========================================
-- Assignment 6 - Phase 3: Audit, Cascade, Statement-Level

-- ===========================================

-- 3.1 ENROLLMENTS audit (R7)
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

    INSERT INTO enrollment_audit (
        audit_id, enrollment_id, student_id, course_id, action,
        old_status, new_status, old_score, new_score,
        old_grade, new_grade, changed_by, changed_at
    ) VALUES (
        enrollment_audit_seq.NEXTVAL, :NEW.enrollment_id,
        NVL(:NEW.student_id, :OLD.student_id),
        NVL(:NEW.course_id, :OLD.course_id),
        v_action,
        :OLD.status, :NEW.status,
        :OLD.score,  :NEW.score,
        :OLD.grade,  :NEW.grade,
        USER, SYSTIMESTAMP
    );
END;
/

-- 3.2 STUDENTS status cascade (R8)
CREATE OR REPLACE TRIGGER trg_students_status_cascade
AFTER UPDATE OF status ON students
FOR EACH ROW
WHEN (OLD.status = 'Active' AND NEW.status <> 'Active')
BEGIN
    UPDATE enrollments
       SET status = 'Dropped'
     WHERE student_id = :NEW.student_id
       AND status = 'Active';
    DBMS_OUTPUT.PUT_LINE('Cascaded ' || SQL%ROWCOUNT || ' enrollment(s) to Dropped for student ' || :NEW.student_id);
END;
/

-- 3.3 ENROLLMENTS capacity (R4) - statement level
CREATE OR REPLACE TRIGGER trg_enrollments_capacity
AFTER INSERT OR UPDATE OF status ON enrollments
DECLARE
    CURSOR c_over IS
        SELECT c.course_code, c.max_students, COUNT(e.enrollment_id) AS active_count
          FROM courses c
          JOIN enrollments e ON e.course_id = c.course_id
         WHERE e.status = 'Active'
         GROUP BY c.course_id, c.course_code, c.max_students
        HAVING COUNT(e.enrollment_id) > c.max_students;
    v_found BOOLEAN := FALSE;
BEGIN
    FOR r IN c_over LOOP
        v_found := TRUE;
        trg_support_pkg.raise_error(trg_support_pkg.c_err_course_full,
            r.course_code || ' has ' || r.active_count || ' of ' || r.max_students || ' seats taken');
    END LOOP;
END;
/

-- 3.4 ENROLLMENTS maintenance (R10) - statement level
-- A statement-level trigger is correct because maintenance mode is a global
-- switch that should block the WHOLE statement before any row is touched.
CREATE OR REPLACE TRIGGER trg_enrollments_maintenance
BEFORE INSERT OR UPDATE OR DELETE ON enrollments
BEGIN
    IF trg_support_pkg.is_maintenance_mode THEN
        trg_support_pkg.raise_error(trg_support_pkg.c_err_maintenance_mode,
            'ENROLLMENTS is locked');
    END IF;
END;
/
-- Dummy statement-level capacity check inside a row-level trigger (DO NOT SAVE, just test)
CREATE OR REPLACE TRIGGER test_mutating_trigger
BEFORE INSERT ON enrollments
FOR EACH ROW
DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count FROM enrollments WHERE course_id = :NEW.course_id;
END;
/

-- Now try an INSERT ... SELECT
INSERT INTO enrollments (student_id, course_id, status)
SELECT student_id, 103, 'Active' FROM students WHERE ROWNUM <= 2;
DROP TRIGGER test_mutating_trigger;
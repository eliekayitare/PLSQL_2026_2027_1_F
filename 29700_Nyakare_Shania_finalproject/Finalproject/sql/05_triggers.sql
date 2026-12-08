-- ============================================================================
-- File: 05_triggers.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Business-rule enforcement triggers, compound lesson validation &
--          hour rollups, remedial hour automation, and WHO/WHAT/WHEN auditing
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- 1. Audit Trigger on ENROLLMENTS
CREATE OR REPLACE TRIGGER trg_audit_enrollments
AFTER INSERT OR UPDATE OR DELETE ON enrollments
FOR EACH ROW
DECLARE
    v_op  VARCHAR2(10);
    v_id  VARCHAR2(50);
    v_old VARCHAR2(1000);
    v_new VARCHAR2(1000);
BEGIN
    IF INSERTING THEN
        v_op  := 'INSERT';
        v_id  := TO_CHAR(:NEW.enrollment_id);
        v_new := 'student_id=' || :NEW.student_id || ', req_hrs=' || :NEW.required_hours ||
                 ', comp_hrs=' || :NEW.completed_hours || ', bal=' || :NEW.tuition_balance;
    ELSIF UPDATING THEN
        v_op  := 'UPDATE';
        v_id  := TO_CHAR(:NEW.enrollment_id);
        v_old := 'req_hrs=' || :OLD.required_hours || ', comp_hrs=' || :OLD.completed_hours ||
                 ', bal=' || :OLD.tuition_balance || ', status=' || :OLD.status;
        v_new := 'req_hrs=' || :NEW.required_hours || ', comp_hrs=' || :NEW.completed_hours ||
                 ', bal=' || :NEW.tuition_balance || ', status=' || :NEW.status;
    ELSE
        v_op  := 'DELETE';
        v_id  := TO_CHAR(:OLD.enrollment_id);
        v_old := 'student_id=' || :OLD.student_id || ', status=' || :OLD.status;
    END IF;

    INSERT INTO audit_log (table_name, operation, record_id, old_values, new_values, changed_by)
    VALUES ('ENROLLMENTS', v_op, v_id, v_old, v_new, USER || ' (' || SYS_CONTEXT('USERENV', 'OS_USER') || ')');
END;
/

-- 2. Payment Balance Sync & Audit Trigger on PAYMENTS
CREATE OR REPLACE TRIGGER trg_payments_sync_and_audit
AFTER INSERT ON payments
FOR EACH ROW
DECLARE
    v_balance NUMBER;
BEGIN
    SELECT tuition_balance INTO v_balance
    FROM enrollments
    WHERE enrollment_id = :NEW.enrollment_id
    FOR UPDATE;

    IF :NEW.amount > v_balance THEN
        RAISE_APPLICATION_ERROR(-20005, 'Payment amount (' || :NEW.amount || ') exceeds remaining tuition balance (' || v_balance || ').');
    END IF;

    UPDATE enrollments
    SET amount_paid     = amount_paid + :NEW.amount,
        tuition_balance = tuition_balance - :NEW.amount
    WHERE enrollment_id = :NEW.enrollment_id;

    INSERT INTO audit_log (table_name, operation, record_id, old_values, new_values, changed_by)
    VALUES (
        'PAYMENTS',
        'INSERT',
        TO_CHAR(:NEW.payment_id),
        'prev_balance=' || v_balance,
        'enrollment_id=' || :NEW.enrollment_id || ', amount=' || :NEW.amount || ', receipt=' || :NEW.receipt_ref,
        USER || ' (recorded_by=' || :NEW.recorded_by || ')'
    );
END;
/

-- 3. Compound Trigger on LESSONS: Vehicle Compliance, Double-Booking Gate & Hour Rollup
CREATE OR REPLACE TRIGGER trg_lessons_compound
FOR INSERT OR UPDATE ON lessons
COMPOUND TRIGGER

    TYPE t_lesson_rec IS RECORD (
        lesson_id      NUMBER,
        enrollment_id  NUMBER,
        duration_hours NUMBER,
        old_status     VARCHAR2(20),
        new_status     VARCHAR2(20)
    );
    TYPE t_lesson_tab IS TABLE OF t_lesson_rec INDEX BY PLS_INTEGER;
    g_completed t_lesson_tab;
    g_idx       PLS_INTEGER := 0;

    BEFORE EACH ROW IS
        v_veh_status  vehicles.status%TYPE;
        v_ins_exp     vehicles.insurance_expiry%TYPE;
        v_insp_exp    vehicles.inspection_expiry%TYPE;
        v_conflict    NUMBER;
    BEGIN
        IF INSERTING THEN
            -- Gate 1: Vehicle must be AVAILABLE and have valid insurance & inspection
            SELECT status, insurance_expiry, inspection_expiry
            INTO v_veh_status, v_ins_exp, v_insp_exp
            FROM vehicles
            WHERE vehicle_id = :NEW.vehicle_id;

            IF v_veh_status <> 'AVAILABLE' THEN
                RAISE_APPLICATION_ERROR(-20001, 'Vehicle ID ' || :NEW.vehicle_id || ' is currently ' || v_veh_status || ' and cannot be booked.');
            END IF;

            IF TRUNC(v_ins_exp) < TRUNC(:NEW.lesson_date) THEN
                RAISE_APPLICATION_ERROR(-20002, 'Vehicle ID ' || :NEW.vehicle_id || ' insurance expired on ' || TO_CHAR(v_ins_exp, 'YYYY-MM-DD') || '.');
            END IF;

            IF TRUNC(v_insp_exp) < TRUNC(:NEW.lesson_date) THEN
                RAISE_APPLICATION_ERROR(-20003, 'Vehicle ID ' || :NEW.vehicle_id || ' technical inspection expired on ' || TO_CHAR(v_insp_exp, 'YYYY-MM-DD') || '.');
            END IF;

            -- Gate 2: Prevent instructor or vehicle double-booking in the same slot
            SELECT COUNT(*)
            INTO v_conflict
            FROM lessons
            WHERE lesson_date = :NEW.lesson_date
              AND time_slot   = :NEW.time_slot
              AND status     <> 'CANCELLED'
              AND (instructor_id = :NEW.instructor_id OR vehicle_id = :NEW.vehicle_id);

            IF v_conflict > 0 THEN
                RAISE_APPLICATION_ERROR(-20004, 'Schedule conflict: Instructor or Vehicle is already booked on ' ||
                                        TO_CHAR(:NEW.lesson_date, 'YYYY-MM-DD') || ' (' || :NEW.time_slot || ').');
            END IF;
        END IF;

        -- Capture rows transitioning into COMPLETED status for post-statement rollup
        IF (INSERTING AND :NEW.status = 'COMPLETED') OR
           (UPDATING AND :OLD.status <> 'COMPLETED' AND :NEW.status = 'COMPLETED') THEN
            g_idx := g_idx + 1;
            g_completed(g_idx).lesson_id      := :NEW.lesson_id;
            g_completed(g_idx).enrollment_id  := :NEW.enrollment_id;
            g_completed(g_idx).duration_hours := :NEW.duration_hours;
            g_completed(g_idx).old_status     := :OLD.status;
            g_completed(g_idx).new_status     := :NEW.status;
        END IF;
    END BEFORE EACH ROW;

    AFTER STATEMENT IS
    BEGIN
        FOR i IN 1 .. g_completed.COUNT LOOP
            UPDATE enrollments
            SET completed_hours = completed_hours + g_completed(i).duration_hours
            WHERE enrollment_id = g_completed(i).enrollment_id;
        END LOOP;
        g_completed.DELETE;
        g_idx := 0;
    END AFTER STATEMENT;

END trg_lessons_compound;
/
-- 4. Mock Test Compound Trigger: 2 Failed Mock Tests -> +4 Remedial Hours & Alert
CREATE OR REPLACE TRIGGER trg_mock_test_remedial
FOR INSERT ON mock_tests
COMPOUND TRIGGER

    TYPE t_enr_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    g_failed_enrollments t_enr_tab;
    g_idx                PLS_INTEGER := 0;

    AFTER EACH ROW IS
    BEGIN
        IF :NEW.result = 'FAIL' THEN
            g_idx := g_idx + 1;
            g_failed_enrollments(g_idx) := :NEW.enrollment_id;
        END IF;
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_fail_count NUMBER;
    BEGIN
        FOR i IN 1 .. g_failed_enrollments.COUNT LOOP
            SELECT COUNT(*)
            INTO v_fail_count
            FROM mock_tests
            WHERE enrollment_id = g_failed_enrollments(i)
              AND result = 'FAIL';

            IF v_fail_count = 2 THEN
                UPDATE enrollments
                SET required_hours = required_hours + 4
                WHERE enrollment_id = g_failed_enrollments(i);

                INSERT INTO alerts (alert_type, severity, reference_id, message)
                VALUES (
                    'REMEDIAL_HOURS',
                    'WARNING',
                    g_failed_enrollments(i),
                    'Enrollment #' || g_failed_enrollments(i) || ' failed 2 mock tests. Required practice hours automatically increased by +4 hours.'
                );
            END IF;
        END LOOP;
        g_failed_enrollments.DELETE;
        g_idx := 0;
    END AFTER STATEMENT;

END trg_mock_test_remedial;
/

-- 5. Road Test Eligibility Gate Trigger
CREATE OR REPLACE TRIGGER trg_road_test_eligibility
BEFORE INSERT ON road_tests
FOR EACH ROW
DECLARE
    v_req_hrs   enrollments.required_hours%TYPE;
    v_comp_hrs  enrollments.completed_hours%TYPE;
    v_balance   enrollments.tuition_balance%TYPE;
    v_mock_pass NUMBER;
BEGIN
    SELECT required_hours, completed_hours, tuition_balance
    INTO v_req_hrs, v_comp_hrs, v_balance
    FROM enrollments
    WHERE enrollment_id = :NEW.enrollment_id;

    IF v_comp_hrs < v_req_hrs THEN
        RAISE_APPLICATION_ERROR(-20010, 'Road Test Blocked: Student completed ' || v_comp_hrs || ' of ' || v_req_hrs || ' required hours.');
    END IF;

    IF v_balance > 0 THEN
        RAISE_APPLICATION_ERROR(-20011, 'Road Test Blocked: Outstanding tuition balance of ' || v_balance || ' RWF must be cleared first.');
    END IF;

    SELECT COUNT(*)
    INTO v_mock_pass
    FROM mock_tests
    WHERE enrollment_id = :NEW.enrollment_id
      AND result = 'PASS';

    IF v_mock_pass = 0 THEN
        RAISE_APPLICATION_ERROR(-20012, 'Road Test Blocked: Student must pass at least one internal mock test before booking the road exam.');
    END IF;
END;
/

-- 6. Vehicle Maintenance Alert & Grounding Trigger
CREATE OR REPLACE TRIGGER trg_vehicle_maint_alert
AFTER INSERT ON vehicle_maintenance_logs
FOR EACH ROW
BEGIN
    IF :NEW.issue_type = 'REPAIR_ISSUE' THEN
        UPDATE vehicles
        SET status = 'NEEDS_REPAIR'
        WHERE vehicle_id = :NEW.vehicle_id;

        INSERT INTO alerts (alert_type, severity, reference_id, message)
        VALUES (
            'VEHICLE_REPAIR',
            'CRITICAL',
            :NEW.vehicle_id,
            'Vehicle #' || :NEW.vehicle_id || ' grounded (NEEDS_REPAIR): ' || :NEW.description
        );
    END IF;
END;
/

-- Verify all 6 triggers compiled with STATUS = VALID
SELECT trigger_name, table_name, status
FROM user_triggers
ORDER BY trigger_name;

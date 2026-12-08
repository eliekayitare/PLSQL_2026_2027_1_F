SET DEFINE OFF;
-- ============================================================================
-- FILE: sql/03_triggers_and_audit.sql
-- PROJECT: Rwanda Electric Vehicle Station & Energy Management System
-- STUDENT: Cynthia Uwase (29582) | COURSE: INSY 8311
-- DESCRIPTION: Automated Audit Logging, Grid Overload Protection & Charger Sync
-- ============================================================================

-- 1. AUDIT TRIGGER ON TARIFF_PLANS (Logs rate & multiplier updates)
CREATE OR REPLACE TRIGGER trg_audit_tariff_changes
AFTER INSERT OR UPDATE OR DELETE ON tariff_plans
FOR EACH ROW
DECLARE
    v_action VARCHAR2(20);
    v_old    VARCHAR2(400);
    v_new    VARCHAR2(400);
    v_rec_id VARCHAR2(50);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
        v_rec_id := TO_CHAR(:NEW.tariff_id);
        v_old    := NULL;
        v_new    := 'Plan=' || :NEW.plan_name || ', BaseRate=' || :NEW.base_rate_rwf_kwh || ' RWF, PeakMult=' || :NEW.peak_multiplier;
    ELSIF UPDATING THEN
        v_action := 'UPDATE';
        v_rec_id := TO_CHAR(:NEW.tariff_id);
        v_old    := 'BaseRate=' || :OLD.base_rate_rwf_kwh || ' RWF, PeakMult=' || :OLD.peak_multiplier || ', Active=' || :OLD.is_active;
        v_new    := 'BaseRate=' || :NEW.base_rate_rwf_kwh || ' RWF, PeakMult=' || :NEW.peak_multiplier || ', Active=' || :NEW.is_active;
    ELSIF DELETING THEN
        v_action := 'DELETE';
        v_rec_id := TO_CHAR(:OLD.tariff_id);
        v_old    := 'Plan=' || :OLD.plan_name || ', BaseRate=' || :OLD.base_rate_rwf_kwh || ' RWF';
        v_new    := NULL;
    END IF;

    INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
    VALUES (9001, 'TARIFF_PLANS', v_rec_id, v_action, v_old, v_new);
END;
/

-- 2. GRID CAPACITY & 85% OVERLOAD ALERT TRIGGER ON STATIONS
CREATE OR REPLACE TRIGGER trg_station_load_guard
BEFORE UPDATE OF current_load_kw ON stations
FOR EACH ROW
DECLARE
    v_load_pct NUMBER(5, 2);
BEGIN
    IF :NEW.current_load_kw > :NEW.max_capacity_kw THEN
        RAISE_APPLICATION_ERROR(
            -20010,
            'GRID OVERLOAD BLOCKED: Requested load (' || :NEW.current_load_kw ||
            ' kW) exceeds station max capacity (' || :NEW.max_capacity_kw || ' kW).'
        );
    END IF;

    v_load_pct := ROUND((:NEW.current_load_kw / :NEW.max_capacity_kw) * 100, 2);

    IF v_load_pct >= 85.00 AND NVL(:OLD.current_load_kw, 0) < (:NEW.max_capacity_kw * 0.85) THEN
        INSERT INTO energy_alerts (station_id, alert_type, load_pct, alert_message, alert_status)
        VALUES (
            :NEW.station_id,
            'OVERLOAD_WARNING',
            v_load_pct,
            'Station ' || :NEW.station_name || ' reached ' || v_load_pct || '% grid capacity (' || :NEW.current_load_kw || '/' || :NEW.max_capacity_kw || ' kW).',
            'ACTIVE'
        );
    END IF;
END;
/

-- 3. CHARGER STATUS SYNC & SESSION AUDIT TRIGGER ON CHARGING_SESSIONS
CREATE OR REPLACE TRIGGER trg_session_lifecycle
AFTER INSERT OR UPDATE OF session_status ON charging_sessions
FOR EACH ROW
BEGIN
    IF INSERTING AND :NEW.session_status = 'IN_PROGRESS' THEN
        UPDATE chargers
        SET charger_status = 'OCCUPIED'
        WHERE charger_id = :NEW.charger_id;

        INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
        VALUES (:NEW.user_id, 'CHARGING_SESSIONS', TO_CHAR(:NEW.session_id), 'START_SESSION', 'AVAILABLE', 'IN_PROGRESS on Charger ' || :NEW.charger_id);

    ELSIF UPDATING AND :OLD.session_status = 'IN_PROGRESS' AND :NEW.session_status IN ('COMPLETED', 'ABORTED') THEN
        UPDATE chargers
        SET charger_status = 'AVAILABLE'
        WHERE charger_id = :NEW.charger_id
          AND charger_status = 'OCCUPIED';

        INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
        VALUES (:NEW.user_id, 'CHARGING_SESSIONS', TO_CHAR(:NEW.session_id), 'END_SESSION', 'IN_PROGRESS', :NEW.session_status || ' | Energy=' || :NEW.energy_kwh || ' kWh | Paid=' || :NEW.actual_payment_rwf || ' RWF');
    END IF;
END;
/
-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/06_triggers.sql
-- Purpose: Automatic actions and history.
--   T1 trg_wrec_calc        - calculates loss volume and loss % (BR2)
--   T2 trg_wrec_alerts      - creates HIGH_LOSS and SUDDEN_DROP alerts (BR4, BR5)
--   T3 trg_inspection_sync  - resolves/updates an alert from field work
--   T4 trg_forecast_alert   - warns when a prediction is risky (BR9)
--   T5 trg_alert_audit      - immutable history for every alert change
--   T6 trg_inspection_audit - immutable history for every inspection change
--   T7 trg_audit_immutable  - blocks UPDATE/DELETE on AUDIT_LOG (BR6)
-- ============================================================================

SET DEFINE OFF

-- ---------------------------------------------------------------------------
-- T1. Automatic calculation of loss volume / loss percentage
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_wrec_calc
BEFORE INSERT OR UPDATE ON water_records
FOR EACH ROW
BEGIN
    IF :NEW.billed_vol IS NULL OR :NEW.supplied_vol IS NULL THEN
        RAISE_APPLICATION_ERROR(-20004,
            'Billed and supplied volumes are required.');
    END IF;

    IF :NEW.billed_vol < 0 OR :NEW.supplied_vol < 0 THEN
        RAISE_APPLICATION_ERROR(-20004,
            'Water volumes cannot be negative (billed=' || :NEW.billed_vol ||
            ', supplied=' || :NEW.supplied_vol || ').');
    END IF;

    IF :NEW.supplied_vol < :NEW.billed_vol THEN
        RAISE_APPLICATION_ERROR(-20004,
            'Supplied volume (' || :NEW.supplied_vol ||
            ') cannot be smaller than billed volume (' || :NEW.billed_vol || ').');
    END IF;

    :NEW.loss_vol := ROUND(:NEW.supplied_vol - :NEW.billed_vol, 2);
    :NEW.loss_pct := CASE WHEN :NEW.supplied_vol > 0
                          THEN ROUND(:NEW.loss_vol / :NEW.supplied_vol * 100, 2)
                          ELSE 0 END;

    IF :NEW.drop_pct IS NULL THEN
        :NEW.drop_pct := 0;
    END IF;

    :NEW.updated_at := SYSTIMESTAMP;
END;
/

-- ---------------------------------------------------------------------------
-- T2. HIGH_LOSS and SUDDEN_DROP alerts
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_wrec_alerts
AFTER INSERT OR UPDATE OF loss_pct, drop_pct ON water_records
FOR EACH ROW
DECLARE
    v_threshold      water_zones.loss_threshold_pct%TYPE;
    v_drop_threshold NUMBER;
    v_zone_code      water_zones.zone_code%TYPE;
    v_period_code    reporting_periods.period_code%TYPE;
    v_severity       leak_alerts.severity%TYPE;
    v_message        VARCHAR2(400);
BEGIN
    SELECT z.loss_threshold_pct, z.zone_code, p.period_code
      INTO v_threshold, v_zone_code, v_period_code
      FROM water_zones z
      JOIN reporting_periods p ON p.period_id = :NEW.period_id
     WHERE z.zone_id = :NEW.zone_id;

    v_drop_threshold := wlg_core_pkg.get_param('SUDDEN_DROP_PCT_THRESHOLD');

    -- BR4: high loss percentage
    IF :NEW.loss_pct > v_threshold THEN
        v_severity := CASE
                        WHEN :NEW.loss_pct >= v_threshold + 15 THEN 'CRITICAL'
                        WHEN :NEW.loss_pct >= v_threshold + 8  THEN 'HIGH'
                        ELSE 'MEDIUM'
                      END;
        v_message := 'Zone ' || v_zone_code || ' lost ' || :NEW.loss_pct ||
                     '% in ' || v_period_code || ' (threshold ' || v_threshold || '%).';

        INSERT INTO leak_alerts
               (zone_id, period_id, record_id, alert_type, severity,
                metric_value, threshold_value, alert_message, alert_status)
        SELECT :NEW.zone_id, :NEW.period_id, :NEW.record_id,
               'HIGH_LOSS', v_severity, :NEW.loss_pct, v_threshold, v_message, 'OPEN'
          FROM dual
         WHERE NOT EXISTS (
               SELECT 1 FROM leak_alerts a
                WHERE a.zone_id    = :NEW.zone_id
                  AND a.period_id  = :NEW.period_id
                  AND a.alert_type = 'HIGH_LOSS');
    END IF;

    -- BR5: sudden period-over-period drop
    IF :NEW.drop_pct > v_drop_threshold THEN
        v_severity := CASE WHEN :NEW.drop_pct >= v_drop_threshold + 15
                           THEN 'HIGH' ELSE 'MEDIUM' END;
        v_message := 'Sudden billed-volume drop of ' || :NEW.drop_pct ||
                     '% in zone ' || v_zone_code || ' in ' || v_period_code ||
                     ' (threshold ' || v_drop_threshold || '%).';

        INSERT INTO leak_alerts
               (zone_id, period_id, record_id, alert_type, severity,
                metric_value, threshold_value, alert_message, alert_status)
        SELECT :NEW.zone_id, :NEW.period_id, :NEW.record_id,
               'SUDDEN_DROP', v_severity, :NEW.drop_pct, v_drop_threshold,
               v_message, 'OPEN'
          FROM dual
         WHERE NOT EXISTS (
               SELECT 1 FROM leak_alerts a
                WHERE a.zone_id    = :NEW.zone_id
                  AND a.period_id  = :NEW.period_id
                  AND a.alert_type = 'SUDDEN_DROP');
    END IF;
END;
/

-- ---------------------------------------------------------------------------
-- T3. Field inspection automatically advances/resolves the alert
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_inspection_sync
AFTER INSERT OR UPDATE OF status ON field_inspections
FOR EACH ROW
BEGIN
    IF :NEW.status = 'IN_PROGRESS' THEN
        UPDATE leak_alerts
           SET alert_status = 'IN_PROGRESS'
         WHERE alert_id = :NEW.alert_id
           AND alert_status = 'OPEN';
    ELSIF :NEW.status = 'COMPLETED' THEN
        UPDATE leak_alerts
           SET alert_status = 'RESOLVED',
               resolved_by  = :NEW.officer_user_id,
               resolved_at  = SYSTIMESTAMP
         WHERE alert_id = :NEW.alert_id
           AND alert_status <> 'RESOLVED';
    END IF;
END;
/

-- ---------------------------------------------------------------------------
-- T4. Forecast risk automatically creates a FORECAST_RISK alert
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_forecast_alert
AFTER INSERT OR UPDATE OF risk_flag, predicted_loss_pct ON forecast_runs
FOR EACH ROW
WHEN (NEW.risk_flag IN ('WARNING','HIGH_RISK'))
DECLARE
    v_zone_code   water_zones.zone_code%TYPE;
    v_period_code reporting_periods.period_code%TYPE;
    v_severity    leak_alerts.severity%TYPE;
    v_message     VARCHAR2(400);
BEGIN
    SELECT z.zone_code, p.period_code
      INTO v_zone_code, v_period_code
      FROM water_zones z
      JOIN reporting_periods p ON p.period_id = :NEW.target_period_id
     WHERE z.zone_id = :NEW.zone_id;

    v_severity := CASE WHEN :NEW.risk_flag = 'HIGH_RISK' THEN 'HIGH' ELSE 'MEDIUM' END;
    v_message  := 'Forecast ' || :NEW.method_name || ' predicts ' ||
                  :NEW.predicted_loss_pct || '% loss for zone ' || v_zone_code ||
                  ' in ' || v_period_code || ' (' || :NEW.risk_flag || ').';

    INSERT INTO leak_alerts
           (zone_id, period_id, record_id, alert_type, severity,
            metric_value, threshold_value, alert_message, alert_status)
    SELECT :NEW.zone_id, :NEW.target_period_id, NULL,
           'FORECAST_RISK', v_severity, :NEW.predicted_loss_pct,
           wlg_core_pkg.get_zone_threshold(:NEW.zone_id), v_message, 'OPEN'
      FROM dual
     WHERE NOT EXISTS (
           SELECT 1 FROM leak_alerts a
            WHERE a.zone_id    = :NEW.zone_id
              AND a.period_id  = :NEW.target_period_id
              AND a.alert_type = 'FORECAST_RISK');
END;
/

-- ---------------------------------------------------------------------------
-- T5. History for every alert change
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_alert_audit
AFTER INSERT OR UPDATE OR DELETE ON leak_alerts
FOR EACH ROW
DECLARE
    v_action VARCHAR2(30);
    v_key    VARCHAR2(100);
    v_old    VARCHAR2(1000);
    v_new    VARCHAR2(1000);
BEGIN
    IF INSERTING THEN
        v_action := 'ALERT_CREATED';
        v_key    := TO_CHAR(:NEW.alert_id);
        v_new    := :NEW.alert_type || ' ' || :NEW.severity ||
                    ' status=' || :NEW.alert_status ||
                    ' metric=' || :NEW.metric_value;
    ELSIF UPDATING THEN
        v_action := 'ALERT_UPDATED';
        v_key    := TO_CHAR(:NEW.alert_id);
        v_old    := 'status=' || :OLD.alert_status || ', severity=' || :OLD.severity;
        v_new    := 'status=' || :NEW.alert_status || ', severity=' || :NEW.severity;
    ELSE
        v_action := 'ALERT_DELETED';
        v_key    := TO_CHAR(:OLD.alert_id);
        v_old    := :OLD.alert_type || ' ' || :OLD.alert_status;
    END IF;

    wlg_core_pkg.log_audit(wlg_core_pkg.g_actor_user_id, v_action,
                           'LEAK_ALERTS', v_key, v_old, v_new);
END;
/

-- ---------------------------------------------------------------------------
-- T6. History for every inspection change
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_inspection_audit
AFTER INSERT OR UPDATE ON field_inspections
FOR EACH ROW
DECLARE
    v_action VARCHAR2(30);
    v_key    VARCHAR2(100);
    v_old    VARCHAR2(1000);
    v_new    VARCHAR2(1000);
BEGIN
    IF INSERTING THEN
        v_action := 'INSPECTION_CREATED';
        v_key    := TO_CHAR(:NEW.inspection_id);
        v_new    := 'alert_id=' || :NEW.alert_id || ', status=' || :NEW.status;
    ELSE
        v_action := 'INSPECTION_UPDATED';
        v_key    := TO_CHAR(:NEW.inspection_id);
        v_old    := 'status=' || :OLD.status;
        v_new    := 'status=' || :NEW.status || ', action=' || SUBSTR(:NEW.action_taken, 1, 300);
    END IF;

    wlg_core_pkg.log_audit(wlg_core_pkg.g_actor_user_id, v_action,
                           'FIELD_INSPECTIONS', v_key, v_old, v_new);
END;
/

-- ---------------------------------------------------------------------------
-- T7. The history table is append-only (BR6)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_immutable
BEFORE UPDATE OR DELETE ON audit_log
FOR EACH ROW
BEGIN
    RAISE_APPLICATION_ERROR(-20005,
        'Audit log entries are immutable: UPDATE and DELETE are not allowed.');
END;
/

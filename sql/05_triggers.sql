SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- Ensure sequences exist for FLIGHT_ALERTS and AUDIT_LOG
BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_flight_alerts START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

BEGIN
  EXECUTE IMMEDIATE 'CREATE SEQUENCE seq_audit_log START WITH 1 INCREMENT BY 1 NOCACHE';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

-- ============================================================================
-- TRIGGER 1: trg_flights_auto_status (Before INSERT/UPDATE on FLIGHTS)
-- Automatically sets status = 'DELAYED' if dep_delay_min > 15 (not cancelled),
-- or 'ON_TIME' if dep_delay_min <= 15.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_flights_auto_status
BEFORE INSERT OR UPDATE OF dep_delay_min, status ON FLIGHTS
FOR EACH ROW
BEGIN
  IF UPPER(TRIM(NVL(:NEW.status, 'ON_TIME'))) <> 'CANCELLED' THEN
    IF NVL(:NEW.dep_delay_min, 0) > 15 THEN
      :NEW.status := 'DELAYED';
    ELSE
      :NEW.status := 'ON_TIME';
    END IF;
  END IF;
END;
/

-- ============================================================================
-- TRIGGER 2: trg_flights_rule_guard (Before INSERT/UPDATE on FLIGHTS)
-- Enforces data integrity even if someone bypasses flight_ops_pkg via raw DML.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_flights_rule_guard
BEFORE INSERT OR UPDATE ON FLIGHTS
FOR EACH ROW
BEGIN
  -- Rule 1: Distinct origin & destination
  IF UPPER(TRIM(:NEW.origin_airport)) = UPPER(TRIM(:NEW.dest_airport)) THEN
    RAISE_APPLICATION_ERROR(-20010, 'Trigger Guard (Rule 1): origin_airport and dest_airport cannot be identical.');
  END IF;

  -- Rule 3: Cancellation integrity
  IF UPPER(TRIM(:NEW.status)) = 'CANCELLED' THEN
    IF TRIM(:NEW.cancel_reason_code) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20011, 'Trigger Guard (Rule 3): CANCELLED flight requires a valid cancel_reason_code.');
    END IF;
    IF TRIM(:NEW.actual_dep_time) IS NOT NULL THEN
      RAISE_APPLICATION_ERROR(-20012, 'Trigger Guard (Rule 3): CANCELLED flight cannot have a non-null actual_dep_time.');
    END IF;
  END IF;

  -- Rule 4: Realistic delay bounds (-60 to 1440)
  IF UPPER(TRIM(:NEW.status)) <> 'CANCELLED' THEN
    IF (:NEW.dep_delay_min IS NOT NULL AND (:NEW.dep_delay_min < -60 OR :NEW.dep_delay_min > 1440))
       OR (:NEW.arr_delay_min IS NOT NULL AND (:NEW.arr_delay_min < -60 OR :NEW.arr_delay_min > 1440)) THEN
      RAISE_APPLICATION_ERROR(-20013, 'Trigger Guard (Rule 4): Delay minutes must fall between -60 and 1440.');
    END IF;
  END IF;
END;
/

-- ============================================================================
-- TRIGGER 3: trg_flights_severe_alert (After INSERT/UPDATE on FLIGHTS)
-- Raises HIGH/CRITICAL operational alerts in FLIGHT_ALERTS when dep_delay_min > 180
-- or when a flight transitions to CANCELLED.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_flights_severe_alert
AFTER INSERT OR UPDATE OF dep_delay_min, status ON FLIGHTS
FOR EACH ROW
BEGIN
  -- Severe delay alert (> 180 minutes)
  IF UPPER(TRIM(:NEW.status)) <> 'CANCELLED'
     AND NVL(:NEW.dep_delay_min, 0) > 180
     AND (INSERTING OR NVL(:OLD.dep_delay_min, 0) <= 180) THEN
    INSERT INTO FLIGHT_ALERTS (
      alert_id, flight_id, airport_code, alert_type, severity, message, created_at, is_resolved
    ) VALUES (
      seq_flight_alerts.NEXTVAL,
      :NEW.flight_id,
      :NEW.origin_airport,
      'SEVERE_DELAY',
      CASE WHEN :NEW.dep_delay_min > 300 THEN 'CRITICAL' ELSE 'HIGH' END,
      'Severe delay (' || :NEW.dep_delay_min || ' min) on ' || :NEW.flight_number ||
      ' (' || :NEW.origin_airport || '->' || :NEW.dest_airport || ') on ' || TO_CHAR(:NEW.flight_date, 'YYYY-MM-DD'),
      SYSTIMESTAMP,
      'N'
    );
  END IF;

  -- Cancellation alert
  IF UPPER(TRIM(:NEW.status)) = 'CANCELLED'
     AND (INSERTING OR UPPER(TRIM(NVL(:OLD.status, 'ON_TIME'))) <> 'CANCELLED') THEN
    INSERT INTO FLIGHT_ALERTS (
      alert_id, flight_id, airport_code, alert_type, severity, message, created_at, is_resolved
    ) VALUES (
      seq_flight_alerts.NEXTVAL,
      :NEW.flight_id,
      :NEW.origin_airport,
      'CANCELLATION',
      'CRITICAL',
      'Flight ' || :NEW.flight_number || ' (' || :NEW.origin_airport || '->' || :NEW.dest_airport ||
      ') CANCELLED on ' || TO_CHAR(:NEW.flight_date, 'YYYY-MM-DD') || ' [Reason: ' || :NEW.cancel_reason_code || ']',
      SYSTIMESTAMP,
      'N'
    );
  END IF;
END;
/

-- ============================================================================
-- TRIGGER 4: trg_forecast_risk_warning (After INSERT on DELAY_FORECASTS)
-- Raises a FORECAST_RISK alert whenever predicted_delay_rate >= 0.30.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_forecast_risk_warning
AFTER INSERT ON DELAY_FORECASTS
FOR EACH ROW
BEGIN
  IF NVL(:NEW.predicted_delay_rate, 0) >= 0.30 THEN
    INSERT INTO FLIGHT_ALERTS (
      alert_id, flight_id, airport_code, alert_type, severity, message, created_at, is_resolved
    ) VALUES (
      seq_flight_alerts.NEXTVAL,
      NULL,
      :NEW.airport_code,
      'FORECAST_RISK',
      CASE WHEN :NEW.predicted_delay_rate >= 0.50 THEN 'CRITICAL' ELSE 'HIGH' END,
      'High predicted delay risk (' || ROUND(:NEW.predicted_delay_rate * 100, 1) || '%) at ' ||
      :NEW.airport_code || ' for ' || TO_CHAR(:NEW.forecast_date, 'YYYY-MM-DD') ||
      ' [' || :NEW.method_name || ']',
      SYSTIMESTAMP,
      'N'
    );
  END IF;
END;
/

-- ============================================================================
-- TRIGGER 5: trg_flights_audit_history (After INSERT/UPDATE/DELETE on FLIGHTS)
-- Logs acting user_id, action type, old/new status & delay into AUDIT_LOG.
-- ============================================================================
CREATE OR REPLACE TRIGGER trg_flights_audit_history
AFTER INSERT OR UPDATE OR DELETE ON FLIGHTS
FOR EACH ROW
DECLARE
  v_action   VARCHAR2(10);
  v_rec_id   NUMBER;
  v_old_vals VARCHAR2(500);
  v_new_vals VARCHAR2(500);
BEGIN
  IF INSERTING THEN
    v_action   := 'INSERT';
    v_rec_id   := :NEW.flight_id;
    v_old_vals := NULL;
    v_new_vals := 'flight=' || :NEW.flight_number || ', route=' || :NEW.origin_airport || '->' || :NEW.dest_airport ||
                  ', status=' || :NEW.status || ', dep_delay=' || NVL(TO_CHAR(:NEW.dep_delay_min), 'NULL');
  ELSIF UPDATING THEN
    v_action   := 'UPDATE';
    v_rec_id   := :NEW.flight_id;
    v_old_vals := 'status=' || :OLD.status || ', dep_delay=' || NVL(TO_CHAR(:OLD.dep_delay_min), 'NULL') ||
                  ', cancel=' || NVL(:OLD.cancel_reason_code, 'NONE');
    v_new_vals := 'status=' || :NEW.status || ', dep_delay=' || NVL(TO_CHAR(:NEW.dep_delay_min), 'NULL') ||
                  ', cancel=' || NVL(:NEW.cancel_reason_code, 'NONE');
  ELSE
    v_action   := 'DELETE';
    v_rec_id   := :OLD.flight_id;
    v_old_vals := 'flight=' || :OLD.flight_number || ', status=' || :OLD.status;
    v_new_vals := NULL;
  END IF;

  INSERT INTO AUDIT_LOG (
    log_id, user_id, table_name, record_id, action_type, old_values, new_values, changed_at
  ) VALUES (
    seq_audit_log.NEXTVAL,
    security_pkg.get_current_user,
    'FLIGHTS',
    v_rec_id,
    v_action,
    v_old_vals,
    v_new_vals,
    SYSTIMESTAMP
  );
END;
/


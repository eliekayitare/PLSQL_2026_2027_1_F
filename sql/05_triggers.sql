-- =====================================================================
-- 05_triggers.sql
-- Project : Vehicle Safety Recall and Complaint Tracker (NHTSA)
-- Run as  : NHTSA_PROJ (after 04_etl_load_pkg.sql)
-- Purpose : Step 8 and 9 - automatic actions and the audit history
--   T1 trg_cmpl_set_severity     auto-fill severity_class (BEFORE, row level)
--   T2 trg_cmpl_validate_guard   block bad direct DML (BEFORE, row level)  rules R2, R3
--   T3 trg_cmpl_update_totals    keep model_totals up to date (compound)
--   T4 trg_cmpl_threshold_alert  raise / escalate alerts (compound)       rule R4
--   T5 trg_audit_thresholds, trg_audit_alerts, trg_audit_users            history, rule R6
-- Re-runnable (CREATE OR REPLACE).
-- Before a very large bulk load, disable the two compound triggers:
--   ALTER TRIGGER trg_cmpl_threshold_alert DISABLE;
--   ALTER TRIGGER trg_cmpl_update_totals   DISABLE;
-- and enable them again afterwards (then run 05b_backfill_totals.sql).
-- =====================================================================

-- ---------------------------------------------------------------------
-- Helper: the application user set by nhtsa_rules_pkg.check_user_access.
-- Returns NULL (never an error) when no valid user id is set, so an odd
-- CLIENT_IDENTIFIER can never make a trigger fail.
-- ---------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_app_user RETURN NUMBER IS
  v_id VARCHAR2(64) := SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER');
BEGIN
  IF v_id IS NULL THEN
    RETURN NULL;
  END IF;
  RETURN TO_NUMBER(v_id);
EXCEPTION
  WHEN VALUE_ERROR OR INVALID_NUMBER THEN
    RETURN NULL;
END fn_app_user;
/

-- ---------------------------------------------------------------------
-- T1: Auto-fill severity_class from crash, fire, injured, deaths
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_cmpl_set_severity
BEFORE INSERT OR UPDATE OF crash_flag, fire_flag, injured, deaths ON complaints
FOR EACH ROW
BEGIN
  IF UPPER(NVL(:NEW.crash_flag, 'N')) = 'Y'
     OR UPPER(NVL(:NEW.fire_flag, 'N')) = 'Y'
     OR NVL(:NEW.deaths, 0) > 0 THEN
    :NEW.severity_class := 'CRITICAL';
  ELSIF NVL(:NEW.injured, 0) > 0 THEN
    :NEW.severity_class := 'SERIOUS';
  ELSE
    :NEW.severity_class := 'MINOR';
  END IF;
END trg_cmpl_set_severity;
/

-- ---------------------------------------------------------------------
-- T2: Guard on direct inserts and updates (the ETL package already checks
--     these rules; this trigger protects the table from any other route)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_cmpl_validate_guard
BEFORE INSERT OR UPDATE ON complaints
FOR EACH ROW
BEGIN
  IF :NEW.received_date > TRUNC(SYSDATE)
     OR (:NEW.fail_date IS NOT NULL AND :NEW.fail_date > TRUNC(SYSDATE)) THEN
    RAISE_APPLICATION_ERROR(-20010,
      'Trigger Guard (R2): Incident or received date cannot be in the future.');
  END IF;

  IF :NEW.model_year < 1950 OR :NEW.model_year > (EXTRACT(YEAR FROM SYSDATE) + 1) THEN
    RAISE_APPLICATION_ERROR(-20011,
      'Trigger Guard (R2): Model year out of allowed range.');
  END IF;

  IF NVL(:NEW.injured, 0) < 0 OR NVL(:NEW.deaths, 0) < 0 THEN
    RAISE_APPLICATION_ERROR(-20012,
      'Trigger Guard (R3): Injury and death counts cannot be negative.');
  END IF;
END trg_cmpl_validate_guard;
/

-- ---------------------------------------------------------------------
-- T3: Keep model_totals up to date (compound trigger)
--     Each row only records a small change in memory. After the statement,
--     ONE merge per affected model is applied (not one merge per row),
--     which is much faster for 1000-row batches.
--     It fires on every UPDATE, so a change of crash/fire/injured/deaths
--     (which changes severity_class through T1) is also counted.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_cmpl_update_totals
FOR INSERT OR UPDATE OR DELETE ON complaints
COMPOUND TRIGGER

  TYPE t_delta IS RECORD (tot NUMBER, ser NUMBER, crit NUMBER);
  TYPE t_delta_tab IS TABLE OF t_delta INDEX BY PLS_INTEGER;
  g_delta t_delta_tab;

  PROCEDURE add_delta(p_model IN NUMBER, p_sign IN NUMBER, p_sev IN VARCHAR2) IS
    v_key PLS_INTEGER := p_model;
  BEGIN
    IF NOT g_delta.EXISTS(v_key) THEN
      g_delta(v_key).tot  := 0;
      g_delta(v_key).ser  := 0;
      g_delta(v_key).crit := 0;
    END IF;
    g_delta(v_key).tot := g_delta(v_key).tot + p_sign;
    IF p_sev = 'SERIOUS' THEN
      g_delta(v_key).ser := g_delta(v_key).ser + p_sign;
    ELSIF p_sev = 'CRITICAL' THEN
      g_delta(v_key).crit := g_delta(v_key).crit + p_sign;
    END IF;
  END add_delta;

  AFTER EACH ROW IS
  BEGIN
    IF INSERTING OR UPDATING THEN
      add_delta(:NEW.model_id, 1, :NEW.severity_class);
    END IF;
    IF DELETING OR UPDATING THEN
      add_delta(:OLD.model_id, -1, :OLD.severity_class);
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_key PLS_INTEGER;
    v_t   NUMBER;
    v_s   NUMBER;
    v_c   NUMBER;
  BEGIN
    v_key := g_delta.FIRST;
    WHILE v_key IS NOT NULL LOOP
      v_t := g_delta(v_key).tot;
      v_s := g_delta(v_key).ser;
      v_c := g_delta(v_key).crit;
      IF v_t <> 0 OR v_s <> 0 OR v_c <> 0 THEN
        MERGE INTO model_totals mt
        USING (SELECT v_key AS model_id FROM dual) src
        ON (mt.model_id = src.model_id)
        WHEN MATCHED THEN
          UPDATE SET
            mt.total_complaints    = GREATEST(mt.total_complaints + v_t, 0),
            mt.serious_complaints  = GREATEST(mt.serious_complaints + v_s, 0),
            mt.critical_complaints = GREATEST(mt.critical_complaints + v_c, 0),
            mt.last_updated        = SYSTIMESTAMP
        WHEN NOT MATCHED THEN
          INSERT (model_id, total_complaints, serious_complaints,
                  critical_complaints, last_updated)
          VALUES (v_key, GREATEST(v_t, 0), GREATEST(v_s, 0),
                  GREATEST(v_c, 0), SYSTIMESTAMP);
      END IF;
      v_key := g_delta.NEXT(v_key);
    END LOOP;
    g_delta.DELETE;
  END AFTER STATEMENT;

END trg_cmpl_update_totals;
/

-- ---------------------------------------------------------------------
-- T4: Threshold alerts and escalation (rule R4) - compound trigger
--     Rows only note which models were touched. After the statement, each
--     touched model is checked once: count its complaints in the threshold
--     period (ending at the model's latest complaint) and create or
--     escalate an alert. Querying COMPLAINTS here is safe because this
--     part runs after the statement, so there is no mutating-table error.
--     Severity: WATCH / WARNING / CRITICAL from the counts; CRITICAL also
--     when the period contains a crash, fire or death complaint.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_cmpl_threshold_alert
FOR INSERT ON complaints
COMPOUND TRIGGER

  TYPE t_model_flag_tab IS TABLE OF BOOLEAN INDEX BY PLS_INTEGER;
  g_affected_models t_model_flag_tab;

  AFTER EACH ROW IS
  BEGIN
    g_affected_models(:NEW.model_id) := TRUE;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_model_id     PLS_INTEGER;
    v_thr          thresholds%ROWTYPE;
    v_found        BOOLEAN;
    v_cnt          NUMBER;
    v_crit_cnt     NUMBER;
    v_min_dt       DATE;
    v_max_dt       DATE;
    v_new_sev      VARCHAR2(10);
    v_existing_id  alerts.alert_id%TYPE;
    v_existing_sev alerts.severity%TYPE;
    v_rank_new     NUMBER;
    v_rank_old     NUMBER;
    v_final_sev    VARCHAR2(10);
  BEGIN
    v_model_id := g_affected_models.FIRST;
    WHILE v_model_id IS NOT NULL LOOP

      -- Threshold: the model's own, otherwise the global default (model_id IS NULL)
      BEGIN
        SELECT * INTO v_thr
        FROM (
          SELECT * FROM thresholds
          WHERE  model_id = v_model_id OR model_id IS NULL
          ORDER  BY CASE WHEN model_id IS NOT NULL THEN 1 ELSE 2 END, threshold_id
        )
        WHERE ROWNUM = 1;
        v_found := TRUE;
      EXCEPTION
        WHEN NO_DATA_FOUND THEN
          v_found := FALSE;
      END;

      IF v_found THEN
        SELECT COUNT(*), MIN(received_date), MAX(received_date),
               COUNT(CASE WHEN severity_class = 'CRITICAL' THEN 1 END)
        INTO   v_cnt, v_min_dt, v_max_dt, v_crit_cnt
        FROM   complaints
        WHERE  model_id = v_model_id
        AND    received_date >= (SELECT MAX(received_date) - v_thr.period_days
                                 FROM   complaints
                                 WHERE  model_id = v_model_id);

        v_new_sev := NULL;
        IF v_cnt >= v_thr.watch_count THEN
          IF v_crit_cnt > 0 OR v_cnt >= v_thr.critical_count THEN
            v_new_sev := 'CRITICAL';
          ELSIF v_cnt >= v_thr.warning_count THEN
            v_new_sev := 'WARNING';
          ELSE
            v_new_sev := 'WATCH';
          END IF;
        END IF;

        IF v_new_sev IS NOT NULL THEN
          BEGIN
            -- An alert for this model is already open: escalate it, never lower it
            SELECT alert_id, severity
            INTO   v_existing_id, v_existing_sev
            FROM   alerts
            WHERE  model_id = v_model_id
            AND    status IN ('NEW', 'ACKNOWLEDGED')
            AND    ROWNUM = 1;

            -- Rank the severities in PL/SQL (WATCH=1, WARNING=2, CRITICAL=3)
            v_rank_new := CASE v_new_sev      WHEN 'WATCH' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END;
            v_rank_old := CASE v_existing_sev WHEN 'WATCH' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END;
            IF v_rank_new > v_rank_old THEN
              v_final_sev := v_new_sev;
            ELSE
              v_final_sev := v_existing_sev;
            END IF;

            UPDATE alerts
            SET    severity        = v_final_sev,
                   complaint_count = v_cnt,
                   period_end      = NVL(v_max_dt, TRUNC(SYSDATE))
            WHERE  alert_id = v_existing_id;
          EXCEPTION
            WHEN NO_DATA_FOUND THEN
              -- No open alert: create a new one
              INSERT INTO alerts (
                model_id, threshold_id, severity, status,
                complaint_count, period_start, period_end
              ) VALUES (
                v_model_id, v_thr.threshold_id, v_new_sev, 'NEW',
                v_cnt, NVL(v_min_dt, TRUNC(SYSDATE)), NVL(v_max_dt, TRUNC(SYSDATE))
              );
          END;
        END IF;
      END IF;

      v_model_id := g_affected_models.NEXT(v_model_id);
    END LOOP;

    g_affected_models.DELETE;
  END AFTER STATEMENT;

END trg_cmpl_threshold_alert;
/

-- ---------------------------------------------------------------------
-- T5: Audit history - who, what, when (Step 9, rule R6)
--     changed_by_user_id is the application user set by
--     nhtsa_rules_pkg.check_user_access. It is NULL when the system itself
--     made the change (for example an alert raised by T4).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_thresholds
AFTER INSERT OR UPDATE OR DELETE ON thresholds
FOR EACH ROW
DECLARE
  v_app_user NUMBER := fn_app_user;
BEGIN
  IF INSERTING THEN
    INSERT INTO audit_history (table_name, record_id, action, column_name,
                               old_value, new_value, changed_by_user_id)
    VALUES ('THRESHOLDS', TO_CHAR(:NEW.threshold_id), 'INSERT', 'ALL', NULL,
            'Watch=' || :NEW.watch_count || ',Warn=' || :NEW.warning_count ||
            ',Crit=' || :NEW.critical_count || ',Days=' || :NEW.period_days,
            NVL(v_app_user, :NEW.set_by));
  ELSIF UPDATING THEN
    INSERT INTO audit_history (table_name, record_id, action, column_name,
                               old_value, new_value, changed_by_user_id)
    VALUES ('THRESHOLDS', TO_CHAR(:NEW.threshold_id), 'UPDATE', 'THRESHOLDS',
            'Watch=' || :OLD.watch_count || ',Warn=' || :OLD.warning_count ||
            ',Crit=' || :OLD.critical_count || ',Days=' || :OLD.period_days,
            'Watch=' || :NEW.watch_count || ',Warn=' || :NEW.warning_count ||
            ',Crit=' || :NEW.critical_count || ',Days=' || :NEW.period_days,
            NVL(v_app_user, :NEW.set_by));
  ELSIF DELETING THEN
    INSERT INTO audit_history (table_name, record_id, action, column_name,
                               old_value, new_value, changed_by_user_id)
    VALUES ('THRESHOLDS', TO_CHAR(:OLD.threshold_id), 'DELETE', 'ALL',
            'Watch=' || :OLD.watch_count || ',Warn=' || :OLD.warning_count ||
            ',Crit=' || :OLD.critical_count || ',Days=' || :OLD.period_days,
            NULL, v_app_user);
  END IF;
END trg_audit_thresholds;
/

CREATE OR REPLACE TRIGGER trg_audit_alerts
AFTER UPDATE OF status, severity ON alerts
FOR EACH ROW
DECLARE
  v_app_user NUMBER := fn_app_user;
BEGIN
  IF NVL(:OLD.status, '-') <> NVL(:NEW.status, '-') THEN
    INSERT INTO audit_history (table_name, record_id, action, column_name,
                               old_value, new_value, changed_by_user_id)
    VALUES ('ALERTS', TO_CHAR(:NEW.alert_id), 'UPDATE', 'STATUS',
            :OLD.status, :NEW.status,
            NVL(v_app_user, NVL(:NEW.resolved_by, :NEW.acknowledged_by)));
  END IF;
  IF NVL(:OLD.severity, '-') <> NVL(:NEW.severity, '-') THEN
    INSERT INTO audit_history (table_name, record_id, action, column_name,
                               old_value, new_value, changed_by_user_id)
    VALUES ('ALERTS', TO_CHAR(:NEW.alert_id), 'UPDATE', 'SEVERITY',
            :OLD.severity, :NEW.severity, v_app_user);
  END IF;
END trg_audit_alerts;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OF status, role_id ON users
FOR EACH ROW
DECLARE
  v_app_user NUMBER := fn_app_user;
BEGIN
  IF INSERTING THEN
    INSERT INTO audit_history (table_name, record_id, action, column_name,
                               old_value, new_value, changed_by_user_id)
    VALUES ('USERS', TO_CHAR(:NEW.user_id), 'INSERT', 'STATUS',
            NULL, :NEW.status, v_app_user);
  ELSE
    IF :OLD.status <> :NEW.status THEN
      INSERT INTO audit_history (table_name, record_id, action, column_name,
                                 old_value, new_value, changed_by_user_id)
      VALUES ('USERS', TO_CHAR(:NEW.user_id), 'UPDATE', 'STATUS',
              :OLD.status, :NEW.status, v_app_user);
    END IF;
    IF :OLD.role_id <> :NEW.role_id THEN
      INSERT INTO audit_history (table_name, record_id, action, column_name,
                                 old_value, new_value, changed_by_user_id)
      VALUES ('USERS', TO_CHAR(:NEW.user_id), 'UPDATE', 'ROLE_ID',
              TO_CHAR(:OLD.role_id), TO_CHAR(:NEW.role_id), v_app_user);
    END IF;
  END IF;
END trg_audit_users;
/

-- Check that everything compiled (expect VALID and no rows from user_errors)
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('FN_APP_USER', 'TRG_CMPL_SET_SEVERITY', 'TRG_CMPL_VALIDATE_GUARD',
                       'TRG_CMPL_UPDATE_TOTALS', 'TRG_CMPL_THRESHOLD_ALERT',
                       'TRG_AUDIT_THRESHOLDS', 'TRG_AUDIT_ALERTS', 'TRG_AUDIT_USERS')
ORDER  BY object_name;
SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;

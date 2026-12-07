-- =====================================================================
-- EV Charge Watch  |  08_triggers.sql
-- Triggers: the four automatic actions and the audit history.
--
--   TRG_SESSION_STATUS  BEFORE INSERT  fills duration / idle time, links the
--                       tariff, sets VALID or FLAGGED (rule R4)
--   TRG_BILLING_CHECK   AFTER INSERT   writes BILLING_CHECKS and, on an
--                       error, opens an AUTO_MISMATCH dispute
--   TRG_CHARGER_HEALTH  compound       3 zero-kWh sessions in a row (or a
--                       session ended by a fault) -> alert + NEEDS_INSPECTION
--   TRG_SITE_TOTALS     AFTER I/U/D    keeps SITES.total_kwh / total_revenue
--   TRG_AUDIT_SESSIONS, TRG_AUDIT_DISPUTES, TRG_AUDIT_USERS
--                       who / what / when, with the application user taken
--                       from pkg_security.current_user_id
--
-- Mutating-table rule (ORA-04091): a row trigger on CHARGING_SESSIONS
-- cannot read CHARGING_SESSIONS. pkg_billing.classify and record_check
-- only read TARIFFS and write other tables. The health check needs the
-- charger's earlier sessions, so it runs in the AFTER STATEMENT section
-- of a compound trigger, where reading the table is allowed.
-- Sessions that existed before the triggers are checked by
-- 08b_backfill_billing.sql.
-- =====================================================================

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. TRG_SESSION_STATUS
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_session_status
BEFORE INSERT ON charging_sessions
FOR EACH ROW
DECLARE
  l_span     INTERVAL DAY(9) TO SECOND(6);
  l_expected NUMBER;
  l_result   VARCHAR2(30);
BEGIN
  IF :NEW.total_minutes IS NULL THEN
    l_span := :NEW.end_time - :NEW.start_time;
    :NEW.total_minutes := ROUND(EXTRACT(DAY FROM l_span) * 1440 + EXTRACT(HOUR FROM l_span) * 60
                                + EXTRACT(MINUTE FROM l_span) + EXTRACT(SECOND FROM l_span) / 60, 2);
  END IF;

  :NEW.charging_minutes := NVL(:NEW.charging_minutes, :NEW.total_minutes);
  :NEW.idle_minutes     := NVL(:NEW.idle_minutes, :NEW.total_minutes - :NEW.charging_minutes);

  IF :NEW.tariff_id IS NULL THEN
    :NEW.tariff_id := pkg_billing.tariff_for(:NEW.charger_id, :NEW.start_time);
  END IF;

  pkg_billing.classify(:NEW.tariff_id, :NEW.energy_kwh, :NEW.fee_billed, :NEW.idle_minutes,
                       l_expected, l_result);

  :NEW.status := CASE WHEN pkg_billing.is_error(l_result) THEN 'FLAGGED' ELSE 'VALID' END;
END trg_session_status;
/

-- ---------------------------------------------------------------------
-- 2. TRG_BILLING_CHECK
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_billing_check
AFTER INSERT ON charging_sessions
FOR EACH ROW
DECLARE
  l_expected NUMBER;
  l_result   VARCHAR2(30);
BEGIN
  pkg_billing.classify(:NEW.tariff_id, :NEW.energy_kwh, :NEW.fee_billed, :NEW.idle_minutes,
                       l_expected, l_result);
  pkg_billing.record_check(:NEW.session_id, :NEW.tariff_id, :NEW.fee_billed, l_expected, l_result);
END trg_billing_check;
/

-- ---------------------------------------------------------------------
-- 3. TRG_CHARGER_HEALTH  (compound: row part remembers, statement part checks)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_charger_health
FOR INSERT ON charging_sessions
COMPOUND TRIGGER

  TYPE t_flag IS TABLE OF PLS_INTEGER INDEX BY PLS_INTEGER;   -- key = charger_id
  g_zero  t_flag;   -- chargers that just got a zero-kWh session
  g_fault t_flag;   -- chargers whose session was ended by a fault

  -- One OPEN alert per charger and problem; the charger goes to NEEDS_INSPECTION
  PROCEDURE raise_alert (p_charger IN PLS_INTEGER, p_type IN VARCHAR2, p_msg IN VARCHAR2) IS
    l_open PLS_INTEGER;
    l_site chargers.site_id%TYPE;
  BEGIN
    SELECT COUNT(*) INTO l_open
    FROM   charger_alerts
    WHERE  charger_id = p_charger AND alert_type = p_type AND status = 'OPEN';

    IF l_open = 0 THEN
      SELECT site_id INTO l_site FROM chargers WHERE charger_id = p_charger;
      INSERT INTO charger_alerts (site_id, charger_id, alert_type, message, status, created_at)
      VALUES (l_site, p_charger, p_type, p_msg, 'OPEN', SYSTIMESTAMP);
      UPDATE chargers SET status = 'NEEDS_INSPECTION'
      WHERE  charger_id = p_charger AND status = 'ACTIVE';
    END IF;
  END raise_alert;

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.energy_kwh = 0 THEN
      g_zero(:NEW.charger_id) := 1;
    END IF;
    IF UPPER(:NEW.ended_by) LIKE '%FAULT%' THEN
      g_fault(:NEW.charger_id) := 1;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    l_id     PLS_INTEGER;
    l_need   PLS_INTEGER := pkg_rules.c_zero_kwh_alert_count;
    l_n      PLS_INTEGER;
    l_zeros  PLS_INTEGER;
  BEGIN
    -- Zero-kWh streak: are the charger's latest N sessions all 0 kWh?
    l_id := g_zero.FIRST;
    WHILE l_id IS NOT NULL LOOP
      SELECT COUNT(*), SUM(CASE WHEN energy_kwh = 0 THEN 1 ELSE 0 END)
      INTO   l_n, l_zeros
      FROM  (SELECT energy_kwh
             FROM   charging_sessions
             WHERE  charger_id = l_id
             ORDER  BY start_time DESC
             FETCH FIRST l_need ROWS ONLY);

      IF l_n = l_need AND l_zeros = l_need THEN
        raise_alert(l_id, 'ZERO_KWH_STREAK',
                    'Last ' || l_need || ' sessions delivered 0 kWh: charger needs inspection');
      END IF;
      l_id := g_zero.NEXT(l_id);
    END LOOP;

    -- Session ended by a charger fault
    l_id := g_fault.FIRST;
    WHILE l_id IS NOT NULL LOOP
      raise_alert(l_id, 'FAULT_ENDED', 'A session was ended by a charger fault');
      l_id := g_fault.NEXT(l_id);
    END LOOP;

    g_zero.DELETE;
    g_fault.DELETE;
  END AFTER STATEMENT;

END trg_charger_health;
/

-- ---------------------------------------------------------------------
-- 4. TRG_SITE_TOTALS
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_site_totals
AFTER INSERT OR UPDATE OR DELETE ON charging_sessions
FOR EACH ROW
BEGIN
  IF UPDATING
     AND :OLD.charger_id = :NEW.charger_id
     AND :OLD.energy_kwh = :NEW.energy_kwh
     AND :OLD.fee_billed = :NEW.fee_billed THEN
    RETURN;                                   -- e.g. only the status changed
  END IF;

  IF UPDATING OR DELETING THEN
    UPDATE sites
    SET    total_kwh     = GREATEST(total_kwh     - :OLD.energy_kwh, 0),
           total_revenue = GREATEST(total_revenue - :OLD.fee_billed, 0)
    WHERE  site_id = (SELECT site_id FROM chargers WHERE charger_id = :OLD.charger_id);
  END IF;

  IF INSERTING OR UPDATING THEN
    UPDATE sites
    SET    total_kwh     = total_kwh     + :NEW.energy_kwh,
           total_revenue = total_revenue + :NEW.fee_billed
    WHERE  site_id = (SELECT site_id FROM chargers WHERE charger_id = :NEW.charger_id);
  END IF;
END trg_site_totals;
/

-- ---------------------------------------------------------------------
-- 5. TRG_AUDIT_SESSIONS  (sessions entered in the app; the file load is
--    summarised by one LOAD row from pkg_load instead of 259,000 rows)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_sessions
AFTER INSERT OR UPDATE OR DELETE ON charging_sessions
FOR EACH ROW
DECLARE
  l_action audit_log.action%TYPE;
  l_old    audit_log.old_value%TYPE;
  l_new    audit_log.new_value%TYPE;
BEGIN
  IF (INSERTING AND :NEW.source = 'LOAD') OR (DELETING AND :OLD.source = 'LOAD') THEN
    RETURN;
  END IF;
  IF UPDATING
     AND :OLD.status     = :NEW.status
     AND :OLD.fee_billed = :NEW.fee_billed
     AND :OLD.energy_kwh = :NEW.energy_kwh THEN
    RETURN;
  END IF;

  IF INSERTING THEN
    l_action := 'INSERT';
  ELSIF UPDATING THEN
    l_action := 'UPDATE';
  ELSE
    l_action := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    l_old := 'status=' || :OLD.status || ', kWh=' || :OLD.energy_kwh || ', fee=' || :OLD.fee_billed;
  END IF;
  IF NOT DELETING THEN
    l_new := 'status=' || :NEW.status || ', kWh=' || :NEW.energy_kwh || ', fee=' || :NEW.fee_billed;
  END IF;

  INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
  VALUES (pkg_security.current_user_id, l_action, 'CHARGING_SESSIONS',
          NVL(:NEW.session_id, :OLD.session_id), l_old, l_new);
END trg_audit_sessions;
/

-- ---------------------------------------------------------------------
-- 6. TRG_AUDIT_DISPUTES  (decisions APPROVE / REJECT / CLOSE recorded)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_disputes
AFTER INSERT OR UPDATE ON billing_disputes
FOR EACH ROW
DECLARE
  l_action audit_log.action%TYPE;
  l_by     audit_log.changed_by%TYPE;
  l_old    audit_log.old_value%TYPE;
  l_new    audit_log.new_value%TYPE;
BEGIN
  -- INSERTING / UPDATING only work in PL/SQL, so build the values first
  IF INSERTING THEN
    l_action := 'INSERT';
    l_by     := NVL(:NEW.raised_by, pkg_security.current_user_id);
    l_new    := :NEW.status || ', ' || :NEW.opened_reason;
  ELSE
    l_action := CASE :NEW.status
                  WHEN 'APPROVED' THEN 'APPROVE'
                  WHEN 'REJECTED' THEN 'REJECT'
                  WHEN 'CLOSED'   THEN 'CLOSE'
                  ELSE 'UPDATE'
                END;
    l_by     := NVL(:NEW.resolved_by, pkg_security.current_user_id);
    l_old    := :OLD.status;
    l_new    := :NEW.status
                || CASE WHEN :NEW.refund_amount IS NOT NULL THEN ', refund=' || :NEW.refund_amount END;
  END IF;

  INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
  VALUES (l_by, l_action, 'BILLING_DISPUTES', :NEW.dispute_id, l_old, l_new);
END trg_audit_disputes;
/

-- ---------------------------------------------------------------------
-- 7. TRG_AUDIT_USERS  (status or role changes, e.g. admin deactivates a user)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_users
AFTER UPDATE OF status, role_id ON app_users
FOR EACH ROW
BEGIN
  INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
  VALUES (pkg_security.current_user_id, 'UPDATE', 'APP_USERS', :NEW.user_id,
          'status=' || :OLD.status || ', role_id=' || :OLD.role_id,
          'status=' || :NEW.status || ', role_id=' || :NEW.role_id);
END trg_audit_users;
/

-- ---------------------------------------------------------------------
-- Check: all triggers compiled and enabled
-- ---------------------------------------------------------------------
SELECT trigger_name, trigger_type, triggering_event, table_name, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

SELECT name, type, line, text FROM user_errors WHERE type = 'TRIGGER' ORDER BY name, line;

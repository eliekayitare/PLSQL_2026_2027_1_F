-- 06_triggers.sql | Automatic actions (6 triggers) and the history of changes (5 triggers)
-- Student: Mbabazi Keza Fidelis, 20251SEN178, Group F
-- Run in LAND_DB after 05_pkg_land.sql.
--
-- AUTOMATIC ACTIONS (each one reacts to a real event):
--  1. trg_parcel_area_calc        fills area_sqm from the area and its unit (calculated value)
--  2. trg_registration_flag       marks the parcel as registered when a registration is added (updates a status)
--  3. trg_transfer_block          blocks a transfer when the parcel has an open dispute (rule 4)
--  4. trg_transfer_owner          changes the owner of the parcel when a transfer is recorded
--  5. trg_dispute_parcel_status   locks the parcel (DISPUTED) when a dispute opens, unlocks it when the last one closes
--  6. trg_dispute_alert           creates an alert when a sector has too many open disputes (limit in pkg_rules)
-- HISTORY: trg_aud_parcel, trg_aud_dispute, trg_aud_transfer, trg_aud_registration, trg_aud_app_user
--  write who / what / when into AUDIT_LOG.

---------------------------------------------------------------
-- HISTORY helper
---------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_audit AS
  PROCEDURE log_change (p_action IN VARCHAR2, p_table IN VARCHAR2, p_record_id IN NUMBER,
                        p_old IN VARCHAR2, p_new IN VARCHAR2);
END pkg_audit;
/

CREATE OR REPLACE PACKAGE BODY pkg_audit AS
  PROCEDURE log_change (p_action IN VARCHAR2, p_table IN VARCHAR2, p_record_id IN NUMBER,
                        p_old IN VARCHAR2, p_new IN VARCHAR2) IS
  BEGIN
    INSERT INTO audit_log (changed_by, action, table_name, record_id, old_value, new_value)
    VALUES (pkg_access.current_actor, p_action, p_table, p_record_id, SUBSTR (p_old, 1, 500), SUBSTR (p_new, 1, 500));
  END log_change;
END pkg_audit;
/

---------------------------------------------------------------
-- 1. area in square meters is calculated
---------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_parcel_area_calc
BEFORE INSERT OR UPDATE OF area_value, unit_id ON parcel
FOR EACH ROW
DECLARE
  v_factor NUMBER;
BEGIN
  SELECT to_sqm INTO v_factor FROM unit WHERE unit_id = :NEW.unit_id;
  :NEW.area_sqm := ROUND (:NEW.area_value * v_factor, 2);
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR (-20004, 'Invalid unit: unit ' || :NEW.unit_id || ' does not exist.');
END trg_parcel_area_calc;
/

---------------------------------------------------------------
-- 2. registered flag
---------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_registration_flag
AFTER INSERT ON registration
FOR EACH ROW
BEGIN
  IF :NEW.status = 'ACTIVE' THEN
    UPDATE parcel SET is_registered = 'Y' WHERE parcel_id = :NEW.parcel_id AND is_registered = 'N';
  END IF;
END trg_registration_flag;
/

---------------------------------------------------------------
-- 3. block a transfer when a dispute is open (rule 4, also for direct INSERT in SQL)
---------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_transfer_block
BEFORE INSERT ON transfer
FOR EACH ROW
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT (*) INTO v_n FROM dispute WHERE parcel_id = :NEW.parcel_id AND status = 'OPEN';
  IF v_n > 0 THEN
    RAISE_APPLICATION_ERROR (-20007, 'Parcel ' || :NEW.parcel_id || ' cannot be transferred: it has '
                                     || v_n || ' open dispute(s).');
  END IF;
END trg_transfer_block;
/

---------------------------------------------------------------
-- 4. the owner changes on every transfer
--    The new owner gets the parcel as his next parcel number, so the pair (household, parcel number) stays unique.
---------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_transfer_owner
AFTER INSERT ON transfer
FOR EACH ROW
DECLARE
  v_next NUMBER;
BEGIN
  SELECT NVL (MAX (parcel_no), 0) + 1 INTO v_next FROM parcel WHERE household_id = :NEW.to_household;
  UPDATE parcel
     SET household_id = :NEW.to_household, parcel_no = v_next
   WHERE parcel_id = :NEW.parcel_id;
  UPDATE registration
     SET household_id = :NEW.to_household
   WHERE parcel_id = :NEW.parcel_id AND status = 'ACTIVE';
END trg_transfer_owner;
/

---------------------------------------------------------------
-- 5. lock and unlock the parcel (compound trigger: it reads DISPUTE after the statement, so no mutating table error)
---------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_dispute_parcel_status
FOR INSERT OR UPDATE OF status ON dispute
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_ids t_ids;
  g_n   PLS_INTEGER := 0;

  AFTER EACH ROW IS
  BEGIN
    g_n := g_n + 1;
    g_ids (g_n) := :NEW.parcel_id;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
  BEGIN
    FOR i IN 1 .. g_n LOOP
      UPDATE parcel p
         SET p.status = CASE
                          WHEN EXISTS (SELECT 1 FROM dispute d
                                        WHERE d.parcel_id = p.parcel_id AND d.status = 'OPEN')
                          THEN 'DISPUTED' ELSE 'ACTIVE'
                        END
       WHERE p.parcel_id = g_ids (i)
         AND p.status IN ('ACTIVE', 'DISPUTED');
    END LOOP;
    g_n := 0;
    g_ids.DELETE;
  END AFTER STATEMENT;
END trg_dispute_parcel_status;
/

---------------------------------------------------------------
-- 6. alert when a sector has too many open disputes
---------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_dispute_alert
FOR INSERT ON dispute
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_ids t_ids;
  g_n   PLS_INTEGER := 0;

  AFTER EACH ROW IS
  BEGIN
    g_n := g_n + 1;
    g_ids (g_n) := :NEW.parcel_id;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_prov NUMBER; v_dist NUMBER; v_sect NUMBER; v_loc NUMBER;
    v_open NUMBER;
    v_msg  VARCHAR2 (300);
  BEGIN
    FOR i IN 1 .. g_n LOOP
      SELECT l.province_code, l.district_code, l.sector_code, l.location_id
        INTO v_prov, v_dist, v_sect, v_loc
        FROM parcel p
             JOIN household h ON h.household_id = p.household_id
             JOIN location l ON l.location_id = h.location_id
       WHERE p.parcel_id = g_ids (i);

      SELECT COUNT (*) INTO v_open
        FROM dispute d
             JOIN parcel p2 ON p2.parcel_id = d.parcel_id
             JOIN household h2 ON h2.household_id = p2.household_id
             JOIN location l2 ON l2.location_id = h2.location_id
       WHERE d.status = 'OPEN'
         AND l2.province_code = v_prov AND l2.district_code = v_dist AND l2.sector_code = v_sect;

      IF v_open >= pkg_rules.c_alert_threshold THEN
        v_msg := 'Sector ' || v_prov || '-' || v_dist || '-' || v_sect || ' has ' || v_open
                 || ' open disputes (limit ' || pkg_rules.c_alert_threshold || ').';
        INSERT INTO alert (parcel_id, location_id, alert_type, message)
        SELECT g_ids (i), v_loc, 'SECTOR_DISPUTES', v_msg
          FROM dual
         WHERE NOT EXISTS (SELECT 1 FROM alert a
                            WHERE a.alert_type = 'SECTOR_DISPUTES' AND a.message = v_msg);
      END IF;
    END LOOP;
    g_n := 0;
    g_ids.DELETE;
  END AFTER STATEMENT;
END trg_dispute_alert;
/

---------------------------------------------------------------
-- HISTORY triggers: who, what changed, when
---------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_aud_parcel
AFTER INSERT OR UPDATE OR DELETE ON parcel
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change ('INSERT', 'PARCEL', :NEW.parcel_id, NULL,
      'household=' || :NEW.household_id || ' area_sqm=' || :NEW.area_sqm || ' status=' || :NEW.status);
  ELSIF UPDATING THEN
    pkg_audit.log_change ('UPDATE', 'PARCEL', :NEW.parcel_id,
      'household=' || :OLD.household_id || ' status=' || :OLD.status || ' registered=' || :OLD.is_registered,
      'household=' || :NEW.household_id || ' status=' || :NEW.status || ' registered=' || :NEW.is_registered);
  ELSE
    pkg_audit.log_change ('DELETE', 'PARCEL', :OLD.parcel_id,
      'household=' || :OLD.household_id || ' status=' || :OLD.status, NULL);
  END IF;
END trg_aud_parcel;
/

CREATE OR REPLACE TRIGGER trg_aud_dispute
AFTER INSERT OR UPDATE OR DELETE ON dispute
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change ('INSERT', 'DISPUTE', :NEW.dispute_id, NULL,
      'parcel=' || :NEW.parcel_id || ' type=' || :NEW.dispute_type_id || ' status=' || :NEW.status
      || ' source=' || :NEW.source);
  ELSIF UPDATING THEN
    pkg_audit.log_change ('UPDATE', 'DISPUTE', :NEW.dispute_id,
      'status=' || :OLD.status || ' resolution_date=' || TO_CHAR (:OLD.resolution_date, 'YYYY-MM-DD'),
      'status=' || :NEW.status || ' resolution_date=' || TO_CHAR (:NEW.resolution_date, 'YYYY-MM-DD'));
  ELSE
    pkg_audit.log_change ('DELETE', 'DISPUTE', :OLD.dispute_id,
      'parcel=' || :OLD.parcel_id || ' status=' || :OLD.status, NULL);
  END IF;
END trg_aud_dispute;
/

CREATE OR REPLACE TRIGGER trg_aud_transfer
AFTER INSERT OR UPDATE OR DELETE ON transfer
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change ('INSERT', 'TRANSFER', :NEW.transfer_id, NULL,
      'parcel=' || :NEW.parcel_id || ' from=' || :NEW.from_household || ' to=' || :NEW.to_household);
  ELSIF UPDATING THEN
    pkg_audit.log_change ('UPDATE', 'TRANSFER', :NEW.transfer_id,
      'to=' || :OLD.to_household, 'to=' || :NEW.to_household);
  ELSE
    pkg_audit.log_change ('DELETE', 'TRANSFER', :OLD.transfer_id,
      'parcel=' || :OLD.parcel_id || ' to=' || :OLD.to_household, NULL);
  END IF;
END trg_aud_transfer;
/

CREATE OR REPLACE TRIGGER trg_aud_registration
AFTER INSERT OR UPDATE OR DELETE ON registration
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change ('INSERT', 'REGISTRATION', :NEW.registration_id, NULL,
      'parcel=' || :NEW.parcel_id || ' household=' || :NEW.household_id || ' status=' || :NEW.status);
  ELSIF UPDATING THEN
    pkg_audit.log_change ('UPDATE', 'REGISTRATION', :NEW.registration_id,
      'household=' || :OLD.household_id || ' status=' || :OLD.status,
      'household=' || :NEW.household_id || ' status=' || :NEW.status);
  ELSE
    pkg_audit.log_change ('DELETE', 'REGISTRATION', :OLD.registration_id,
      'parcel=' || :OLD.parcel_id || ' status=' || :OLD.status, NULL);
  END IF;
END trg_aud_registration;
/

CREATE OR REPLACE TRIGGER trg_aud_app_user
AFTER INSERT OR UPDATE OR DELETE ON app_user
FOR EACH ROW
BEGIN
  IF INSERTING THEN
    pkg_audit.log_change ('INSERT', 'APP_USER', :NEW.user_id, NULL,
      'username=' || :NEW.username || ' role=' || :NEW.role_id || ' active=' || :NEW.is_active);
  ELSIF UPDATING THEN
    pkg_audit.log_change ('UPDATE', 'APP_USER', :NEW.user_id,
      'username=' || :OLD.username || ' role=' || :OLD.role_id || ' active=' || :OLD.is_active,
      'username=' || :NEW.username || ' role=' || :NEW.role_id || ' active=' || :NEW.is_active);
  ELSE
    pkg_audit.log_change ('DELETE', 'APP_USER', :OLD.user_id,
      'username=' || :OLD.username || ' active=' || :OLD.is_active, NULL);
  END IF;
END trg_aud_app_user;
/

---------------------------------------------------------------
-- CHECKS
---------------------------------------------------------------
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;
-- expected: no rows selected

SELECT trigger_name, status FROM user_triggers ORDER BY trigger_name;
-- expected: 11 rows, all ENABLED

--SELECT reason, COUNT(*) FROM load_reject GROUP BY reason ORDER BY 2 DESC;
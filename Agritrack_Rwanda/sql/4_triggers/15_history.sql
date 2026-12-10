/* =====================================================================
   AgriTrack Rwanda - 15_history.sql
   HISTORY: who did what, with which role, and when (requirement 9).
     Package PKG_AUDIT  - writes one row to AUDIT_HISTORY
     Trigger 1 TRG_HARVEST_HISTORY      on HARVEST
     Trigger 2 TRG_HARVEST_USE_HISTORY  on HARVEST_USE
     Trigger 3 TRG_LIVESTOCK_HISTORY    on LIVESTOCK
     Trigger 4 TRG_MILK_HISTORY         on MILK_PRODUCTION
   Rules:
     - every insert, update or delete is recorded with the old values,
       the new values, the user, the user's role and the time
     - nobody may change these tables without being logged in
       (no anonymous changes, not even by a DBA typing SQL)
     - during an ETL load (pkg_etl.g_loading) nothing is recorded
   ===================================================================== */

-- ---------------------------------------------------------------------
-- 1. PKG_AUDIT: the one place that writes history rows
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_audit AS

  -- optional reason for the next change (e.g. an ADMIN unlocking a record)
  PROCEDURE set_reason (p_reason IN VARCHAR2);
  FUNCTION  get_reason RETURN VARCHAR2;     -- the reason given for the next change

  -- called by the triggers
  PROCEDURE write (p_table  IN VARCHAR2, p_key IN VARCHAR2, p_action IN VARCHAR2,
                   p_old    IN VARCHAR2, p_new IN VARCHAR2);

END pkg_audit;
/

CREATE OR REPLACE PACKAGE BODY pkg_audit AS

  g_reason audit_history.reason%TYPE;

  PROCEDURE set_reason (p_reason IN VARCHAR2) IS
  BEGIN
    g_reason := SUBSTR(p_reason, 1, 400);
  END set_reason;

  FUNCTION get_reason RETURN VARCHAR2 IS
  BEGIN
    RETURN g_reason;
  END get_reason;

  PROCEDURE write (p_table  IN VARCHAR2, p_key IN VARCHAR2, p_action IN VARCHAR2,
                   p_old    IN VARCHAR2, p_new IN VARCHAR2) IS
  BEGIN
    -- an ETL load is running: no history for 37,000 rows
    IF pkg_etl.g_loading THEN
      RETURN;
    END IF;

    -- every other change must come from a logged-in AgriTrack user
    IF NOT pkg_security.is_logged_in THEN
      pkg_errors.raise_error(pkg_errors.c_not_logged_in,
                             'every change to ' || p_table || ' must be made by a logged-in user');
    END IF;

    -- not autonomous: if the change is rolled back, its history goes too
    INSERT INTO audit_history (user_id, role_name, table_name, record_key,
                               action, old_values, new_values, reason)
    VALUES (pkg_security.get_user_id, pkg_security.get_role, p_table, SUBSTR(p_key, 1, 100),
            p_action, SUBSTR(p_old, 1, 4000), SUBSTR(p_new, 1, 4000), g_reason);

    g_reason := NULL;      -- a reason is used for one change only
  END write;

END pkg_audit;
/

SHOW ERRORS PACKAGE BODY pkg_audit

-- ---------------------------------------------------------------------
-- 2. Trigger 1: HARVEST
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_harvest_history
AFTER INSERT OR UPDATE OR DELETE ON harvest
FOR EACH ROW
DECLARE
  v_old VARCHAR2(4000);
  v_new VARCHAR2(4000);
BEGIN
  -- the whole record (all 11 columns), so a deleted harvest can be rebuilt exactly
  IF NOT INSERTING THEN
    v_old := 'plot=' || :OLD.farm_plot_id || ' crop=' || :OLD.crop_id || ' season=' || :OLD.season_id ||
             ' qty_kg=' || :OLD.qty_kg || ' unit=' || :OLD.harvest_unit ||
             ' yield_t_ha=' || :OLD.yield_t_ha || ' seed=' || :OLD.seed_type ||
             ' sowing=' || :OLD.sowing_period ||
             ' interview=' || TO_CHAR(:OLD.interview_date, 'YYYY-MM-DD') || ' status=' || :OLD.status;
  END IF;
  IF NOT DELETING THEN
    v_new := 'plot=' || :NEW.farm_plot_id || ' crop=' || :NEW.crop_id || ' season=' || :NEW.season_id ||
             ' qty_kg=' || :NEW.qty_kg || ' unit=' || :NEW.harvest_unit ||
             ' yield_t_ha=' || :NEW.yield_t_ha || ' seed=' || :NEW.seed_type ||
             ' sowing=' || :NEW.sowing_period ||
             ' interview=' || TO_CHAR(:NEW.interview_date, 'YYYY-MM-DD') || ' status=' || :NEW.status;
  END IF;

  pkg_audit.write('HARVEST',
                  'harvest_id=' || NVL(:NEW.harvest_id, :OLD.harvest_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                  v_old, v_new);
END;
/

-- ---------------------------------------------------------------------
-- 3. Trigger 2: HARVEST_USE
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_harvest_use_history
AFTER INSERT OR UPDATE OR DELETE ON harvest_use
FOR EACH ROW
DECLARE
  v_old VARCHAR2(4000);
  v_new VARCHAR2(4000);
BEGIN
  IF NOT INSERTING THEN
    v_old := 'farmer=' || :OLD.farmer_id || ' crop=' || :OLD.crop_id || ' total_kg=' || :OLD.total_kg ||
             ' sold=' || :OLD.sold_kg || ' consumed=' || :OLD.consumed_kg || ' stored=' || :OLD.stored_kg ||
             ' lost=' || :OLD.lost_kg || ' price=' || :OLD.price_per_kg || ' status=' || :OLD.status;
  END IF;
  IF NOT DELETING THEN
    v_new := 'farmer=' || :NEW.farmer_id || ' crop=' || :NEW.crop_id || ' total_kg=' || :NEW.total_kg ||
             ' sold=' || :NEW.sold_kg || ' consumed=' || :NEW.consumed_kg || ' stored=' || :NEW.stored_kg ||
             ' lost=' || :NEW.lost_kg || ' price=' || :NEW.price_per_kg || ' status=' || :NEW.status;
  END IF;

  pkg_audit.write('HARVEST_USE',
                  'use_id=' || NVL(:NEW.use_id, :OLD.use_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                  v_old, v_new);
END;
/

-- ---------------------------------------------------------------------
-- 4. Trigger 3: LIVESTOCK
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_livestock_history
AFTER INSERT OR UPDATE OR DELETE ON livestock
FOR EACH ROW
DECLARE
  v_old VARCHAR2(4000);
  v_new VARCHAR2(4000);
BEGIN
  IF NOT INSERTING THEN
    v_old := 'household=' || :OLD.household_id || ' animal=' || :OLD.animal_type_id ||
             ' males=' || :OLD.males || ' females=' || :OLD.females || ' born=' || :OLD.born ||
             ' sold=' || :OLD.sold || ' died=' || :OLD.died || ' status=' || :OLD.status;
  END IF;
  IF NOT DELETING THEN
    v_new := 'household=' || :NEW.household_id || ' animal=' || :NEW.animal_type_id ||
             ' males=' || :NEW.males || ' females=' || :NEW.females || ' born=' || :NEW.born ||
             ' sold=' || :NEW.sold || ' died=' || :NEW.died || ' status=' || :NEW.status;
  END IF;

  pkg_audit.write('LIVESTOCK',
                  'livestock_id=' || NVL(:NEW.livestock_id, :OLD.livestock_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                  v_old, v_new);
END;
/

-- ---------------------------------------------------------------------
-- 5. Trigger 4: MILK_PRODUCTION
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_milk_history
AFTER INSERT OR UPDATE OR DELETE ON milk_production
FOR EACH ROW
DECLARE
  v_old VARCHAR2(4000);
  v_new VARCHAR2(4000);
BEGIN
  IF NOT INSERTING THEN
    v_old := 'household=' || :OLD.household_id || ' breed=' || :OLD.animal_type_id ||
             ' month=' || TO_CHAR(:OLD.milk_month, 'YYYY-MM') || ' cows=' || :OLD.lactating_cows ||
             ' litres=' || :OLD.litres_month || ' sold=' || :OLD.litres_sold || ' status=' || :OLD.status;
  END IF;
  IF NOT DELETING THEN
    v_new := 'household=' || :NEW.household_id || ' breed=' || :NEW.animal_type_id ||
             ' month=' || TO_CHAR(:NEW.milk_month, 'YYYY-MM') || ' cows=' || :NEW.lactating_cows ||
             ' litres=' || :NEW.litres_month || ' sold=' || :NEW.litres_sold || ' status=' || :NEW.status;
  END IF;

  pkg_audit.write('MILK_PRODUCTION',
                  'milk_id=' || NVL(:NEW.milk_id, :OLD.milk_id),
                  CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END,
                  v_old, v_new);
END;
/

-- the 4 triggers should be ENABLED and VALID
SELECT t.trigger_name, t.table_name, t.status, o.status AS compiled
FROM   user_triggers t
JOIN   user_objects  o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
WHERE  t.trigger_name LIKE '%HISTORY'
ORDER  BY t.trigger_name;

-- ---------------------------------------------------------------------
-- 6. Test
--    a) not logged in: the change is refused (ORA-20001)
--    b) eric (SUPERVISOR) approves harvest 1: one history row with
--       old status, new status, eric, SUPERVISOR and the time
--    The test is rolled back at the end, so no data really changes.
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
BEGIN
  pkg_security.logout;
  BEGIN
    UPDATE harvest SET status = 'PENDING' WHERE harvest_id = 1;
    DBMS_OUTPUT.PUT_LINE('a) FAIL - an anonymous change was accepted');
  EXCEPTION
    WHEN pkg_errors.e_not_logged_in THEN
      DBMS_OUTPUT.PUT_LINE('a) PASS - ' || SQLERRM);
  END;

  pkg_security.login('eric', 'Super#2026');
  UPDATE harvest SET status = 'PENDING' WHERE harvest_id = 1;
  DBMS_OUTPUT.PUT_LINE('b) eric changed harvest 1 - see the history row below');
END;
/

SELECT u.username, a.role_name, a.action, a.table_name, a.record_key,
       a.old_values, a.new_values, TO_CHAR(a.changed_at, 'HH24:MI:SS') AS at_time
FROM   audit_history a
JOIN   app_user u ON u.user_id = a.user_id
WHERE  a.table_name = 'HARVEST'
ORDER  BY a.audit_id DESC
FETCH  FIRST 3 ROWS ONLY;

ROLLBACK;     -- undo the test change (and its history row)

BEGIN
  pkg_security.logout;
END;
/
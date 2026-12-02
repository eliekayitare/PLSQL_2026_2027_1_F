/* =====================================================================
   AgriTrack Rwanda - 16_rule_triggers.sql
   BUSINESS-RULE TRIGGERS (requirement 8): the rules the database
   enforces by itself, on every change, whoever makes it.

     Package PKG_RULES - the checks shared by the triggers
     Trigger 5  TRG_HARVEST_RULES      who may change a harvest, locked
                                       records, status flow, open season
     Trigger 6  TRG_HARVEST_YIELD      yield = kg / area; too high -> PENDING + alert
     Trigger 7  TRG_FARMER_TOTAL       keeps FARMER.total_harvest_kg up to date
     Trigger 8  TRG_HARVEST_USE_RULES  who may change harvest uses
     Trigger 9  TRG_LIVESTOCK_RULES    who may change livestock; > 1000 animals -> alert
     Trigger 10 TRG_MILK_RULES         milk only with cattle; > 30 L/cow/day -> alert
     Trigger 11 TRG_APP_USER_PROTECT   only an ADMIN changes user accounts
     Trigger 12 TRG_ALERT_REVIEW       only supervisors review alerts; who and when

   Status flow:   PENDING --approve--> APPROVED --lock--> LOCKED
                  (supervisor)          (supervisor)
                  APPROVED --send back--> PENDING     (supervisor)
                  LOCKED --unlock--> APPROVED         (ADMIN, with a reason)
   A DATA_ENTRY user's new or edited record always becomes PENDING.
   During an ETL load (pkg_etl.g_loading) the triggers stand aside.

   Run as: AGRITRACK on XEPDB1  (F5) - after 15 (re-run 15 first:
   PKG_AUDIT has a new function get_reason)
   ===================================================================== */

-- ---------------------------------------------------------------------
-- 1. PKG_RULES
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_rules AS

  -- which district a record belongs to (for the district check)
  FUNCTION district_of_plot      (p_plot_id      IN NUMBER) RETURN NUMBER;
  FUNCTION district_of_farmer    (p_farmer_id    IN NUMBER) RETURN NUMBER;
  FUNCTION district_of_household (p_household_id IN NUMBER) RETURN NUMBER;

  -- The common checks for any change to a survey record:
  --   1 role      ANALYST never changes data
  --   2 district  DATA_ENTRY only in their own district
  --   3 locked    LOCKED records: ADMIN only, with a reason
  --   4 status    only allowed status changes; DATA_ENTRY work -> PENDING
  -- p_action: 'INSERT', 'UPDATE' or 'DELETE'
  -- p_new_status may be changed by the check (e.g. forced to PENDING)
  PROCEDURE check_change (p_table      IN VARCHAR2,
                          p_key        IN VARCHAR2,
                          p_action     IN VARCHAR2,
                          p_district   IN NUMBER,
                          p_old_status IN VARCHAR2,
                          p_new_status IN OUT VARCHAR2);

END pkg_rules;
/

CREATE OR REPLACE PACKAGE BODY pkg_rules AS

  FUNCTION district_of_plot (p_plot_id IN NUMBER) RETURN NUMBER IS
    v_district NUMBER;
  BEGIN
    SELECT s.district_id INTO v_district
    FROM   farm_plot p
    JOIN   farmer    f ON f.farmer_id  = p.farmer_id
    JOIN   segment   s ON s.segment_id = f.segment_id
    WHERE  p.farm_plot_id = p_plot_id;
    RETURN v_district;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END district_of_plot;

  FUNCTION district_of_farmer (p_farmer_id IN NUMBER) RETURN NUMBER IS
    v_district NUMBER;
  BEGIN
    SELECT s.district_id INTO v_district
    FROM   farmer  f
    JOIN   segment s ON s.segment_id = f.segment_id
    WHERE  f.farmer_id = p_farmer_id;
    RETURN v_district;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END district_of_farmer;

  FUNCTION district_of_household (p_household_id IN NUMBER) RETURN NUMBER IS
    v_district NUMBER;
  BEGIN
    SELECT district_id INTO v_district FROM household WHERE household_id = p_household_id;
    RETURN v_district;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;
  END district_of_household;

  -- ------------------------------------------------------------------
  PROCEDURE check_change (p_table      IN VARCHAR2,
                          p_key        IN VARCHAR2,
                          p_action     IN VARCHAR2,
                          p_district   IN NUMBER,
                          p_old_status IN VARCHAR2,
                          p_new_status IN OUT VARCHAR2) IS
    v_verb     VARCHAR2(10) := CASE p_action WHEN 'INSERT' THEN 'add'
                                             WHEN 'UPDATE' THEN 'change' ELSE 'delete' END;
    v_reviewer BOOLEAN;
    v_clerk    BOOLEAN;      -- a DATA_ENTRY user who is not also a reviewer
  BEGIN
    IF pkg_etl.g_loading THEN
      RETURN;
    END IF;

    -- 1. role
    pkg_security.require_role('ADMIN,DATA_ENTRY,SUPERVISOR', v_verb || ' ' || p_table || ' records');
    v_reviewer := pkg_security.has_role('SUPERVISOR') OR pkg_security.has_role('ADMIN');
    v_clerk    := pkg_security.has_role('DATA_ENTRY') AND NOT v_reviewer;

    -- 2. district
    pkg_security.require_district(p_district, v_verb || ' ' || p_table || ' records');

    -- 3. locked records
    IF p_old_status = 'LOCKED' THEN
      IF NOT pkg_security.has_role('ADMIN') THEN
        pkg_errors.raise_error(pkg_errors.c_record_locked, p_table || ' ' || p_key);
      ELSIF pkg_audit.get_reason IS NULL THEN
        pkg_errors.raise_error(pkg_errors.c_rule_broken,
          'an ADMIN must give a reason (pkg_audit.set_reason) before changing locked ' || p_table || ' ' || p_key);
      END IF;
    END IF;

    -- 4. status
    IF p_action = 'INSERT' THEN
      IF p_new_status = 'LOCKED' THEN
        pkg_errors.raise_error(pkg_errors.c_bad_status, 'a new record cannot start LOCKED');
      END IF;
      IF v_clerk THEN
        p_new_status := 'PENDING';                 -- new data waits for a supervisor
      END IF;

    ELSIF p_action = 'UPDATE' THEN
      IF p_new_status = p_old_status THEN
        IF v_clerk THEN
          p_new_status := 'PENDING';               -- edited data goes back to review
        END IF;
      ELSIF v_clerk THEN
        pkg_errors.raise_error(pkg_errors.c_no_permission,
          'DATA_ENTRY cannot change the status (' || p_old_status || ' -> ' || p_new_status || ')');
      ELSIF (p_old_status = 'PENDING'  AND p_new_status = 'APPROVED')     -- approve
         OR (p_old_status = 'APPROVED' AND p_new_status = 'LOCKED')       -- lock
         OR (p_old_status = 'APPROVED' AND p_new_status = 'PENDING') THEN -- send back
        NULL;                                       -- allowed for reviewers
      ELSIF p_old_status = 'LOCKED' AND p_new_status = 'APPROVED'
            AND pkg_security.has_role('ADMIN') THEN -- unlock (reason checked above)
        NULL;
      ELSE
        pkg_errors.raise_error(pkg_errors.c_bad_status,
          p_old_status || ' -> ' || p_new_status || ' is not allowed (flow: PENDING -> APPROVED -> LOCKED)');
      END IF;

    ELSIF p_action = 'DELETE' THEN
      IF v_clerk AND p_old_status <> 'PENDING' THEN
        pkg_errors.raise_error(pkg_errors.c_no_permission,
          'DATA_ENTRY can only delete PENDING records; ' || p_table || ' ' || p_key || ' is ' || p_old_status);
      END IF;
    END IF;
  END check_change;

END pkg_rules;
/

SHOW ERRORS PACKAGE BODY pkg_rules

-- ---------------------------------------------------------------------
-- 2. Trigger 5: HARVEST - the common checks + the season must be open
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_harvest_rules
BEFORE INSERT OR UPDATE OR DELETE ON harvest
FOR EACH ROW
DECLARE
  v_status harvest.status%TYPE;
  v_season season.status%TYPE;
  v_code   season.season_code%TYPE;
  v_key    VARCHAR2(40) := 'harvest_id=' || NVL(:NEW.harvest_id, :OLD.harvest_id);
BEGIN
  IF pkg_etl.g_loading THEN
    RETURN;
  END IF;

  IF DELETING THEN
    v_status := :OLD.status;
    pkg_rules.check_change('HARVEST', v_key, 'DELETE',
                           pkg_rules.district_of_plot(:OLD.farm_plot_id), :OLD.status, v_status);
    RETURN;
  END IF;

  -- moving a harvest to another plot: the old district must be allowed too
  IF UPDATING AND :NEW.farm_plot_id <> :OLD.farm_plot_id THEN
    pkg_security.require_district(pkg_rules.district_of_plot(:OLD.farm_plot_id), 'move HARVEST records');
  END IF;

  v_status := :NEW.status;
  pkg_rules.check_change('HARVEST', v_key,
                         CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END,
                         pkg_rules.district_of_plot(:NEW.farm_plot_id),
                         CASE WHEN UPDATING THEN :OLD.status END,
                         v_status);
  :NEW.status := v_status;

  -- no new harvests in a closed season
  IF INSERTING OR :NEW.season_id <> :OLD.season_id THEN
    SELECT status, season_code INTO v_season, v_code FROM season WHERE season_id = :NEW.season_id;
    IF v_season = 'CLOSED' THEN
      pkg_errors.raise_error(pkg_errors.c_rule_broken,
                             'season ' || v_code || ' is closed - no new harvests can be added');
    END IF;
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 3. Trigger 6: HARVEST - yield, and too-high yields go to review
--    yield (t/ha) = kg / m2 * 10. Runs after trigger 5.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_harvest_yield
BEFORE INSERT OR UPDATE OF qty_kg, farm_plot_id, crop_id ON harvest
FOR EACH ROW
FOLLOWS trg_harvest_rules
DECLARE
  v_area farm_plot.area_sqm%TYPE;
  v_max  crop.max_yield_t_ha%TYPE;
  v_crop crop.crop_name%TYPE;
BEGIN
  IF pkg_etl.g_loading THEN
    RETURN;
  END IF;

  IF :NEW.qty_kg IS NULL THEN
    :NEW.yield_t_ha := NULL;                 -- not harvested yet
    RETURN;
  END IF;

  SELECT area_sqm INTO v_area FROM farm_plot WHERE farm_plot_id = :NEW.farm_plot_id;
  :NEW.yield_t_ha := ROUND(:NEW.qty_kg / v_area * 10, 3);

  SELECT max_yield_t_ha, crop_name INTO v_max, v_crop FROM crop WHERE crop_id = :NEW.crop_id;
  IF v_max IS NOT NULL AND :NEW.yield_t_ha > v_max THEN
    :NEW.status := 'PENDING';
    pkg_etl.add_alert('HARVEST', 'harvest_id=' || :NEW.harvest_id, 'R5',
                      'Yield ' || :NEW.yield_t_ha || ' t/ha is above the maximum ' || v_max ||
                      ' t/ha for ' || v_crop || ' - please check');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 4. Trigger 7: FARMER.total_harvest_kg (compound trigger)
--    Each row remembers its farmer; at the end of the statement each
--    of those farmers' totals is computed again (no mutating-table error).
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_farmer_total
FOR INSERT OR UPDATE OR DELETE ON harvest
COMPOUND TRIGGER

  TYPE t_ids IS TABLE OF BOOLEAN INDEX BY PLS_INTEGER;
  g_farmers t_ids;

  PROCEDURE remember (p_plot_id IN NUMBER) IS
    v_farmer farm_plot.farmer_id%TYPE;
  BEGIN
    IF p_plot_id IS NOT NULL THEN
      SELECT farmer_id INTO v_farmer FROM farm_plot WHERE farm_plot_id = p_plot_id;
      g_farmers(v_farmer) := TRUE;
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN NULL;
  END remember;

  BEFORE STATEMENT IS
  BEGIN
    g_farmers.DELETE;
  END BEFORE STATEMENT;

  AFTER EACH ROW IS
  BEGIN
    IF NOT pkg_etl.g_loading THEN
      remember(:NEW.farm_plot_id);
      remember(:OLD.farm_plot_id);
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_id PLS_INTEGER := g_farmers.FIRST;
  BEGIN
    WHILE v_id IS NOT NULL LOOP
      UPDATE farmer f
      SET    total_harvest_kg = (SELECT NVL(SUM(h.qty_kg), 0)
                                 FROM   harvest h
                                 JOIN   farm_plot p ON p.farm_plot_id = h.farm_plot_id
                                 WHERE  p.farmer_id = f.farmer_id)
      WHERE  f.farmer_id = v_id;
      v_id := g_farmers.NEXT(v_id);
    END LOOP;
    g_farmers.DELETE;
  END AFTER STATEMENT;

END trg_farmer_total;
/

-- ---------------------------------------------------------------------
-- 5. Trigger 8: HARVEST_USE - the common checks
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_harvest_use_rules
BEFORE INSERT OR UPDATE OR DELETE ON harvest_use
FOR EACH ROW
DECLARE
  v_status harvest_use.status%TYPE;
BEGIN
  IF pkg_etl.g_loading THEN
    RETURN;
  END IF;

  IF DELETING THEN
    v_status := :OLD.status;
    pkg_rules.check_change('HARVEST_USE', 'use_id=' || :OLD.use_id, 'DELETE',
                           pkg_rules.district_of_farmer(:OLD.farmer_id), :OLD.status, v_status);
  ELSE
    v_status := :NEW.status;
    pkg_rules.check_change('HARVEST_USE', 'use_id=' || :NEW.use_id,
                           CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END,
                           pkg_rules.district_of_farmer(:NEW.farmer_id),
                           CASE WHEN UPDATING THEN :OLD.status END,
                           v_status);
    :NEW.status := v_status;
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 6. Trigger 9: LIVESTOCK - the common checks + very big herds
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_livestock_rules
BEFORE INSERT OR UPDATE OR DELETE ON livestock
FOR EACH ROW
DECLARE
  v_status livestock.status%TYPE;
BEGIN
  IF pkg_etl.g_loading THEN
    RETURN;
  END IF;

  IF DELETING THEN
    v_status := :OLD.status;
    pkg_rules.check_change('LIVESTOCK', 'livestock_id=' || :OLD.livestock_id, 'DELETE',
                           pkg_rules.district_of_household(:OLD.household_id), :OLD.status, v_status);
    RETURN;
  END IF;

  v_status := :NEW.status;
  pkg_rules.check_change('LIVESTOCK', 'livestock_id=' || :NEW.livestock_id,
                         CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END,
                         pkg_rules.district_of_household(:NEW.household_id),
                         CASE WHEN UPDATING THEN :OLD.status END,
                         v_status);
  :NEW.status := v_status;

  IF :NEW.males + :NEW.females > 1000 THEN
    :NEW.status := 'PENDING';
    pkg_etl.add_alert('LIVESTOCK', 'livestock_id=' || :NEW.livestock_id, 'L8',
                      (:NEW.males + :NEW.females) || ' animals in one household - please confirm');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 7. Trigger 10: MILK_PRODUCTION - the common checks + rule 9
--    milk only from a household that keeps cattle;
--    more than 30 litres per cow per day -> PENDING + alert
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_milk_rules
BEFORE INSERT OR UPDATE OR DELETE ON milk_production
FOR EACH ROW
DECLARE
  v_status milk_production.status%TYPE;
  v_cattle PLS_INTEGER;
  v_per_cow_day NUMBER;
BEGIN
  IF pkg_etl.g_loading THEN
    RETURN;
  END IF;

  IF DELETING THEN
    v_status := :OLD.status;
    pkg_rules.check_change('MILK_PRODUCTION', 'milk_id=' || :OLD.milk_id, 'DELETE',
                           pkg_rules.district_of_household(:OLD.household_id), :OLD.status, v_status);
    RETURN;
  END IF;

  v_status := :NEW.status;
  pkg_rules.check_change('MILK_PRODUCTION', 'milk_id=' || :NEW.milk_id,
                         CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END,
                         pkg_rules.district_of_household(:NEW.household_id),
                         CASE WHEN UPDATING THEN :OLD.status END,
                         v_status);
  :NEW.status := v_status;

  -- rule 9: the household must keep cattle
  SELECT COUNT(*) INTO v_cattle
  FROM   livestock
  WHERE  household_id = :NEW.household_id
  AND    animal_type_id IN (1, 2, 3)
  AND    males + females > 0;
  IF v_cattle = 0 THEN
    pkg_errors.raise_error(pkg_errors.c_rule_broken,
                           'household ' || :NEW.household_id || ' keeps no cattle - milk cannot be recorded');
  END IF;

  -- suspicious amount
  v_per_cow_day := :NEW.litres_month / (:NEW.lactating_cows * :NEW.lactating_days);
  IF v_per_cow_day > 30 THEN
    :NEW.status := 'PENDING';
    pkg_etl.add_alert('MILK_PRODUCTION', 'milk_id=' || :NEW.milk_id, 'K10',
                      ROUND(v_per_cow_day, 1) || ' litres per cow per day is very high - please confirm');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 8. Trigger 11: APP_USER - only an ADMIN changes accounts;
--    any user may change only their own password
--    (uses no query on APP_USER itself: no mutating-table error)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_app_user_protect
BEFORE INSERT OR UPDATE OR DELETE ON app_user
FOR EACH ROW
BEGIN
  IF NOT pkg_security.is_logged_in THEN
    pkg_errors.raise_error(pkg_errors.c_not_logged_in, 'user accounts can only be changed by a logged-in ADMIN');
  END IF;

  IF pkg_security.has_role('ADMIN') THEN
    RETURN;
  END IF;

  -- not an admin: only your own password may change
  IF UPDATING
     AND :OLD.user_id   = pkg_security.get_user_id
     AND :NEW.username  = :OLD.username
     AND :NEW.full_name = :OLD.full_name
     AND :NEW.is_active = :OLD.is_active
     AND NVL(:NEW.district_id, -1) = NVL(:OLD.district_id, -1) THEN
    RETURN;
  END IF;

  pkg_errors.raise_error(pkg_errors.c_no_permission,
                         pkg_security.get_role || ' cannot change user accounts (ADMIN only)');
END;
/

-- ---------------------------------------------------------------------
-- 9. Trigger 12: DATA_ALERT - only SUPERVISOR / ADMIN review alerts;
--    who reviewed and when is filled in automatically
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_alert_review
BEFORE UPDATE OR DELETE ON data_alert
FOR EACH ROW
BEGIN
  IF pkg_etl.g_loading THEN
    RETURN;
  END IF;

  IF DELETING THEN
    pkg_security.require_role('ADMIN', 'delete alerts');
    RETURN;
  END IF;

  pkg_security.require_role('ADMIN,SUPERVISOR', 'review alerts');

  IF :OLD.status <> 'OPEN' THEN
    pkg_errors.raise_error(pkg_errors.c_bad_status,
                           'alert ' || :OLD.alert_id || ' was already reviewed (' || :OLD.status || ')');
  END IF;

  IF :NEW.status <> 'OPEN' THEN
    :NEW.reviewed_by := pkg_security.get_user_id;
    :NEW.reviewed_at := SYSTIMESTAMP;
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 10. All triggers: there should be 12, all ENABLED and VALID
-- ---------------------------------------------------------------------
SELECT t.trigger_name, t.table_name, t.trigger_type, t.status, o.status AS compiled
FROM   user_triggers t
JOIN   user_objects  o ON o.object_name = t.trigger_name AND o.object_type = 'TRIGGER'
ORDER  BY t.table_name, t.trigger_name;

-- ---------------------------------------------------------------------
-- 11. Quick tests - everything is rolled back at the end
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  v_pass PLS_INTEGER := 0;
  v_fail PLS_INTEGER := 0;
  v_musanze   NUMBER;     -- a harvest in Musanze (claudine's district)
  v_musanze2  NUMBER;     -- another one, for the yield test
  v_huye      NUMBER;     -- a harvest in Huye (not hers)
  v_status    VARCHAR2(10);
  v_farmer    NUMBER;
  v_total_1   NUMBER;
  v_total_2   NUMBER;
  v_alert     NUMBER;
  v_by        NUMBER;
  v_no_cattle NUMBER;

  PROCEDURE result (p_test IN VARCHAR2, p_ok IN BOOLEAN, p_detail IN VARCHAR2) IS
  BEGIN
    IF p_ok THEN v_pass := v_pass + 1; ELSE v_fail := v_fail + 1; END IF;
    DBMS_OUTPUT.PUT_LINE(CASE WHEN p_ok THEN 'PASS  ' ELSE 'FAIL  ' END ||
                         RPAD(p_test, 44) || SUBSTR(p_detail, 1, 110));
  END result;

  FUNCTION first_line (p_text IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN REGEXP_SUBSTR(p_text, '^[^' || CHR(10) || ']*');
  END first_line;

BEGIN
  -- test records
  SELECT MIN(h.harvest_id) INTO v_musanze
  FROM   harvest h JOIN farm_plot p ON p.farm_plot_id = h.farm_plot_id
  JOIN   farmer f ON f.farmer_id = p.farmer_id JOIN segment s ON s.segment_id = f.segment_id
  JOIN   crop c ON c.crop_id = h.crop_id
  WHERE  s.district_id = 43 AND h.qty_kg > 0 AND h.status = 'APPROVED' AND c.max_yield_t_ha IS NOT NULL;

  SELECT MAX(h.harvest_id) INTO v_musanze2
  FROM   harvest h JOIN farm_plot p ON p.farm_plot_id = h.farm_plot_id
  JOIN   farmer f ON f.farmer_id = p.farmer_id JOIN segment s ON s.segment_id = f.segment_id
  JOIN   crop c ON c.crop_id = h.crop_id
  WHERE  s.district_id = 43 AND h.qty_kg > 0 AND h.status = 'APPROVED' AND c.max_yield_t_ha IS NOT NULL;

  SELECT MIN(h.harvest_id) INTO v_huye
  FROM   harvest h JOIN farm_plot p ON p.farm_plot_id = h.farm_plot_id
  JOIN   farmer f ON f.farmer_id = p.farmer_id JOIN segment s ON s.segment_id = f.segment_id
  WHERE  s.district_id = 24;

  DBMS_OUTPUT.PUT_LINE('Test harvests: Musanze ' || v_musanze || ' and ' || v_musanze2 || ', Huye ' || v_huye);

  -- 1. ANALYST changes data
  BEGIN
    pkg_security.login('aline', 'Analyst#2026');
    UPDATE harvest SET qty_kg = qty_kg + 1 WHERE harvest_id = v_musanze;
    result('1. ANALYST cannot change a harvest', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_no_permission THEN
    result('1. ANALYST cannot change a harvest', TRUE, first_line(SQLERRM));
  END;

  -- 2. DATA_ENTRY in another district
  BEGIN
    pkg_security.login('claudine', 'Entry#2026');
    UPDATE harvest SET qty_kg = qty_kg + 1 WHERE harvest_id = v_huye;
    result('2. DATA_ENTRY refused in Huye', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_wrong_district THEN
    result('2. DATA_ENTRY refused in Huye', TRUE, first_line(SQLERRM));
  END;

  -- 3. DATA_ENTRY edits in her own district -> back to PENDING
  BEGIN
    UPDATE harvest SET qty_kg = qty_kg + 1 WHERE harvest_id = v_musanze;
    SELECT status INTO v_status FROM harvest WHERE harvest_id = v_musanze;
    result('3. DATA_ENTRY edit goes to PENDING', v_status = 'PENDING', 'status is now ' || v_status);
  EXCEPTION WHEN OTHERS THEN result('3. DATA_ENTRY edit goes to PENDING', FALSE, first_line(SQLERRM));
  END;

  -- 4. DATA_ENTRY approves her own work
  BEGIN
    UPDATE harvest SET status = 'APPROVED' WHERE harvest_id = v_musanze;
    result('4. DATA_ENTRY cannot approve', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_no_permission THEN
    result('4. DATA_ENTRY cannot approve', TRUE, first_line(SQLERRM));
  END;

  -- 5. SUPERVISOR: PENDING -> LOCKED skips a step
  BEGIN
    pkg_security.login('eric', 'Super#2026');
    UPDATE harvest SET status = 'LOCKED' WHERE harvest_id = v_musanze;
    result('5. PENDING -> LOCKED is not allowed', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_bad_status THEN
    result('5. PENDING -> LOCKED is not allowed', TRUE, first_line(SQLERRM));
  END;

  -- 6. SUPERVISOR approves, then locks
  BEGIN
    UPDATE harvest SET status = 'APPROVED' WHERE harvest_id = v_musanze;
    UPDATE harvest SET status = 'LOCKED'   WHERE harvest_id = v_musanze;
    SELECT status INTO v_status FROM harvest WHERE harvest_id = v_musanze;
    result('6. SUPERVISOR approves, then locks', v_status = 'LOCKED', 'status is now ' || v_status);
  EXCEPTION WHEN OTHERS THEN result('6. SUPERVISOR approves, then locks', FALSE, first_line(SQLERRM));
  END;

  -- 7. DATA_ENTRY edits a locked record
  BEGIN
    pkg_security.login('claudine', 'Entry#2026');
    UPDATE harvest SET qty_kg = qty_kg + 1 WHERE harvest_id = v_musanze;
    result('7. Locked record is protected', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_record_locked THEN
    result('7. Locked record is protected', TRUE, first_line(SQLERRM));
  END;

  -- 8. ADMIN unlocks without a reason
  BEGIN
    pkg_security.login('patrick', 'Admin#2026');
    UPDATE harvest SET status = 'APPROVED' WHERE harvest_id = v_musanze;
    result('8. ADMIN needs a reason to unlock', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_rule_broken THEN
    result('8. ADMIN needs a reason to unlock', TRUE, first_line(SQLERRM));
  END;

  -- 9. ADMIN unlocks with a reason
  BEGIN
    pkg_audit.set_reason('Farmer reported a weighing mistake');
    UPDATE harvest SET status = 'APPROVED' WHERE harvest_id = v_musanze;
    SELECT status INTO v_status FROM harvest WHERE harvest_id = v_musanze;
    result('9. ADMIN unlocks with a reason', v_status = 'APPROVED', 'status is now ' || v_status);
  EXCEPTION WHEN OTHERS THEN result('9. ADMIN unlocks with a reason', FALSE, first_line(SQLERRM));
  END;

  -- 10. impossible yield -> PENDING + alert ; 11. farmer total follows
  BEGIN
    pkg_security.login('eric', 'Super#2026');
    SELECT p.farmer_id INTO v_farmer FROM harvest h JOIN farm_plot p ON p.farm_plot_id = h.farm_plot_id
    WHERE  h.harvest_id = v_musanze2;
    SELECT total_harvest_kg INTO v_total_1 FROM farmer WHERE farmer_id = v_farmer;

    UPDATE harvest SET qty_kg = qty_kg * 1000 WHERE harvest_id = v_musanze2;

    SELECT status INTO v_status FROM harvest WHERE harvest_id = v_musanze2;
    SELECT MAX(alert_id) INTO v_alert FROM data_alert WHERE rule_code = 'R5';
    result('10. Impossible yield -> PENDING + alert', v_status = 'PENDING' AND v_alert IS NOT NULL,
           'status ' || v_status || ', alert ' || v_alert);

    SELECT total_harvest_kg INTO v_total_2 FROM farmer WHERE farmer_id = v_farmer;
    result('11. Farmer total kept up to date', v_total_2 > v_total_1,
           'farmer ' || v_farmer || ': ' || v_total_1 || ' kg -> ' || v_total_2 || ' kg');
  EXCEPTION WHEN OTHERS THEN result('10/11. Yield and farmer total', FALSE, first_line(SQLERRM));
  END;

  -- 12. SUPERVISOR reviews the alert: who and when filled in by itself
  BEGIN
    UPDATE data_alert SET status = 'REJECTED' WHERE alert_id = v_alert;
    SELECT reviewed_by INTO v_by FROM data_alert WHERE alert_id = v_alert;
    result('12. Alert review records the reviewer', v_by = 5, 'reviewed_by = ' || v_by || ' (eric)');
  EXCEPTION WHEN OTHERS THEN result('12. Alert review records the reviewer', FALSE, first_line(SQLERRM));
  END;

  -- 13. DATA_ENTRY reviews an alert
  BEGIN
    pkg_security.login('claudine', 'Entry#2026');
    UPDATE data_alert SET status = 'APPROVED' WHERE alert_id = (SELECT MIN(alert_id) FROM data_alert WHERE status = 'OPEN');
    result('13. DATA_ENTRY cannot review alerts', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_no_permission THEN
    result('13. DATA_ENTRY cannot review alerts', TRUE, first_line(SQLERRM));
  END;

  -- 14. milk for a household without cattle (rule 9)
  BEGIN
    SELECT MIN(h.household_id) INTO v_no_cattle
    FROM   household h
    WHERE  h.district_id = 43
    AND    NOT EXISTS (SELECT 1 FROM livestock l
                       WHERE l.household_id = h.household_id
                       AND   l.animal_type_id IN (1, 2, 3) AND l.males + l.females > 0);
    INSERT INTO milk_production (household_id, animal_type_id, milk_month, lactating_cows,
                                 lactating_days, litres_month, litres_consumed)
    VALUES (v_no_cattle, 3, DATE '2024-01-01', 1, 30, 60, 60);
    result('14. No milk without cattle', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_rule_broken THEN
    result('14. No milk without cattle', TRUE, first_line(SQLERRM));
  END;

  -- 15. DATA_ENTRY changes a user account
  BEGIN
    UPDATE app_user SET is_active = 'N' WHERE username = 'jean';
    result('15. Only ADMIN changes user accounts', FALSE, 'accepted!');
  EXCEPTION WHEN pkg_errors.e_no_permission THEN
    result('15. Only ADMIN changes user accounts', TRUE, first_line(SQLERRM));
  END;

  DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
  DBMS_OUTPUT.PUT_LINE('Result: ' || v_pass || ' passed, ' || v_fail || ' failed');
END;
/

ROLLBACK;    -- undo every test change (data, alerts and history)

BEGIN
  pkg_security.logout;
END;
/

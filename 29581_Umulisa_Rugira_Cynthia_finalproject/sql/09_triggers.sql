-- 09_triggers.sql   RUN AS: lf_app
-- AUTOMATIC ACTIONS (each reacts to a real event):
--   trg_found_item_rules  BEFORE INSERT/UPDATE found_items : blocks future date; blocks changing a RETURNED item (rules 1, 3)
--   trg_costly_alert      AFTER  INSERT found_items        : notifies admins when a costly item is logged   (rule 5)
--   trg_match_rules       BEFORE INSERT matches            : blocks mismatches, returned, for-disposal items (rules 2, 3, 7)
--   trg_match_notify      AFTER  INSERT matches            : notifies the passenger of a possible match
--   trg_match_confirmed   AFTER  UPDATE matches            : sets item + report MATCHED, notifies passenger
--   trg_block_bad_claim   BEFORE INSERT claims             : blocks claims on returned / for-disposal items (rules 3, 7)
--   trg_claim_collected   BEFORE UPDATE claims             : on COLLECTED sets date, item RETURNED, report CLOSED
--   trg_forecast_alert    AFTER  INSERT item_forecasts     : warns admins when next week looks busy
--   trg_user_rules        BEFORE INSERT/UPDATE app_users   : officers must have an airport (rule 6)
--   trg_audit_*           AFTER  INSERT/UPDATE/DELETE      : HISTORY of who changed what and when

CREATE OR REPLACE TRIGGER trg_found_item_rules
BEFORE INSERT OR UPDATE ON found_items FOR EACH ROW
BEGIN
  IF :NEW.date_found > TRUNC(SYSDATE) THEN
    RAISE_APPLICATION_ERROR(-20001, 'Rule 1: the date found cannot be in the future.');
  END IF;
  IF UPDATING AND :OLD.status = 'RETURNED' AND :NEW.status <> 'RETURNED' THEN
    RAISE_APPLICATION_ERROR(-20003, 'Rule 3: an item already RETURNED to its owner cannot change status.');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_costly_alert
AFTER INSERT ON found_items FOR EACH ROW
DECLARE
  l_city VARCHAR2(60);
BEGIN
  IF NOT pkg_security.g_loading AND pkg_items.is_costly(:NEW.category_id, :NEW.description) = 'Y' THEN
    SELECT city_name INTO l_city FROM airports WHERE airport_id = :NEW.airport_id;
    pkg_notify.notify_admins('Costly item logged at ' || l_city || ': ' || :NEW.item_code ||
                             ' (' || SUBSTR(:NEW.description, 1, 80) || '). Only an ADMIN can approve its claim.');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_match_rules
BEFORE INSERT ON matches FOR EACH ROW
DECLARE
  l_rep  lost_reports%ROWTYPE;
  l_item found_items%ROWTYPE;
BEGIN
  BEGIN
    SELECT * INTO l_rep  FROM lost_reports WHERE report_id = :NEW.report_id;
    SELECT * INTO l_item FROM found_items  WHERE item_id   = :NEW.item_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20014, 'Report or item not found.');
  END;
  IF l_item.status = 'RETURNED' THEN
    RAISE_APPLICATION_ERROR(-20003, 'Rule 3: this item was already RETURNED to its owner.');
  ELSIF l_item.status = 'FOR_DISPOSAL' THEN
    RAISE_APPLICATION_ERROR(-20007, 'Rule 7: this item is FOR_DISPOSAL (unclaimed over ' || pkg_items.c_unclaimed_days || ' days) and can no longer be matched.');
  END IF;
  IF l_rep.airport_id <> l_item.airport_id THEN
    RAISE_APPLICATION_ERROR(-20002, 'Rule 2: report and item are at different airports.');
  ELSIF l_rep.category_id <> l_item.category_id THEN
    RAISE_APPLICATION_ERROR(-20002, 'Rule 2: report and item are in different categories.');
  ELSIF l_item.date_found < l_rep.date_lost THEN
    RAISE_APPLICATION_ERROR(-20002, 'Rule 2: the item was found BEFORE the passenger lost it.');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_match_notify
AFTER INSERT ON matches FOR EACH ROW
DECLARE
  l_passenger NUMBER;
BEGIN
  SELECT passenger_id INTO l_passenger FROM lost_reports WHERE report_id = :NEW.report_id;
  pkg_notify.add_note(l_passenger, 'Good news: staff found a possible match for your lost report #' || :NEW.report_id || ' (match #' || :NEW.match_id || ').');
END;
/

CREATE OR REPLACE TRIGGER trg_match_confirmed
AFTER UPDATE OF status ON matches FOR EACH ROW
DECLARE
  l_passenger NUMBER;
BEGIN
  SELECT passenger_id INTO l_passenger FROM lost_reports WHERE report_id = :NEW.report_id;
  IF :NEW.status = 'CONFIRMED' AND :OLD.status <> 'CONFIRMED' THEN
    UPDATE found_items  SET status = 'MATCHED' WHERE item_id   = :NEW.item_id;
    UPDATE lost_reports SET status = 'MATCHED' WHERE report_id = :NEW.report_id;
    pkg_notify.add_note(l_passenger, 'Match #' || :NEW.match_id || ' is CONFIRMED. You can now claim your item with an ID.');
  ELSIF :NEW.status = 'REJECTED' AND :OLD.status <> 'REJECTED' THEN
    pkg_notify.add_note(l_passenger, 'Match #' || :NEW.match_id || ' was rejected by staff. We keep looking.');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_block_bad_claim
BEFORE INSERT ON claims FOR EACH ROW
DECLARE
  l_status VARCHAR2(15);
BEGIN
  BEGIN
    SELECT f.status INTO l_status FROM matches m JOIN found_items f ON f.item_id = m.item_id
     WHERE m.match_id = :NEW.match_id;
  EXCEPTION WHEN NO_DATA_FOUND THEN
    RAISE_APPLICATION_ERROR(-20014, 'Match not found.');
  END;
  IF l_status = 'RETURNED' THEN
    RAISE_APPLICATION_ERROR(-20003, 'Rule 3: this item was already RETURNED, it cannot be claimed again.');
  ELSIF l_status = 'FOR_DISPOSAL' THEN
    RAISE_APPLICATION_ERROR(-20007, 'Rule 7: this item is FOR_DISPOSAL and can no longer be claimed.');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_claim_collected
BEFORE UPDATE OF status ON claims FOR EACH ROW
DECLARE
  l_item NUMBER; l_report NUMBER;
BEGIN
  IF :NEW.status = 'COLLECTED' AND :OLD.status <> 'COLLECTED' THEN
    :NEW.collected_at := SYSDATE;
    SELECT item_id, report_id INTO l_item, l_report FROM matches WHERE match_id = :NEW.match_id;
    UPDATE found_items  SET status = 'RETURNED' WHERE item_id   = l_item;
    UPDATE lost_reports SET status = 'CLOSED'   WHERE report_id = l_report;
    pkg_notify.add_note(:NEW.passenger_id, 'Your item was handed over (claim #' || :NEW.claim_id || '). Case closed. Thank you!');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_forecast_alert
AFTER INSERT ON item_forecasts FOR EACH ROW
WHEN (NEW.is_best = 'Y')
DECLARE
  l_avg NUMBER; l_city VARCHAR2(60);
BEGIN
  SELECT AVG(items) INTO l_avg FROM v_weekly_items WHERE airport_id = :NEW.airport_id;
  IF l_avg > 0 AND :NEW.predicted_items > l_avg * pkg_items.c_forecast_alert_factor THEN
    SELECT city_name INTO l_city FROM airports WHERE airport_id = :NEW.airport_id;
    pkg_notify.notify_admins('Forecast warning: ' || l_city || ' expects about ' || :NEW.predicted_items ||
                             ' found items in the week of ' || TO_CHAR(:NEW.week_start, 'DD-MM-YYYY') ||
                             ' (usual week: ' || ROUND(l_avg, 1) || '). Plan extra storage and staff.');
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_user_rules
BEFORE INSERT OR UPDATE ON app_users FOR EACH ROW
DECLARE
  l_role VARCHAR2(20);
BEGIN
  SELECT role_name INTO l_role FROM roles WHERE role_id = :NEW.role_id;
  IF l_role = 'OFFICER' AND :NEW.airport_id IS NULL THEN
    RAISE_APPLICATION_ERROR(-20006, 'Rule 6: an OFFICER must be assigned to an airport.');
  END IF;
END;
/

-- ===== HISTORY (audit) triggers =====
CREATE OR REPLACE TRIGGER trg_audit_found_items
AFTER INSERT OR UPDATE OR DELETE ON found_items FOR EACH ROW
DECLARE
  l_user_id NUMBER := pkg_security.current_user_id;
  l_action  VARCHAR2(10);
  l_old_val VARCHAR2(400);
  l_new_val VARCHAR2(400);
BEGIN
  IF NOT pkg_security.g_loading THEN
    l_action := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
    l_old_val := CASE WHEN INSERTING THEN NULL ELSE 'status=' || :OLD.status END;
    l_new_val := CASE WHEN DELETING THEN NULL ELSE 'status=' || :NEW.status || ', code=' || :NEW.item_code END;

    INSERT INTO audit_log (user_id, table_name, action, record_id, old_value, new_value)
    VALUES (l_user_id, 'FOUND_ITEMS', l_action,
            TO_CHAR(NVL(:NEW.item_id, :OLD.item_id)),
            l_old_val, l_new_val);
  END IF;
END;
/

CREATE OR REPLACE TRIGGER trg_audit_matches
AFTER INSERT OR UPDATE OR DELETE ON matches FOR EACH ROW
DECLARE
  l_user_id NUMBER := pkg_security.current_user_id;
  l_action  VARCHAR2(10);
  l_old_val VARCHAR2(400);
  l_new_val VARCHAR2(400);
BEGIN
  l_action := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
  l_old_val := CASE WHEN INSERTING THEN NULL ELSE 'status=' || :OLD.status END;
  l_new_val := CASE WHEN DELETING THEN NULL ELSE 'status=' || :NEW.status || ', report=' || :NEW.report_id || ', item=' || :NEW.item_id END;

  INSERT INTO audit_log (user_id, table_name, action, record_id, old_value, new_value)
  VALUES (l_user_id, 'MATCHES', l_action,
          TO_CHAR(NVL(:NEW.match_id, :OLD.match_id)),
          l_old_val, l_new_val);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_claims
AFTER INSERT OR UPDATE OR DELETE ON claims FOR EACH ROW
DECLARE
  l_user_id NUMBER := pkg_security.current_user_id;
  l_action  VARCHAR2(10);
  l_old_val VARCHAR2(400);
  l_new_val VARCHAR2(400);
BEGIN
  l_action := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
  l_old_val := CASE WHEN INSERTING THEN NULL ELSE 'status=' || :OLD.status || ', id=' || NVL(:OLD.id_type, '-') END;
  l_new_val := CASE WHEN DELETING THEN NULL ELSE 'status=' || :NEW.status || ', id=' || NVL(:NEW.id_type, '-') END;

  INSERT INTO audit_log (user_id, table_name, action, record_id, old_value, new_value)
  VALUES (l_user_id, 'CLAIMS', l_action,
          TO_CHAR(NVL(:NEW.claim_id, :OLD.claim_id)),
          l_old_val, l_new_val);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_users
AFTER INSERT OR UPDATE OR DELETE ON app_users FOR EACH ROW
DECLARE
  l_user_id NUMBER := pkg_security.current_user_id;
  l_action  VARCHAR2(10);
  l_old_val VARCHAR2(400);
  l_new_val VARCHAR2(400);
BEGIN
  l_action := CASE WHEN INSERTING THEN 'INSERT' WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END;
  l_old_val := CASE WHEN INSERTING THEN NULL ELSE 'active=' || :OLD.is_active || ', role=' || :OLD.role_id END;
  l_new_val := CASE WHEN DELETING THEN NULL ELSE 'active=' || :NEW.is_active || ', role=' || :NEW.role_id || ', user=' || :NEW.username END;

  INSERT INTO audit_log (user_id, table_name, action, record_id, old_value, new_value)
  VALUES (l_user_id, 'APP_USERS', l_action,
          TO_CHAR(NVL(:NEW.user_id, :OLD.user_id)),
          l_old_val, l_new_val);
END;
/
SELECT trigger_name, status FROM user_triggers ORDER BY trigger_name;

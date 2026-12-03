-- =====================================================================
-- Food Safe Watch - 05_triggers.sql
-- Run as FOODSAFE (XEPDB1), AFTER 04_pkg_security.sql.
--
-- TRIGGERS = automatic actions. They fire by themselves when data changes,
-- so the rules hold even if someone types an INSERT/UPDATE by hand.
--
--   Trigger                      Fires when                       Rule
--   ---------------------------  -------------------------------  ------
--   trg_inspections_check        before an inspection is saved     3, 4
--   trg_inspections_high_risk    after an inspection is added      5
--   trg_inspections_fail_streak  after an inspection is added      7
--   trg_violations_critical      after violations are added        6
--   trg_alerts_close             before an alert's status changes  8
--   trg_audit_inspections        after any change to inspections   9
--   trg_audit_alerts             after any change to alerts        9
--   trg_audit_score_limits       after any change to score limits  9
--
-- The data loaded in step 3 was loaded BEFORE these triggers existed,
-- so section 3 brings that history in line with the rules once.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

-- =====================================================================
-- 0. History must also accept the decisions CONFIRM and CLOSE (rule 9)
-- =====================================================================
ALTER TABLE audit_history DROP CONSTRAINT ck_audit_action;
ALTER TABLE audit_history ADD CONSTRAINT ck_audit_action
  CHECK (action IN ('INSERT','UPDATE','DELETE','CONFIRM','CLOSE'));

-- =====================================================================
-- 1. TRIGGERS ON INSPECTIONS
-- =====================================================================

-- ---------------------------------------------------------------------
-- RULE 3 + RULE 4 - before an inspection is saved
--   * date not in the future, score not negative   -> clear error -20003
--   * grade worked out by fn_compute_grade, never typed by hand
-- (A CHECK constraint cannot use SYSDATE, so "not in the future" lives here.)
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_inspections_check
  BEFORE INSERT OR UPDATE OF score, inspection_date ON inspections
  FOR EACH ROW
BEGIN
  IF :NEW.inspection_date > SYSDATE THEN
    RAISE_APPLICATION_ERROR(-20003,
      'Rule 3: inspection date ' || TO_CHAR(:NEW.inspection_date, 'DD-MON-YYYY')
      || ' is in the future.');
  END IF;

  IF :NEW.score < 0 THEN
    RAISE_APPLICATION_ERROR(-20003,
      'Rule 3: score cannot be negative (got ' || :NEW.score || ').');
  END IF;

  -- Rule 4: whatever grade was typed, it is replaced by the computed one
  :NEW.grade := fn_compute_grade(:NEW.score);
END;
/

-- ---------------------------------------------------------------------
-- RULE 5 - after an inspection is added
--   * if it is a re-inspection: the open re-inspection is marked DONE
--   * score >= HIGH_RISK_SCORE (28): High-Risk Alert + re-inspection
--     due within REINSPECT_DAYS (30) days
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_inspections_high_risk
  AFTER INSERT ON inspections
  FOR EACH ROW
DECLARE
  v_high_risk   score_limits.limit_value%TYPE;
  v_days        score_limits.limit_value%TYPE;
  v_is_reinsp   inspection_types.is_reinspection%TYPE;
  v_open        NUMBER;
BEGIN
  SELECT limit_value INTO v_high_risk FROM score_limits WHERE limit_name = 'HIGH_RISK_SCORE';
  SELECT limit_value INTO v_days      FROM score_limits WHERE limit_name = 'REINSPECT_DAYS';
  SELECT is_reinspection INTO v_is_reinsp FROM inspection_types WHERE type_id = :NEW.type_id;

  -- a) a re-inspection closes the scheduled one
  IF v_is_reinsp = 'Y' THEN
    UPDATE reinspections
    SET    status             = 'DONE',
           done_inspection_id = :NEW.inspection_id
    WHERE  restaurant_id = :NEW.restaurant_id
    AND    status        = 'SCHEDULED';
  END IF;

  -- b) high score: alert + re-inspection
  IF :NEW.score >= v_high_risk THEN
    INSERT INTO alerts (restaurant_id, inspection_id, alert_type, message)
    VALUES (:NEW.restaurant_id, :NEW.inspection_id, 'HIGH_RISK',
            'Rule 5: score ' || :NEW.score || ' (grade ' || :NEW.grade || ') on '
            || TO_CHAR(:NEW.inspection_date, 'DD-MON-YYYY')
            || '. Re-inspection due by '
            || TO_CHAR(:NEW.inspection_date + v_days, 'DD-MON-YYYY') || '.');

    SELECT COUNT(*) INTO v_open
    FROM   reinspections
    WHERE  restaurant_id = :NEW.restaurant_id
    AND    status        = 'SCHEDULED';

    IF v_open = 0 THEN
      INSERT INTO reinspections (restaurant_id, source_inspection_id, due_date, scheduled_by)
      VALUES (:NEW.restaurant_id, :NEW.inspection_id,
              :NEW.inspection_date + v_days, pkg_security.current_user_id);
    END IF;
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- RULE 7 - after an inspection is added
--   failed (grade C) -> fail_streak + 1;  passed -> fail_streak back to 0
--   fail_streak reaches FAILS_FOR_CLOSURE (3) -> Closure Review + alert
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_inspections_fail_streak
  AFTER INSERT ON inspections
  FOR EACH ROW
DECLARE
  v_limit   score_limits.limit_value%TYPE;
  v_streak  restaurants.fail_streak%TYPE;
  v_status  restaurants.status%TYPE;
BEGIN
  SELECT limit_value INTO v_limit FROM score_limits WHERE limit_name = 'FAILS_FOR_CLOSURE';

  IF :NEW.grade = 'C' THEN
    UPDATE restaurants
    SET    fail_streak = fail_streak + 1
    WHERE  restaurant_id = :NEW.restaurant_id
    RETURNING fail_streak, status INTO v_streak, v_status;

    IF v_streak >= v_limit AND v_status = 'ACTIVE' THEN
      UPDATE restaurants
      SET    status = 'CLOSURE_REVIEW'
      WHERE  restaurant_id = :NEW.restaurant_id;

      INSERT INTO alerts (restaurant_id, inspection_id, alert_type, message)
      VALUES (:NEW.restaurant_id, :NEW.inspection_id, 'CLOSURE_REVIEW',
              'Rule 7: ' || v_streak || ' failed inspections in a row. Restaurant flagged for Closure Review.');
    END IF;
  ELSE
    UPDATE restaurants
    SET    fail_streak = 0
    WHERE  restaurant_id = :NEW.restaurant_id;
  END IF;
END;
/

-- =====================================================================
-- 2. TRIGGERS ON VIOLATIONS AND ALERTS
-- =====================================================================

-- ---------------------------------------------------------------------
-- RULE 6 - after violations are added to an inspection
--   3 or more CRITICAL violations in one inspection -> Critical Violation Alert
--
-- This is a COMPOUND trigger: one trigger with two moments.
--   AFTER EACH ROW  - just remember which inspection got a violation
--   AFTER STATEMENT - now count the critical violations of each one
-- Counting inside AFTER EACH ROW would read the table that is being
-- changed, which Oracle forbids (error ORA-04091 "mutating table").
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_violations_critical
  FOR INSERT ON inspection_violations
  COMPOUND TRIGGER

  TYPE t_id_list IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  g_ids  t_id_list;      -- inspection ids touched by this statement

  AFTER EACH ROW IS
  BEGIN
    g_ids(:NEW.inspection_id) := :NEW.inspection_id;   -- the key removes repeats
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_limit      score_limits.limit_value%TYPE;
    v_critical   NUMBER;
    v_alerts     NUMBER;
    v_rest_id    inspections.restaurant_id%TYPE;
    v_id         PLS_INTEGER;
  BEGIN
    SELECT limit_value INTO v_limit FROM score_limits WHERE limit_name = 'CRITICAL_ALERT_COUNT';

    v_id := g_ids.FIRST;
    WHILE v_id IS NOT NULL LOOP
      -- count the critical violations of this inspection
      SELECT COUNT(*) INTO v_critical
      FROM   inspection_violations iv
      JOIN   violation_codes vc ON vc.violation_code = iv.violation_code
      WHERE  iv.inspection_id  = v_id
      AND    vc.critical_flag  = 'Critical';

      UPDATE inspections
      SET    critical_count = v_critical
      WHERE  inspection_id  = v_id
      RETURNING restaurant_id INTO v_rest_id;

      -- one Critical alert per inspection is enough
      SELECT COUNT(*) INTO v_alerts
      FROM   alerts
      WHERE  inspection_id = v_id
      AND    alert_type    = 'CRITICAL_VIOLATION';

      IF v_critical >= v_limit AND v_alerts = 0 THEN
        INSERT INTO alerts (restaurant_id, inspection_id, alert_type, message)
        VALUES (v_rest_id, v_id, 'CRITICAL_VIOLATION',
                'Rule 6: ' || v_critical || ' critical violations in one inspection.');
      END IF;

      v_id := g_ids.NEXT(v_id);
    END LOOP;

    g_ids.DELETE;
  END AFTER STATEMENT;

END trg_violations_critical;
/

-- ---------------------------------------------------------------------
-- RULE 8 - before an alert's status changes
--   only INSPECTOR or ADMIN may confirm or close an alert;
--   closing needs a note; who and when are filled in automatically.
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_alerts_close
  BEFORE UPDATE OF status ON alerts
  FOR EACH ROW
BEGIN
  IF :NEW.status <> :OLD.status THEN

    IF :OLD.status = 'CLOSED' THEN
      RAISE_APPLICATION_ERROR(-20008, 'Rule 8: alert ' || :OLD.alert_id || ' is already closed.');
    END IF;

    -- access check first (rules 1, 2)
    pkg_security.require_role('INSPECTOR,ADMIN',
                              CASE :NEW.status WHEN 'CLOSED'    THEN 'close an alert'
                                               WHEN 'CONFIRMED' THEN 'confirm an alert'
                                               ELSE 'change an alert' END);

    IF :NEW.status = 'CLOSED' THEN
      IF TRIM(:NEW.closing_note) IS NULL THEN
        RAISE_APPLICATION_ERROR(-20008,
          'Rule 8: a closing note is required to close alert ' || :OLD.alert_id || '.');
      END IF;
      :NEW.closed_by := pkg_security.current_user_id;
      :NEW.closed_at := SYSDATE;
    END IF;
  END IF;
END;
/

-- =====================================================================
-- 3. ONE-TIME: bring the loaded history in line with the rules
--    (runs BEFORE the history triggers, so it is not logged 600+ times)
-- =====================================================================

-- Rule 7: failed inspections in a row at the END of each restaurant's history
UPDATE restaurants r
SET    fail_streak = (
         SELECT COUNT(*)
         FROM   inspections i
         WHERE  i.restaurant_id = r.restaurant_id
         AND    i.grade = 'C'
         AND    i.inspection_date > NVL((SELECT MAX(j.inspection_date)
                                         FROM   inspections j
                                         WHERE  j.restaurant_id = r.restaurant_id
                                         AND    j.grade <> 'C'),
                                        DATE '1900-01-01'));

UPDATE restaurants
SET    status = 'CLOSURE_REVIEW'
WHERE  fail_streak >= (SELECT limit_value FROM score_limits WHERE limit_name = 'FAILS_FOR_CLOSURE');

INSERT INTO alerts (restaurant_id, alert_type, message)
SELECT restaurant_id, 'CLOSURE_REVIEW',
       'Rule 7: ' || fail_streak || ' failed inspections in a row (from loaded history).'
FROM   restaurants
WHERE  status = 'CLOSURE_REVIEW';

-- Rules 5 and 6: look at each restaurant's LATEST inspection only
-- (the situation "today"), not at every old inspection.
INSERT INTO alerts (restaurant_id, inspection_id, alert_type, message)
SELECT restaurant_id, inspection_id, 'HIGH_RISK',
       'Rule 5: latest score ' || score || ' (grade ' || grade || ') on '
       || TO_CHAR(inspection_date, 'DD-MON-YYYY') || ' (from loaded history).'
FROM  (SELECT i.*, ROW_NUMBER() OVER (PARTITION BY restaurant_id
                                      ORDER BY inspection_date DESC, score DESC) AS rn
       FROM   inspections i)
WHERE  rn = 1
AND    score >= (SELECT limit_value FROM score_limits WHERE limit_name = 'HIGH_RISK_SCORE');

INSERT INTO reinspections (restaurant_id, source_inspection_id, due_date)
SELECT a.restaurant_id, a.inspection_id,
       i.inspection_date + (SELECT limit_value FROM score_limits WHERE limit_name = 'REINSPECT_DAYS')
FROM   alerts a
JOIN   inspections i ON i.inspection_id = a.inspection_id
WHERE  a.alert_type = 'HIGH_RISK';

INSERT INTO alerts (restaurant_id, inspection_id, alert_type, message)
SELECT restaurant_id, inspection_id, 'CRITICAL_VIOLATION',
       'Rule 6: ' || critical_count || ' critical violations in latest inspection (from loaded history).'
FROM  (SELECT i.*, ROW_NUMBER() OVER (PARTITION BY restaurant_id
                                      ORDER BY inspection_date DESC, score DESC) AS rn
       FROM   inspections i)
WHERE  rn = 1
AND    critical_count >= (SELECT limit_value FROM score_limits WHERE limit_name = 'CRITICAL_ALERT_COUNT');

COMMIT;

-- Check: expected CLOSURE_REVIEW 4, CRITICAL_VIOLATION 428, HIGH_RISK 199; re-inspections 199
SELECT alert_type, COUNT(*) AS alerts FROM alerts GROUP BY alert_type ORDER BY alert_type;
SELECT status, COUNT(*) AS reinspections FROM reinspections GROUP BY status;

-- =====================================================================
-- 4. RULE 9 - HISTORY: who, what, when
--    changed_by = the APPLICATION user (pkg_security), e.g. 'inspector1'
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_audit_inspections
  AFTER INSERT OR UPDATE OR DELETE ON inspections
  FOR EACH ROW
DECLARE
  v_action  audit_history.action%TYPE;
  v_old     audit_history.old_values%TYPE;
  v_new     audit_history.new_values%TYPE;
BEGIN
  -- INSERTING / UPDATING / DELETING are PL/SQL words: use them here,
  -- in IF statements, not inside the INSERT ... VALUES below.
  IF INSERTING THEN
    v_action := 'INSERT';
  ELSIF UPDATING THEN
    v_action := 'UPDATE';
  ELSE
    v_action := 'DELETE';
  END IF;

  IF NOT INSERTING THEN   -- there is an "old" row for UPDATE and DELETE
    v_old := 'restaurant=' || :OLD.restaurant_id
          || ', date='     || TO_CHAR(:OLD.inspection_date, 'YYYY-MM-DD')
          || ', score='    || :OLD.score
          || ', grade='    || :OLD.grade
          || ', critical=' || :OLD.critical_count;
  END IF;

  IF NOT DELETING THEN    -- there is a "new" row for INSERT and UPDATE
    v_new := 'restaurant=' || :NEW.restaurant_id
          || ', date='     || TO_CHAR(:NEW.inspection_date, 'YYYY-MM-DD')
          || ', score='    || :NEW.score
          || ', grade='    || :NEW.grade
          || ', critical=' || :NEW.critical_count;
  END IF;

  INSERT INTO audit_history (table_name, record_id, action, changed_by, old_values, new_values)
  VALUES ('INSPECTIONS', NVL(:NEW.inspection_id, :OLD.inspection_id), v_action,
          pkg_security.current_username, v_old, v_new);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_alerts
  AFTER INSERT OR UPDATE OR DELETE ON alerts
  FOR EACH ROW
DECLARE
  v_action  audit_history.action%TYPE;
  v_old     audit_history.old_values%TYPE;
  v_new     audit_history.new_values%TYPE;
BEGIN
  -- a status change is a DECISION: record it as CONFIRM or CLOSE
  IF INSERTING THEN
    v_action := 'INSERT';
  ELSIF DELETING THEN
    v_action := 'DELETE';
  ELSIF :NEW.status = 'CLOSED' AND :OLD.status <> 'CLOSED' THEN
    v_action := 'CLOSE';
  ELSIF :NEW.status = 'CONFIRMED' AND :OLD.status <> 'CONFIRMED' THEN
    v_action := 'CONFIRM';
  ELSE
    v_action := 'UPDATE';
  END IF;

  IF NOT INSERTING THEN
    v_old := 'type=' || :OLD.alert_type || ', status=' || :OLD.status;
  END IF;

  IF NOT DELETING THEN
    v_new := 'type=' || :NEW.alert_type || ', status=' || :NEW.status;
    IF :NEW.closing_note IS NOT NULL THEN
      v_new := v_new || ', note=' || SUBSTR(:NEW.closing_note, 1, 200);
    END IF;
  END IF;

  INSERT INTO audit_history (table_name, record_id, action, changed_by, old_values, new_values)
  VALUES ('ALERTS', NVL(:NEW.alert_id, :OLD.alert_id), v_action,
          pkg_security.current_username, v_old, v_new);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_score_limits
  AFTER INSERT OR UPDATE OR DELETE ON score_limits
  FOR EACH ROW
DECLARE
  v_action  audit_history.action%TYPE;
  v_old     audit_history.old_values%TYPE;
  v_new     audit_history.new_values%TYPE;
BEGIN
  IF INSERTING THEN
    v_action := 'INSERT';
  ELSIF UPDATING THEN
    v_action := 'UPDATE';
  ELSE
    v_action := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    v_old := 'value=' || :OLD.limit_value;
  END IF;

  IF NOT DELETING THEN
    v_new := 'value=' || :NEW.limit_value;
  END IF;

  INSERT INTO audit_history (table_name, record_id, action, changed_by, old_values, new_values)
  VALUES ('SCORE_LIMITS', NVL(:NEW.limit_name, :OLD.limit_name), v_action,
          pkg_security.current_username, v_old, v_new);
END;
/

-- Compile check: no rows = good
SELECT name, type, line, text FROM user_errors WHERE type = 'TRIGGER' ORDER BY name, line;

-- All triggers and their state (demo step 8 shows this list)
SELECT trigger_name, triggering_event, table_name, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;

-- =====================================================================
-- 5. TESTS - "say the event, do it, show the result" (demo step 8)
--    A test restaurant is used so real data is not changed.
--    Run each block separately: highlight BEGIN ... / then F5.
-- =====================================================================

-- Setup: a test restaurant in the Bronx (Ctrl+Enter, then COMMIT)
INSERT INTO restaurants (restaurant_id, dba_name, borough_id, street)
SELECT 99999901, 'TEST DINER (DEMO)', borough_id, 'TEST STREET'
FROM   boroughs WHERE borough_name = 'Bronx';
COMMIT;

-- Test A - RULE 4: score 12 -> grade A worked out automatically (even if 'C' is typed)
BEGIN
  pkg_security.login('inspector1');
  INSERT INTO inspections (restaurant_id, type_id, inspection_date, score, grade, inspector_id)
  SELECT 99999901, type_id, SYSDATE - 40, 12, 'C', pkg_security.current_user_id
  FROM   inspection_types WHERE type_name = 'Cycle Inspection / Initial Inspection';
  COMMIT;
END;
/
SELECT inspection_id, inspection_date, score, grade FROM inspections
WHERE  restaurant_id = 99999901 ORDER BY inspection_id;

-- Test B - RULE 3: a date in the future is refused (expect ORA-20003)
BEGIN
  pkg_security.login('inspector1');
  INSERT INTO inspections (restaurant_id, type_id, inspection_date, score, inspector_id)
  SELECT 99999901, type_id, SYSDATE + 10, 20, pkg_security.current_user_id
  FROM   inspection_types WHERE type_name = 'Cycle Inspection / Initial Inspection';
END;
/

-- Test C - RULES 5 + 7: three failed inspections in a row (scores 35, 40, 45)
--   each one -> High-Risk Alert; the first schedules a re-inspection;
--   the third -> Closure Review
BEGIN
  pkg_security.login('inspector1');
  INSERT INTO inspections (restaurant_id, type_id, inspection_date, score, inspector_id)
  SELECT 99999901, type_id, SYSDATE - 30, 35, pkg_security.current_user_id
  FROM   inspection_types WHERE type_name = 'Cycle Inspection / Initial Inspection';
  INSERT INTO inspections (restaurant_id, type_id, inspection_date, score, inspector_id)
  SELECT 99999901, type_id, SYSDATE - 20, 40, pkg_security.current_user_id
  FROM   inspection_types WHERE type_name = 'Cycle Inspection / Re-inspection';
  INSERT INTO inspections (restaurant_id, type_id, inspection_date, score, inspector_id)
  SELECT 99999901, type_id, SYSDATE - 10, 45, pkg_security.current_user_id
  FROM   inspection_types WHERE type_name = 'Cycle Inspection / Re-inspection';
  COMMIT;
END;
/
SELECT restaurant_id, dba_name, status, fail_streak FROM restaurants WHERE restaurant_id = 99999901;
SELECT alert_id, alert_type, status, message FROM alerts WHERE restaurant_id = 99999901 ORDER BY alert_id;
SELECT reinspection_id, source_inspection_id, due_date, status, done_inspection_id
FROM   reinspections WHERE restaurant_id = 99999901 ORDER BY reinspection_id;

-- Test D - RULE 6: three critical violations on the latest test inspection
BEGIN
  pkg_security.login('inspector1');
  INSERT INTO inspection_violations (inspection_id, violation_code)
  SELECT MAX(inspection_id), '04L' FROM inspections WHERE restaurant_id = 99999901
  UNION ALL
  SELECT MAX(inspection_id), '04N' FROM inspections WHERE restaurant_id = 99999901
  UNION ALL
  SELECT MAX(inspection_id), '06D' FROM inspections WHERE restaurant_id = 99999901;
  COMMIT;
END;
/
SELECT alert_id, alert_type, message FROM alerts
WHERE  restaurant_id = 99999901 AND alert_type = 'CRITICAL_VIOLATION';

-- Test E - RULE 8 (should FAIL): a PUBLIC user tries to close an alert
BEGIN
  pkg_security.login('public1');
  UPDATE alerts SET status = 'CLOSED', closing_note = 'Looks fine'
  WHERE  alert_id = (SELECT MIN(alert_id) FROM alerts WHERE restaurant_id = 99999901);
END;
/

-- Test F - RULE 8 (should FAIL): an inspector closes an alert WITHOUT a note
BEGIN
  pkg_security.login('inspector1');
  UPDATE alerts SET status = 'CLOSED'
  WHERE  alert_id = (SELECT MIN(alert_id) FROM alerts WHERE restaurant_id = 99999901);
END;
/

-- Test G - RULE 8 (should WORK): an inspector closes an alert WITH a note
BEGIN
  pkg_security.login('inspector1');
  UPDATE alerts SET status = 'CLOSED',
                    closing_note = 'Re-inspected: kitchen cleaned, pest control contract shown.'
  WHERE  alert_id = (SELECT MIN(alert_id) FROM alerts WHERE restaurant_id = 99999901);
  COMMIT;
END;
/
SELECT a.alert_id, a.status, u.username AS closed_by, a.closed_at, a.closing_note
FROM   alerts a LEFT JOIN app_users u ON u.user_id = a.closed_by
WHERE  a.restaurant_id = 99999901 ORDER BY a.alert_id;

-- Test H - RULE 9: the history shows the APPLICATION user, the action and the time
SELECT changed_at, changed_by, table_name, record_id, action, old_values, new_values
FROM   audit_history
ORDER  BY audit_id DESC
FETCH FIRST 15 ROWS ONLY;

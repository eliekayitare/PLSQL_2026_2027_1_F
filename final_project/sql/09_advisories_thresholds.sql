-- =====================================================================
-- 09_advisories_thresholds.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Needs (run first): 04_pkg_security, 04b_pkg_rules, 07_alerts, 08_alert_flow.
--
-- ADDS
--   pkg_advice        create / approve / publish an advisory       (rule 6)
--   pkg_thresholds    change a threshold limit                     (rule 7)
--   trg_advisory_guard        only an active AGRONOMIST can approve; order DRAFT > APPROVED > PUBLISHED,
--                             even against raw SQL
--   trg_alert_close_tasks     resolving an alert closes its open phone tasks automatically
--
-- ERROR NUMBERS
--   -20030 only an agronomist may approve or publish   -20031 advisory text is empty
--   -20032 wrong advisory status move (publish before approve, going backwards)
--   -20033 advisory not found   -20035 threshold not found
--   -20036 threshold order broken (Watch/Warning/Critical must stay in order)
--   -20037 threshold value not valid
--   (plus -20001 / -20002 / -20003 / -20004 from pkg_security)
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_advice AS
  -- Writes a DRAFT advisory for an alert. AGRONOMIST or FIELD_AGENT, inside their own scope.
  PROCEDURE create_advisory(p_user_id IN NUMBER, p_alert_id IN NUMBER, p_text IN VARCHAR2);

  -- DRAFT > APPROVED. Only an active AGRONOMIST. Stamps who and when (by trigger).
  PROCEDURE approve_advisory(p_user_id IN NUMBER, p_advisory_id IN NUMBER);

  -- APPROVED > PUBLISHED. Only an active AGRONOMIST.
  PROCEDURE publish_advisory(p_user_id IN NUMBER, p_advisory_id IN NUMBER);
END pkg_advice;
/

CREATE OR REPLACE PACKAGE BODY pkg_advice AS

  -- which alert does this advisory belong to? (stops with -20033 if it does not exist)
  FUNCTION alert_of(p_advisory_id IN NUMBER) RETURN NUMBER IS
    v_alert advisories.alert_id%TYPE;
  BEGIN
    SELECT alert_id INTO v_alert FROM advisories WHERE advisory_id = p_advisory_id;
    RETURN v_alert;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20033, 'Advisory ' || p_advisory_id || ' does not exist.');
  END alert_of;

  -- the user must be allowed to see the cooperative that owns the alert (rule 2)
  PROCEDURE check_alert_access(p_user_id IN NUMBER, p_alert_id IN NUMBER) IS
    v_coop sites.cooperative_id%TYPE;
  BEGIN
    BEGIN
      SELECT s.cooperative_id INTO v_coop
      FROM   alerts a JOIN sites s ON s.site_id = a.site_id
      WHERE  a.alert_id = p_alert_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20022, 'Alert ' || p_alert_id || ' does not exist.');
    END;
    pkg_security.require_cooperative_access(p_user_id, v_coop);
  END check_alert_access;

  PROCEDURE create_advisory(p_user_id IN NUMBER, p_alert_id IN NUMBER, p_text IN VARCHAR2) IS
  BEGIN
    pkg_security.require_role(p_user_id, 'AGRONOMIST,FIELD_AGENT');
    check_alert_access(p_user_id, p_alert_id);
    IF TRIM(p_text) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20031, 'The advisory text cannot be empty.');
    END IF;
    INSERT INTO advisories (alert_id, message_text, created_by)
    VALUES (p_alert_id, SUBSTR(TRIM(p_text), 1, 500), p_user_id);
    COMMIT;
    pkg_security.clear_current_user;
  END create_advisory;

  PROCEDURE approve_advisory(p_user_id IN NUMBER, p_advisory_id IN NUMBER) IS
  BEGIN
    pkg_security.require_role(p_user_id, 'AGRONOMIST');
    check_alert_access(p_user_id, alert_of(p_advisory_id));
    UPDATE advisories SET status = 'APPROVED' WHERE advisory_id = p_advisory_id;   -- trigger checks + stamps
    COMMIT;
    pkg_security.clear_current_user;
  END approve_advisory;

  PROCEDURE publish_advisory(p_user_id IN NUMBER, p_advisory_id IN NUMBER) IS
  BEGIN
    pkg_security.require_role(p_user_id, 'AGRONOMIST');
    check_alert_access(p_user_id, alert_of(p_advisory_id));
    UPDATE advisories SET status = 'PUBLISHED' WHERE advisory_id = p_advisory_id;  -- trigger checks the order
    COMMIT;
    pkg_security.clear_current_user;
  END publish_advisory;

END pkg_advice;
/

-- ---------- thresholds: only an agronomist, and the three levels must stay in order ----------
CREATE OR REPLACE PACKAGE pkg_thresholds AS
  -- Changes one limit. Only an active AGRONOMIST (rule 7). Every change is written to audit_log.
  PROCEDURE change_threshold(p_user_id IN NUMBER, p_threshold_id IN NUMBER, p_new_limit IN NUMBER);
END pkg_thresholds;
/

CREATE OR REPLACE PACKAGE BODY pkg_thresholds AS

  PROCEDURE change_threshold(p_user_id IN NUMBER, p_threshold_id IN NUMBER, p_new_limit IN NUMBER) IS
    v_crop crop_thresholds.crop_id%TYPE;
    v_var  crop_thresholds.variable%TYPE;
    v_sev  crop_thresholds.severity%TYPE;
    v_dir  crop_thresholds.direction%TYPE;
    v_w NUMBER;  v_wa NUMBER;  v_c NUMBER;  v_val NUMBER;
    v_ok BOOLEAN;
  BEGIN
    pkg_security.require_role(p_user_id, 'AGRONOMIST');

    BEGIN
      SELECT crop_id, variable, severity, direction
      INTO   v_crop, v_var, v_sev, v_dir
      FROM   crop_thresholds WHERE threshold_id = p_threshold_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20035, 'Threshold ' || p_threshold_id || ' does not exist.');
    END;

    IF p_new_limit IS NULL OR (v_var = 'RAIN_MM' AND p_new_limit < 0) THEN
      RAISE_APPLICATION_ERROR(-20037, 'The new limit is not valid (it must be a number, and rainfall cannot be negative).');
    END IF;

    -- read the three limits of this crop and variable, with the new value replacing this one
    FOR r IN (SELECT severity, limit_value FROM crop_thresholds
              WHERE  crop_id = v_crop AND variable = v_var) LOOP
      v_val := CASE WHEN r.severity = v_sev THEN p_new_limit ELSE r.limit_value END;
      IF    r.severity = 'WATCH'   THEN v_w  := v_val;
      ELSIF r.severity = 'WARNING' THEN v_wa := v_val;
      ELSE                              v_c  := v_val;
      END IF;
    END LOOP;

    IF v_dir = 'ABOVE' THEN
      v_ok := (v_w < v_wa AND v_wa < v_c);
      IF NOT v_ok THEN
        RAISE_APPLICATION_ERROR(-20036,
          'Threshold order broken: for an ABOVE limit, WATCH < WARNING < CRITICAL must hold (would be '
          || v_w || ' / ' || v_wa || ' / ' || v_c || ').');
      END IF;
    ELSE
      v_ok := (v_w > v_wa AND v_wa > v_c);
      IF NOT v_ok THEN
        RAISE_APPLICATION_ERROR(-20036,
          'Threshold order broken: for a BELOW limit, WATCH > WARNING > CRITICAL must hold (would be '
          || v_w || ' / ' || v_wa || ' / ' || v_c || ').');
      END IF;
    END IF;

    UPDATE crop_thresholds
    SET    limit_value = p_new_limit, updated_by = p_user_id, updated_at = SYSTIMESTAMP
    WHERE  threshold_id = p_threshold_id;
    COMMIT;
    pkg_security.clear_current_user;
  END change_threshold;

END pkg_thresholds;
/

-- ---------- triggers ----------

-- The advisory life cycle: DRAFT > APPROVED > PUBLISHED, approval only by an active agronomist.
CREATE OR REPLACE TRIGGER trg_advisory_guard
BEFORE UPDATE OF status ON advisories
FOR EACH ROW
DECLARE
  v_role roles.role_name%TYPE;
BEGIN
  v_role := pkg_security.get_role(pkg_security.current_user_id);   -- NULL when nobody passed a role check

  IF :OLD.status = 'DRAFT' AND :NEW.status = 'APPROVED' THEN
    IF v_role IS NULL OR v_role <> 'AGRONOMIST' THEN
      RAISE_APPLICATION_ERROR(-20030, 'An advisory can only be approved by an active agronomist.');
    END IF;
    :NEW.approved_by := pkg_security.current_user_id;     -- filled in automatically
    :NEW.approved_at := SYSTIMESTAMP;

  ELSIF :OLD.status = 'APPROVED' AND :NEW.status = 'PUBLISHED' THEN
    IF v_role IS NULL OR v_role <> 'AGRONOMIST' THEN
      RAISE_APPLICATION_ERROR(-20030, 'An advisory can only be published by an active agronomist.');
    END IF;

  ELSE
    RAISE_APPLICATION_ERROR(-20032,
      'An advisory must be approved before it is published, and its status only moves forward '
      || '(DRAFT, APPROVED, PUBLISHED). It cannot go from ' || :OLD.status || ' to ' || :NEW.status || '.');
  END IF;
END trg_advisory_guard;
/

-- When an alert is resolved, its phone tasks that are still open are closed automatically.
CREATE OR REPLACE TRIGGER trg_alert_close_tasks
AFTER UPDATE OF status ON alerts
FOR EACH ROW
WHEN (NEW.status = 'RESOLVED')
BEGIN
  UPDATE contact_tasks
  SET    status       = 'DONE',
         completed_at = NVL(completed_at, SYSTIMESTAMP),
         notes        = SUBSTR(CASE WHEN notes IS NULL THEN '' ELSE notes || ' | ' END
                               || 'Closed automatically: alert resolved', 1, 300)
  WHERE  alert_id = :NEW.alert_id
  AND    status <> 'DONE';
END trg_alert_close_tasks;
/

-- CHECK 1: compile errors. EMPTY = good.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;
-- CHECK 2: 6 triggers now, all ENABLED.
SELECT trigger_name, table_name, status FROM user_triggers ORDER BY trigger_name;

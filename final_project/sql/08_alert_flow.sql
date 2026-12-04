-- =====================================================================
-- 08_alert_flow.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Needs (run first): 04_pkg_security, 04b_pkg_rules, 07_alerts.
--
-- WHAT THIS ADDS
--   pkg_alert_flow   one procedure per user action on an alert or a phone task
--   trg_alert_status_guard   the rule that protects the alert's life cycle, even from raw SQL
--
-- RULES ENFORCED HERE (with their error numbers)
--   rule 1  only active users with the right role act         -20001 / -20002 / -20003
--   rule 2  a manager only touches their own cooperative       -20004
--   rule 5  status only moves forward: NEW > ACKNOWLEDGED > RESOLVED   -20020
--           and resolving needs a recorded action              -20021
--   rule 8  a call that is not made in time is escalated to the manager
--   others  -20022 alert not found   -20023 alert already resolved   -20024 action text missing
--           -20040 task not found    -20041 not your task           -20042 bad task status
--           -20043 task already done
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_alert_flow AS

  -- Move an alert from NEW to ACKNOWLEDGED ("we have seen it").
  PROCEDURE acknowledge_alert(p_user_id IN NUMBER, p_alert_id IN NUMBER);

  -- Write down what was done about an alert (required before it can be resolved).
  PROCEDURE record_action(p_user_id IN NUMBER, p_alert_id IN NUMBER, p_action IN VARCHAR2);

  -- Move an alert from ACKNOWLEDGED to RESOLVED. Needs at least one recorded action.
  PROCEDURE resolve_alert(p_user_id IN NUMBER, p_alert_id IN NUMBER);

  -- A field agent or manager records the outcome of a phone task:
  -- p_status is CALLED, UNREACHABLE or DONE.
  PROCEDURE update_task(p_user_id IN NUMBER, p_task_id IN NUMBER,
                        p_status IN VARCHAR2, p_notes IN VARCHAR2 DEFAULT NULL);

  -- Rule 8: agent call tasks still PENDING after p_hours are marked ESCALATED and the
  -- cooperative manager(s) get an emergency task. Only ADMIN or AGRONOMIST may run it.
  PROCEDURE escalate_overdue(p_user_id IN NUMBER,
                             p_hours   IN NUMBER DEFAULT pkg_rules.c_escalation_hours);

END pkg_alert_flow;
/

CREATE OR REPLACE PACKAGE BODY pkg_alert_flow AS

  -- Who works on alerts day to day. (ADMIN manages the system, so is not in this list.)
  c_ops_roles CONSTANT VARCHAR2(60) := 'COOP_MANAGER,FIELD_AGENT,AGRONOMIST';

  -- The alert must exist, and the user must be allowed to see its cooperative (rule 2).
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

  PROCEDURE acknowledge_alert(p_user_id IN NUMBER, p_alert_id IN NUMBER) IS
  BEGIN
    pkg_security.require_role(p_user_id, c_ops_roles);
    check_alert_access(p_user_id, p_alert_id);

    -- the trigger trg_alert_status_guard checks the move is allowed and stamps who/when
    UPDATE alerts SET status = 'ACKNOWLEDGED' WHERE alert_id = p_alert_id;
    COMMIT;
    pkg_security.clear_current_user;
  END acknowledge_alert;

  PROCEDURE record_action(p_user_id IN NUMBER, p_alert_id IN NUMBER, p_action IN VARCHAR2) IS
    v_status alerts.status%TYPE;
  BEGIN
    pkg_security.require_role(p_user_id, c_ops_roles);
    check_alert_access(p_user_id, p_alert_id);

    IF TRIM(p_action) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20024, 'Describe the action that was taken.');
    END IF;

    SELECT status INTO v_status FROM alerts WHERE alert_id = p_alert_id;
    IF v_status = 'RESOLVED' THEN
      RAISE_APPLICATION_ERROR(-20023,
        'Alert ' || p_alert_id || ' is already resolved: no more actions can be recorded.');
    END IF;

    INSERT INTO alert_actions (alert_id, action_taken, taken_by)
    VALUES (p_alert_id, SUBSTR(TRIM(p_action), 1, 500), p_user_id);
    COMMIT;
    pkg_security.clear_current_user;
  END record_action;

  PROCEDURE resolve_alert(p_user_id IN NUMBER, p_alert_id IN NUMBER) IS
  BEGIN
    pkg_security.require_role(p_user_id, c_ops_roles);
    check_alert_access(p_user_id, p_alert_id);

    -- the trigger checks: moving forward only, and an action must have been recorded
    UPDATE alerts SET status = 'RESOLVED' WHERE alert_id = p_alert_id;
    COMMIT;
    pkg_security.clear_current_user;
  END resolve_alert;

  PROCEDURE update_task(p_user_id IN NUMBER, p_task_id IN NUMBER,
                        p_status IN VARCHAR2, p_notes IN VARCHAR2 DEFAULT NULL) IS
    v_assigned contact_tasks.assigned_to%TYPE;
    v_current  contact_tasks.status%TYPE;
  BEGIN
    pkg_security.require_role(p_user_id, 'FIELD_AGENT,COOP_MANAGER');

    BEGIN
      SELECT assigned_to, status INTO v_assigned, v_current
      FROM   contact_tasks WHERE task_id = p_task_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20040, 'Task ' || p_task_id || ' does not exist.');
    END;

    IF v_assigned <> p_user_id THEN
      RAISE_APPLICATION_ERROR(-20041, 'Task ' || p_task_id || ' is not assigned to you.');
    END IF;
    IF p_status IS NULL OR p_status NOT IN ('CALLED', 'UNREACHABLE', 'DONE') THEN
      RAISE_APPLICATION_ERROR(-20042, 'Task status must be CALLED, UNREACHABLE or DONE.');
    END IF;
    IF v_current = 'DONE' THEN
      RAISE_APPLICATION_ERROR(-20043, 'Task ' || p_task_id || ' is already done.');
    END IF;

    UPDATE contact_tasks
    SET    status       = p_status,
           notes        = SUBSTR(NVL(p_notes, notes), 1, 300),
           completed_at = CASE WHEN p_status = 'DONE' THEN SYSTIMESTAMP ELSE completed_at END
    WHERE  task_id = p_task_id;
    COMMIT;
    pkg_security.clear_current_user;
  END update_task;

  PROCEDURE escalate_overdue(p_user_id IN NUMBER,
                             p_hours   IN NUMBER DEFAULT pkg_rules.c_escalation_hours) IS
  BEGIN
    pkg_security.require_role(p_user_id, 'ADMIN,AGRONOMIST');

    -- a CURSOR over every agent call that nobody has handled in time, on an unresolved alert
    FOR t IN (SELECT k.task_id, k.alert_id, k.message_text, s.cooperative_id
              FROM   contact_tasks k
              JOIN   alerts a ON a.alert_id = k.alert_id
              JOIN   sites  s ON s.site_id  = a.site_id
              WHERE  k.status = 'PENDING'
              AND    k.task_type = 'AGENT_CALL'
              AND    a.status <> 'RESOLVED'
              AND    k.created_at < SYSTIMESTAMP - NUMTODSINTERVAL(p_hours, 'HOUR')) LOOP

      UPDATE contact_tasks SET status = 'ESCALATED' WHERE task_id = t.task_id;

      -- the manager(s) get an emergency task, unless they already have one for this alert
      INSERT INTO contact_tasks (alert_id, assigned_to, task_type, message_text)
      SELECT t.alert_id, u.user_id, 'MANAGER_EMERGENCY',
             SUBSTR('ESCALATED, the agent has not called yet. ' || t.message_text, 1, 500)
      FROM   cooperative_users cu
      JOIN   app_users u ON u.user_id = cu.user_id
      WHERE  cu.cooperative_id = t.cooperative_id
      AND    u.status = 'ACTIVE'
      AND    NOT EXISTS (SELECT 1 FROM contact_tasks x
                         WHERE  x.alert_id = t.alert_id
                         AND    x.assigned_to = u.user_id
                         AND    x.task_type = 'MANAGER_EMERGENCY');
    END LOOP;
    COMMIT;
    pkg_security.clear_current_user;
  END escalate_overdue;

END pkg_alert_flow;
/

-- ---------- THE TRIGGER: the life cycle of an alert, enforced even against raw SQL ----------
CREATE OR REPLACE TRIGGER trg_alert_status_guard
BEFORE UPDATE OF status ON alerts
FOR EACH ROW
DECLARE
  v_actions NUMBER;
BEGIN
  -- only NEW > ACKNOWLEDGED and ACKNOWLEDGED > RESOLVED are allowed
  IF :NEW.status = :OLD.status THEN
    RAISE_APPLICATION_ERROR(-20020, 'Alert ' || :OLD.alert_id || ' is already ' || :OLD.status || '.');
  ELSIF NOT ((:OLD.status = 'NEW'          AND :NEW.status = 'ACKNOWLEDGED') OR
             (:OLD.status = 'ACKNOWLEDGED' AND :NEW.status = 'RESOLVED')) THEN
    RAISE_APPLICATION_ERROR(-20020,
      'Alert status can only move forward (NEW, ACKNOWLEDGED, RESOLVED). It cannot go from '
      || :OLD.status || ' to ' || :NEW.status || '.');
  END IF;

  -- fill who and when automatically
  IF :NEW.status = 'ACKNOWLEDGED' THEN
    :NEW.acknowledged_at := SYSTIMESTAMP;
    :NEW.acknowledged_by := pkg_security.current_user_id;
  ELSIF :NEW.status = 'RESOLVED' THEN
    SELECT COUNT(*) INTO v_actions FROM alert_actions WHERE alert_id = :OLD.alert_id;
    IF v_actions = 0 THEN
      RAISE_APPLICATION_ERROR(-20021,
        'Alert ' || :OLD.alert_id || ' cannot be resolved until an action has been recorded.');
    END IF;
    :NEW.resolved_at := SYSTIMESTAMP;
    :NEW.resolved_by := pkg_security.current_user_id;
  END IF;
END trg_alert_status_guard;
/

-- CHECK 1: compile errors. An EMPTY result means everything compiled cleanly.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;

-- CHECK 2: 4 triggers now, all ENABLED.
SELECT trigger_name, table_name, status FROM user_triggers ORDER BY trigger_name;

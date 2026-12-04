-- =====================================================================
-- demo/02_alert_flow.sql   (run as CLIMATE_DEV, ONE BLOCK AT A TIME, in this order)
-- Start from the state left by demo/01_alert_chain.sql block 4:
--   2 alerts (one CRITICAL, one WATCH) and 3 tasks for site HUY-C1.
-- User ids: 3 = manager_huye, 4 = manager_gicumbi, 5 = agent_south, 2 = agronomist1
-- To repeat everything: run pkg_load.run_load(p_user_id => 1), then demo 01 block 4 again.
-- =====================================================================

-- DEMO 1. Rule 2: a manager of ANOTHER cooperative is refused.
-- Expected: ORA-20004 ... user 4 is not allowed to see cooperative ...
DECLARE v NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v FROM alerts WHERE severity = 'CRITICAL';
  pkg_alert_flow.acknowledge_alert(4, v);
END;
/

-- DEMO 2. Rule 5: you cannot jump from NEW straight to RESOLVED.
-- Expected: ORA-20020 ... It cannot go from NEW to RESOLVED.
DECLARE v NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v FROM alerts WHERE severity = 'CRITICAL';
  pkg_alert_flow.resolve_alert(3, v);
END;
/

-- DEMO 3. The rightful manager acknowledges. It works, and the trigger stamps who and when.
DECLARE v NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v FROM alerts WHERE severity = 'CRITICAL';
  pkg_alert_flow.acknowledge_alert(3, v);
END;
/
-- Expected: status ACKNOWLEDGED, acknowledged_by 3, acknowledged_at filled in.
SELECT alert_id, severity, status, acknowledged_by, acknowledged_at, resolved_at
FROM   alerts WHERE severity = 'CRITICAL';

-- DEMO 4. Rule 5: resolving without a recorded action is refused.
-- Expected: ORA-20021 ... cannot be resolved until an action has been recorded.
DECLARE v NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v FROM alerts WHERE severity = 'CRITICAL';
  pkg_alert_flow.resolve_alert(3, v);
END;
/

-- DEMO 5. Record the action, then resolve. Both work.
DECLARE v NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v FROM alerts WHERE severity = 'CRITICAL';
  pkg_alert_flow.record_action(3, v, 'Moved drying beds into shade and irrigated at 6am');
  pkg_alert_flow.resolve_alert(3, v);
END;
/
-- Expected: status RESOLVED with resolved_by 3 and resolved_at filled in; one action row.
SELECT a.alert_id, a.severity, a.status, a.resolved_by, a.resolved_at,
       (SELECT COUNT(*) FROM alert_actions x WHERE x.alert_id = a.alert_id) AS actions_recorded
FROM   alerts a WHERE a.severity = 'CRITICAL';

-- DEMO 6. The rule also protects the table from RAW SQL: trying to go backwards fails.
-- Expected: ORA-20020 ... It cannot go from RESOLVED to NEW.
UPDATE alerts SET status = 'NEW' WHERE severity = 'CRITICAL';

-- DEMO 7. A field agent records the phone call for her first task.
DECLARE v NUMBER;
BEGIN
  SELECT MIN(task_id) INTO v FROM contact_tasks WHERE assigned_to = 5 AND status = 'PENDING';
  pkg_alert_flow.update_task(5, v, 'DONE', 'Reached the cooperative manager by phone');
END;
/

-- DEMO 8. Rule 8: the other task (the WATCH alert) is still PENDING. We run the escalation
-- with 0 hours so it triggers right now (normally it waits 24 hours).
BEGIN pkg_alert_flow.escalate_overdue(2, 0); END;
/
-- Expected: agent_south's WATCH task is now ESCALATED, and manager_huye has a new
-- MANAGER_EMERGENCY task for that alert, starting "ESCALATED, the agent has not called yet".
SELECT t.task_id, t.alert_id, u.username, t.task_type, t.status, t.notes, t.completed_at
FROM   contact_tasks t JOIN app_users u ON u.user_id = t.assigned_to
ORDER  BY t.task_id;

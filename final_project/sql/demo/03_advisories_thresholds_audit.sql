-- =====================================================================
-- demo/03_advisories_thresholds_audit.sql   (run as CLIMATE_DEV, ONE BLOCK AT A TIME, in order)
-- Needs 09 and 10 installed, and the WATCH alert from demo 01 (status NEW).
-- First check:  SELECT severity, status FROM alerts;
--   expected: one CRITICAL RESOLVED and one WATCH NEW. If the alerts are gone, run
--   pkg_load.run_load(1), demo 01 block 4, and demo 02, then come back.
-- User ids: 2 = agronomist1, 3 = manager_huye, 5 = agent_south
-- =====================================================================

-- DEMO 1. The manager acknowledges the WATCH alert (this one gets audited too).
DECLARE v NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v FROM alerts WHERE severity = 'WATCH';
  pkg_alert_flow.acknowledge_alert(3, v);
END;
/

-- DEMO 2. A field agent drafts an advisory for it.
DECLARE v NUMBER;
BEGIN
  SELECT MIN(alert_id) INTO v FROM alerts WHERE severity = 'WATCH';
  pkg_advice.create_advisory(5, v, 'Heavy rain expected. Clear drainage channels around the coffee plots today.');
END;
/

-- DEMO 3. Rule 6: the field agent tries to APPROVE it.
-- Expected: ORA-20002 ... role FIELD_AGENT is not allowed to do this. Allowed roles: AGRONOMIST.
DECLARE v NUMBER;
BEGIN
  SELECT MAX(advisory_id) INTO v FROM advisories;
  pkg_advice.approve_advisory(5, v);
END;
/

-- DEMO 4. Rule 6 against RAW SQL: approving without passing a role check is also blocked.
-- Expected: ORA-20030 An advisory can only be approved by an active agronomist.
UPDATE advisories SET status = 'APPROVED' WHERE advisory_id = (SELECT MAX(advisory_id) FROM advisories);

-- DEMO 5. The agronomist tries to PUBLISH before approving.
-- Expected: ORA-20032 ... It cannot go from DRAFT to PUBLISHED.
DECLARE v NUMBER;
BEGIN
  SELECT MAX(advisory_id) INTO v FROM advisories;
  pkg_advice.publish_advisory(2, v);
END;
/

-- DEMO 6. The agronomist approves, then publishes. Both work; the trigger stamps approved_by.
DECLARE v NUMBER;
BEGIN
  SELECT MAX(advisory_id) INTO v FROM advisories;
  pkg_advice.approve_advisory(2, v);
  pkg_advice.publish_advisory(2, v);
END;
/
-- Expected: status PUBLISHED, approved_by 2, approved_at filled in.
SELECT advisory_id, status, created_by, approved_by, approved_at FROM advisories;

-- DEMO 7. Rule 7: a manager tries to change a threshold.
-- Expected: ORA-20002 ... role COOP_MANAGER is not allowed to do this. Allowed roles: AGRONOMIST.
DECLARE v NUMBER;
BEGIN
  SELECT t.threshold_id INTO v FROM crop_thresholds t JOIN crops c ON c.crop_id = t.crop_id
  WHERE  c.crop_name = 'COFFEE' AND t.variable = 'TEMP_MAX' AND t.severity = 'CRITICAL';
  pkg_thresholds.change_threshold(3, v, 35);
END;
/

-- DEMO 8. The agronomist raises the coffee CRITICAL heat limit from 32 to 34. Works, and is logged.
DECLARE v NUMBER;
BEGIN
  SELECT t.threshold_id INTO v FROM crop_thresholds t JOIN crops c ON c.crop_id = t.crop_id
  WHERE  c.crop_name = 'COFFEE' AND t.variable = 'TEMP_MAX' AND t.severity = 'CRITICAL';
  pkg_thresholds.change_threshold(2, v, 34);
END;
/

-- DEMO 9. The agronomist tries to put the WATCH limit (31) above WARNING (30).
-- Expected: ORA-20036 Threshold order broken: for an ABOVE limit, WATCH < WARNING < CRITICAL must hold (would be 31 / 30 / 34).
DECLARE v NUMBER;
BEGIN
  SELECT t.threshold_id INTO v FROM crop_thresholds t JOIN crops c ON c.crop_id = t.crop_id
  WHERE  c.crop_name = 'COFFEE' AND t.variable = 'TEMP_MAX' AND t.severity = 'WATCH';
  pkg_thresholds.change_threshold(2, v, 31);
END;
/

-- DEMO 10. Put the threshold back to 32, so the earlier demos still behave the same.
DECLARE v NUMBER;
BEGIN
  SELECT t.threshold_id INTO v FROM crop_thresholds t JOIN crops c ON c.crop_id = t.crop_id
  WHERE  c.crop_name = 'COFFEE' AND t.variable = 'TEMP_MAX' AND t.severity = 'CRITICAL';
  pkg_thresholds.change_threshold(2, v, 32);
END;
/

-- DEMO 11. THE AUDIT LOG: who changed what, and when. (Your instructor asked to see the first 4 or 5 rows.)
-- Expected, newest first: the threshold put back (agronomist1), the threshold change 32 to 34,
-- advisory PUBLISHED and APPROVED (action DECISION, agronomist1), advisory INSERT (agent_south),
-- alert ACKNOWLEDGED (manager_huye).
SELECT audit_id, TO_CHAR(changed_at, 'HH24:MI:SS') AS at_time, table_name, record_id, action,
       changed_by_username AS who, changed_by_role AS role,
       DBMS_LOB.SUBSTR(old_value, 40, 1) AS old_value, DBMS_LOB.SUBSTR(new_value, 60, 1) AS new_value
FROM   v_audit_log
ORDER  BY audit_id DESC
FETCH  FIRST 10 ROWS ONLY;

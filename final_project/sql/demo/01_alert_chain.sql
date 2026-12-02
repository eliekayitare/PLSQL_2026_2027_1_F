-- =====================================================================
-- demo/01_alert_chain.sql   (run as CLIMATE_DEV, one block at a time, like in the video)
-- User ids: 1 = admin1, 2 = agronomist1, 3 = manager_huye, 7 = agronomist_old (inactive)
-- To repeat the demo from scratch, run pkg_load.run_load again (it wipes alerts and tasks).
-- =====================================================================

-- DEMO 1. A wrong reading is refused with OUR message, not a raw Oracle error (rule 3).
-- Expected: ORA-20010 ... maximum temperature 55 C is outside the believable range 0 to 40 C.
BEGIN pkg_weather.add_reading(2, 'HUY-C1', TRUNC(SYSDATE), 55, 12, 3); END;
/

-- DEMO 2. A user who is not allowed is stopped (rule 1).
-- Expected: ORA-20002 ... role COOP_MANAGER is not allowed to do this.
BEGIN pkg_weather.add_reading(3, 'HUY-C1', TRUNC(SYSDATE), 25, 12, 3); END;
/

-- DEMO 3. An inactive account is stopped (rule 1).
-- Expected: ORA-20001 ... account of user 7 is inactive.
BEGIN pkg_weather.add_reading(7, 'HUY-C1', TRUNC(SYSDATE), 25, 12, 3); END;
/

-- DEMO 4. A good but extreme reading, added by the agronomist. The triggers do the rest.
-- Max temperature 33 (coffee Critical limit is 32) and rainfall 35 mm (Watch limit is 30).
BEGIN pkg_weather.add_reading(2, 'HUY-C1', TRUNC(SYSDATE), 33, 12, 35, 4); END;
/

-- WHAT HAPPENED AUTOMATICALLY (1): the alerts. Expected 2 rows:
--   a CRITICAL alert for max temperature 33 above 32, and a WATCH alert for rainfall 35 above 30.
SELECT a.alert_id, s.site_code, a.severity, a.status, a.detail
FROM   alerts a JOIN sites s ON s.site_id = a.site_id
ORDER  BY a.alert_id;

-- WHAT HAPPENED AUTOMATICALLY (2): the phone-call tasks. Expected 3 rows:
--   the CRITICAL alert gives one task to agent_south AND one to manager_huye (emergency);
--   the WATCH alert gives one task to agent_south only. Messages are in each person's language.
SELECT t.task_id, t.alert_id, u.username, t.task_type, t.status, t.message_text
FROM   contact_tasks t JOIN app_users u ON u.user_id = t.assigned_to
ORDER  BY t.alert_id, t.task_id;

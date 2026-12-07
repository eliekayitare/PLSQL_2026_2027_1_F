-- =====================================================================
-- EV Charge Watch  |  04b_fix_sites_reload.sql
-- Rebuilds sites, chargers and sessions after the site-grouping fix.
--
-- The first load grouped stations whose names end in a plain number
-- ('SHERMAN 1' ... 'SHERMAN 17', 'RINCONADA LIB 1/2/3') as separate
-- sites. pkg_load.site_name_of now strips a trailing number with or
-- without '#', so each of those becomes one site.
-- This script clears the loaded sessions, chargers and sites and runs the
-- load again. Drivers in APP_USERS are kept and reused, and LOAD_RUNS /
-- LOAD_REJECTS keep the first run as history. Tariffs are linked again
-- afterwards by 05_derive_tariffs.sql.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

-- 1) Remove loaded sessions (and any billing rows that point to them)
EXEC pkg_load.clear_loaded_data(p_user_id => 1);

-- 2) Remove chargers and sites so they are rebuilt with the new grouping
DELETE FROM charger_alerts;
DELETE FROM demand_predictions;
DELETE FROM chargers;
UPDATE tariffs SET site_id = NULL WHERE site_id IS NOT NULL;
DELETE FROM sites;
COMMIT;

-- 3) Load again
EXEC pkg_load.run_load(p_user_id => 1);

-- 4) Check: Sherman and Rinconada should now be one site each
SELECT s.site_name, COUNT(DISTINCT c.charger_id) AS ports, COUNT(cs.session_id) AS sessions
FROM   sites s
JOIN   chargers c           ON c.site_id = s.site_id
LEFT   JOIN charging_sessions cs ON cs.charger_id = c.charger_id
GROUP  BY s.site_name
ORDER  BY sessions DESC;

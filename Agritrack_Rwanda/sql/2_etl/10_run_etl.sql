
SET SERVEROUTPUT ON

BEGIN
  pkg_etl.reset_loaded_data;   -- start clean
  load_members(1);             -- Load 1: households + members   (user 1 = patrick, ADMIN)
  load_livestock(1);           -- Load 2: livestock               (needs Load 1)
  load_milk(1);                -- Load 3: milk                    (needs Loads 1-2)
  load_sas(1);                 -- Load 4: SAS crops               (segments, farmers, plots, harvests, uses)
END;
/

-- ---------------------------------------------------------------------
-- 1. Load report: one row per file
-- ---------------------------------------------------------------------
SELECT r.run_id,
       r.source_file,
       r.rows_read,
       r.rows_loaded,
       r.rows_rejected,
       ROUND(r.rows_loaded / NULLIF(r.rows_read, 0) * 100, 1) AS pct_loaded,
       u.username                                              AS started_by,
       TO_CHAR(r.started_at, 'YYYY-MM-DD HH24:MI:SS')          AS started,
       ROUND(EXTRACT(SECOND FROM (r.finished_at - r.started_at))
             + EXTRACT(MINUTE FROM (r.finished_at - r.started_at)) * 60, 1) AS seconds
FROM   etl_run r
LEFT   JOIN app_user u ON u.user_id = r.started_by
ORDER  BY r.run_id;

-- ---------------------------------------------------------------------
-- 2. Rejected rows: per file and reason
-- ---------------------------------------------------------------------
SELECT r.source_file,
       j.reason_code,
       j.reason_text,
       COUNT(*) AS rows_rejected
FROM   etl_reject j
JOIN   etl_run    r ON r.run_id = j.run_id
GROUP  BY r.source_file, j.reason_code, j.reason_text
ORDER  BY r.source_file, rows_rejected DESC;

-- ---------------------------------------------------------------------
-- 3. Alerts for the supervisors: loaded, but suspicious
-- ---------------------------------------------------------------------
SELECT table_name, rule_code, COUNT(*) AS alerts
FROM   data_alert
GROUP  BY table_name, rule_code
ORDER  BY table_name, rule_code;

-- ---------------------------------------------------------------------
-- 4. What arrived in the clean tables
--    expected: HOUSEHOLD 3724, HH_MEMBER 16292, LIVESTOCK 7219,
--              MILK_PRODUCTION 3521, SEGMENT 1542, FARMER 14147,
--              FARM_PLOT 16980, HARVEST 37833, HARVEST_USE 31032
-- ---------------------------------------------------------------------
SELECT 'HOUSEHOLD'       AS table_name, COUNT(*) AS row_count FROM household       UNION ALL
SELECT 'HH_MEMBER',                     COUNT(*)              FROM hh_member       UNION ALL
SELECT 'LIVESTOCK',                     COUNT(*)              FROM livestock       UNION ALL
SELECT 'MILK_PRODUCTION',               COUNT(*)              FROM milk_production UNION ALL
SELECT 'SEGMENT',                       COUNT(*)              FROM segment         UNION ALL
SELECT 'FARMER',                        COUNT(*)              FROM farmer          UNION ALL
SELECT 'FARM_PLOT',                     COUNT(*)              FROM farm_plot       UNION ALL
SELECT 'HARVEST',                       COUNT(*)              FROM harvest         UNION ALL
SELECT 'HARVEST_USE',                   COUNT(*)              FROM harvest_use     UNION ALL
SELECT 'DATA_ALERT',                    COUNT(*)              FROM data_alert      UNION ALL
SELECT 'ETL_REJECT',                    COUNT(*)              FROM etl_reject;
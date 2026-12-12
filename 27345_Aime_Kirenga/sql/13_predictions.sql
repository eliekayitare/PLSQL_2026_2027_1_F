-- =========================================================
-- 13_predictions.sql : prediction staging table + Q6 view
-- Run as AIRQ, BEFORE recompiling 09_pkg_airq.sql.
-- Copy predictions.csv (from the notebook) into C:\airq_data first.
-- =========================================================

-- 1. External table that reads predictions.csv from the notebook
CREATE TABLE stg_predictions (
  grid_area_id     VARCHAR2(30),
  predicted_for    VARCHAR2(30),
  method_name      VARCHAR2(30),
  predicted_pm2_5  VARCHAR2(30)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY airq_data
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY 0x'0A'
    SKIP 1
    LOGFILE airq_data:'stg_pred.log'
    BADFILE airq_data:'stg_pred.bad'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    ( grid_area_id, predicted_for, method_name, predicted_pm2_5 )
  )
  LOCATION ('predictions.csv')
)
REJECT LIMIT UNLIMITED;

-- 2. Q6: forecast per district with the expected air level
--    (US EPA 24-hour PM2.5 breakpoints, 2024 revision)
CREATE OR REPLACE VIEW v_q6_forecast AS
SELECT d.district_name, p.predicted_for, p.method_name, p.predicted_pm2_5,
       CASE WHEN p.predicted_pm2_5 > 125.4 THEN 'Very Unhealthy or worse'
            WHEN p.predicted_pm2_5 > 55.4  THEN 'Unhealthy'
            WHEN p.predicted_pm2_5 > 35.4  THEN 'Unhealthy for Sensitive Groups'
            WHEN p.predicted_pm2_5 > 9.0   THEN 'Moderate'
            ELSE                                'Good'
       END AS expected_level
FROM   predictions p
JOIN   districts d ON d.grid_area_id = p.grid_area_id;
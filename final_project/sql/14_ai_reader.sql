-- =====================================================================
-- 14_ai_reader.sql   SAFE TO RE-RUN
-- ASK-YOUR-SYSTEM AI: least-privilege read-only user + curated views
--                     for local LLM (Ollama) text-to-SQL queries.
-- =====================================================================

-- =====================================================================
-- PART A: RUN AS SYSTEM (or SYSDBA) ON XEPDB1
-- =====================================================================

-- BEGIN
--   EXECUTE IMMEDIATE 'DROP USER ai_reader CASCADE';
-- EXCEPTION
--   WHEN OTHERS THEN
--     IF SQLCODE != -1918 THEN RAISE; END IF;
-- END;
-- /

-- CREATE USER ai_reader IDENTIFIED BY "AiRead_28750#"
--   DEFAULT TABLESPACE users
--   TEMPORARY TABLESPACE temp
--   QUOTA 0M ON users;

-- GRANT CREATE SESSION TO ai_reader;
-- GRANT CREATE SYNONYM TO ai_reader;


-- =====================================================================
-- PART B: RUN AS CLIMATE_DEV
-- =====================================================================
CREATE OR REPLACE VIEW v_ai_sites AS
SELECT s.site_code,
       s.site_name,
       coop.cooperative_name AS cooperative_name,
       d.district_name,
       c.crop_name,
       s.latitude,
       s.longitude
FROM   sites s
JOIN   cooperatives coop ON coop.cooperative_id = s.cooperative_id
JOIN   districts    d    ON d.district_id       = coop.district_id
JOIN   crops        c    ON c.crop_id           = s.crop_id;

CREATE OR REPLACE VIEW v_ai_weather_recent AS
SELECT s.site_code,
       s.site_name,
       c.crop_name,
       w.weather_date,
       w.temp_max,
       w.temp_min,
       w.rain_mm,
       w.et0_mm
FROM   weather_daily w
JOIN   sites s ON s.site_id = w.site_id
JOIN   crops c ON c.crop_id = s.crop_id
WHERE  w.weather_date >= DATE '2025-01-01';

CREATE OR REPLACE VIEW v_ai_alerts AS
SELECT a.alert_id,
       s.site_code,
       s.site_name,
       c.crop_name,
       a.alert_source,
       a.severity,
       a.status,
       a.reading_value,
       a.detail,
       a.created_at
FROM   alerts a
JOIN   sites s ON s.site_id = a.site_id
JOIN   crops c ON c.crop_id = s.crop_id;

CREATE OR REPLACE VIEW v_ai_advisories AS
SELECT adv.advisory_id,
       s.site_code,
       s.site_name,
       c.crop_name,
       adv.status,
       adv.message_text,
       adv.approved_at
FROM   advisories adv
JOIN   alerts a ON a.alert_id = adv.alert_id
JOIN   sites  s ON s.site_id  = a.site_id
JOIN   crops  c ON c.crop_id  = s.crop_id
WHERE  adv.status = 'PUBLISHED';

CREATE OR REPLACE VIEW v_ai_forecasts AS
SELECT site_code,
       target_date,
       variable,
       method,
       predicted_value,
       best_method
FROM   v_forecast_next_week;

GRANT SELECT ON v_ai_sites                   TO ai_reader;
GRANT SELECT ON v_ai_weather_recent          TO ai_reader;
GRANT SELECT ON v_ai_alerts                  TO ai_reader;
GRANT SELECT ON v_ai_advisories              TO ai_reader;
GRANT SELECT ON v_ai_forecasts               TO ai_reader;
GRANT SELECT ON v_site_year_summary          TO ai_reader;
GRANT SELECT ON v_heat_days_by_site_year     TO ai_reader;
GRANT SELECT ON v_heavy_rain_days_by_site_year TO ai_reader;
GRANT SELECT ON v_monthly_rain_by_crop       TO ai_reader;
GRANT SELECT ON v_best_method                TO ai_reader;

-- =====================================================================
-- PART C: RUN AS AI_READER
-- =====================================================================

-- CREATE OR REPLACE SYNONYM ai_sites           FOR climate_dev.v_ai_sites;
-- CREATE OR REPLACE SYNONYM ai_weather_recent  FOR climate_dev.v_ai_weather_recent;
-- CREATE OR REPLACE SYNONYM ai_alerts          FOR climate_dev.v_ai_alerts;
-- CREATE OR REPLACE SYNONYM ai_advisories      FOR climate_dev.v_ai_advisories;
-- CREATE OR REPLACE SYNONYM ai_forecasts       FOR climate_dev.v_ai_forecasts;
-- CREATE OR REPLACE SYNONYM ai_annual_summary  FOR climate_dev.v_site_year_summary;
-- CREATE OR REPLACE SYNONYM ai_heat_days       FOR climate_dev.v_heat_days_by_site_year;
-- CREATE OR REPLACE SYNONYM ai_heavy_rain_days FOR climate_dev.v_heavy_rain_days_by_site_year;
-- CREATE OR REPLACE SYNONYM ai_monthly_rain    FOR climate_dev.v_monthly_rain_by_crop;
-- CREATE OR REPLACE SYNONYM ai_best_method     FOR climate_dev.v_best_method;

-- -- Verify access (expect 20 rows)
-- SELECT COUNT(*) AS total_sites FROM ai_sites;

-- -- Verify security blocks (MUST FAIL with ORA-00942 / ORA-01031)
-- SELECT * FROM climate_dev.app_users;
-- DELETE FROM ai_alerts;

-- -- Expected: ORA-00942: table or view does not exist
-- SELECT * FROM climate_dev.app_users;
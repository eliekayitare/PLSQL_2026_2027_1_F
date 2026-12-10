-- =====================================================
-- FILE   : 08_views_and_ai.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: Read-only analytical views (WITH READ ONLY) used by
--          Streamlit charts and Ollama AI ("Ask Your System").
--          AI queries ONLY these views and cannot modify any data.
-- Run as : LECTURER_USER (after 07_carbonwatch_package.sql)
-- =====================================================

-- 1. Validated East Africa emissions view (Rwanda + neighbours)
CREATE OR REPLACE VIEW v_east_africa_emissions AS
SELECT c.iso_code,
       c.country_name,
       d.data_year,
       d.population,
       d.gdp,
       d.co2,
       d.co2_per_capita,
       d.oil_co2,
       d.gas_co2,
       d.cement_co2,
       d.methane,
       d.total_ghg
FROM country_yearly_data d
JOIN countries c ON c.iso_code = d.iso_code
WHERE c.is_east_africa = 'Y'
  AND d.data_status = 'VALID'
WITH READ ONLY;

-- 2. Rwanda historical CO2 trend with year-over-year change
CREATE OR REPLACE VIEW v_rwanda_trend AS
SELECT d.data_year,
       d.population,
       d.gdp,
       d.co2,
       d.co2_per_capita,
       d.oil_co2,
       d.gas_co2,
       d.cement_co2,
       d.methane,
       d.total_ghg,
       ROUND(d.co2 - LAG(d.co2) OVER (ORDER BY d.data_year), 4) AS co2_yoy_change,
       ROUND(
           CASE
               WHEN LAG(d.co2_per_capita) OVER (ORDER BY d.data_year) > 0 THEN
                   ((d.co2_per_capita - LAG(d.co2_per_capita) OVER (ORDER BY d.data_year))
                    / LAG(d.co2_per_capita) OVER (ORDER BY d.data_year)) * 100
               ELSE NULL
           END, 2
       ) AS per_capita_yoy_pct
FROM country_yearly_data d
WHERE d.iso_code = 'RWA'
  AND d.data_status = 'VALID'
WITH READ ONLY;

-- 3. Fuel breakdown (Oil vs Gas vs Cement) for East Africa
CREATE OR REPLACE VIEW v_fuel_breakdown_ea AS
SELECT c.iso_code,
       c.country_name,
       d.data_year,
       NVL(d.oil_co2, 0)    AS oil_co2,
       NVL(d.gas_co2, 0)    AS gas_co2,
       NVL(d.cement_co2, 0) AS cement_co2,
       d.co2                AS total_co2
FROM country_yearly_data d
JOIN countries c ON c.iso_code = d.iso_code
WHERE c.is_east_africa = 'Y'
  AND d.data_status = 'VALID'
WITH READ ONLY;

-- 4. Latest valid year snapshot for all countries
CREATE OR REPLACE VIEW v_countries_latest AS
SELECT c.iso_code,
       c.country_name,
       c.is_east_africa,
       d.data_year,
       d.population,
       d.co2,
       d.co2_per_capita,
       d.oil_co2,
       d.gas_co2,
       d.cement_co2,
       d.total_ghg
FROM country_yearly_data d
JOIN countries c ON c.iso_code = d.iso_code
WHERE d.data_status = 'VALID'
  AND d.data_year = (
      SELECT MAX(d2.data_year)
      FROM country_yearly_data d2
      WHERE d2.iso_code = d.iso_code
        AND d2.data_status = 'VALID'
  )
WITH READ ONLY;

-- 5. Alerts summary view
CREATE OR REPLACE VIEW v_alerts_summary AS
SELECT a.alert_id,
       a.iso_code,
       c.country_name,
       c.is_east_africa,
       a.data_year,
       a.previous_value,
       a.current_value,
       a.change_percent,
       a.limit_used,
       a.created_at
FROM alerts a
JOIN countries c ON c.iso_code = a.iso_code
WITH READ ONLY;

-- 6. Predictions comparison view (LINEAR_TREND vs AVG_GROWTH)
CREATE OR REPLACE VIEW v_predictions_summary AS
SELECT p.prediction_id,
       p.iso_code,
       c.country_name,
       p.target_year,
       p.method_name,
       ROUND(p.predicted_value, 5) AS predicted_value,
       ROUND(p.test_error, 5)      AS test_error,
       p.is_chosen,
       p.created_at
FROM predictions p
JOIN countries c ON c.iso_code = p.iso_code
WITH READ ONLY;

-- 7. Data quality & outlier review summary view
CREATE OR REPLACE VIEW v_data_quality_summary AS
SELECT 'STAGING_RAW' AS category, 'ALL' AS reason_or_status, COUNT(*) AS row_count FROM stg_owid_co2
UNION ALL
SELECT 'CLEAN_COUNTRIES', data_status, COUNT(*) FROM country_yearly_data GROUP BY data_status
UNION ALL
SELECT 'CLEAN_REGIONS', 'VALID', COUNT(*) FROM region_yearly_data
UNION ALL
SELECT 'REJECTED_ROWS', reason_code, COUNT(*) FROM rejected_rows GROUP BY reason_code
UNION ALL
SELECT 'OUTLIER_FLAGS', review_status, COUNT(*) FROM outlier_flags GROUP BY review_status
WITH READ ONLY;

-- 8. Regional comparison view (continents & world aggregates)
CREATE OR REPLACE VIEW v_regional_comparison AS
SELECT r.region_id,
       r.region_name,
       ryd.data_year,
       ryd.population,
       ryd.co2,
       ryd.co2_per_capita,
       ryd.oil_co2,
       ryd.gas_co2,
       ryd.cement_co2,
       ryd.total_ghg
FROM region_yearly_data ryd
JOIN regions r ON r.region_id = ryd.region_id
WITH READ ONLY;

-- Populate initial 2-method predictions for Rwanda and 4 neighbours
SET SERVEROUTPUT ON;
EXEC pkg_carbonwatch.run_predictions('ANALYST_RWA');

SELECT country_name, target_year, method_name, predicted_value, test_error, is_chosen
FROM v_predictions_summary
ORDER BY country_name, is_chosen DESC;

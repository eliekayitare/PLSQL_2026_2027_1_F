-- =====================================================================
-- 12_analytics.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Views that ANSWER THE PROPOSAL QUESTIONS and feed the charts.
--   Q1  Which sites had the most heat-stress days last year?      v_heat_days_by_site_year
--   Q2  Which cooperatives currently have open Critical alerts?   v_open_critical_alerts
--   Q3  How does monthly rainfall differ between coffee and tea?  v_monthly_rain_by_crop
--   Q4  Which sites are predicted to exceed rainfall limits?      (added with the prediction step)
--   Q5  How quickly do cooperatives respond to alerts?            v_alert_response
-- Extra views for charts and findings: v_heavy_rain_days_by_site_year, v_site_year_summary.
-- A "heat-stress day" = max temperature above the crop's WATCH limit (so changing a threshold
-- changes the answer). History used for analysis = the complete years 2020 to 2025.
-- Needs: the load (05) and thresholds (06).
-- =====================================================================

CREATE OR REPLACE VIEW v_heat_days_by_site_year AS
SELECT s.site_code, d.district_name, cr.crop_name,
       EXTRACT(YEAR FROM w.weather_date) AS yr,
       SUM(CASE WHEN w.temp_max > t.limit_value THEN 1 ELSE 0 END) AS heat_stress_days,
       COUNT(w.temp_max) AS days_measured
FROM   weather_daily w
JOIN   sites s          ON s.site_id = w.site_id
JOIN   cooperatives co  ON co.cooperative_id = s.cooperative_id
JOIN   districts d      ON d.district_id = co.district_id
JOIN   crops cr         ON cr.crop_id = s.crop_id
JOIN   crop_thresholds t ON t.crop_id = s.crop_id AND t.variable = 'TEMP_MAX' AND t.severity = 'WATCH'
GROUP  BY s.site_code, d.district_name, cr.crop_name, EXTRACT(YEAR FROM w.weather_date);

CREATE OR REPLACE VIEW v_heavy_rain_days_by_site_year AS
SELECT s.site_code, d.district_name, cr.crop_name,
       EXTRACT(YEAR FROM w.weather_date) AS yr,
       SUM(CASE WHEN w.rain_mm > t.limit_value THEN 1 ELSE 0 END) AS heavy_rain_days,
       COUNT(w.rain_mm) AS days_measured
FROM   weather_daily w
JOIN   sites s          ON s.site_id = w.site_id
JOIN   cooperatives co  ON co.cooperative_id = s.cooperative_id
JOIN   districts d      ON d.district_id = co.district_id
JOIN   crops cr         ON cr.crop_id = s.crop_id
JOIN   crop_thresholds t ON t.crop_id = s.crop_id AND t.variable = 'RAIN_MM' AND t.severity = 'WATCH'
GROUP  BY s.site_code, d.district_name, cr.crop_name, EXTRACT(YEAR FROM w.weather_date);

CREATE OR REPLACE VIEW v_open_critical_alerts AS
SELECT a.alert_id, co.cooperative_name, d.district_name, s.site_code,
       a.detail, a.status, a.created_at
FROM   alerts a
JOIN   sites s         ON s.site_id = a.site_id
JOIN   cooperatives co ON co.cooperative_id = s.cooperative_id
JOIN   districts d     ON d.district_id = co.district_id
WHERE  a.severity = 'CRITICAL' AND a.status <> 'RESOLVED';

CREATE OR REPLACE VIEW v_monthly_rain_by_crop AS
SELECT crop_name, month_no, ROUND(AVG(site_month_total), 1) AS avg_monthly_rain_mm
FROM  (SELECT cr.crop_name, s.site_id,
              EXTRACT(YEAR FROM w.weather_date)  AS yr,
              EXTRACT(MONTH FROM w.weather_date) AS month_no,
              SUM(w.rain_mm) AS site_month_total
       FROM   weather_daily w
       JOIN   sites s  ON s.site_id = w.site_id
       JOIN   crops cr ON cr.crop_id = s.crop_id
       WHERE  w.weather_date BETWEEN DATE '2020-01-01' AND DATE '2025-12-31'
       GROUP  BY cr.crop_name, s.site_id, EXTRACT(YEAR FROM w.weather_date), EXTRACT(MONTH FROM w.weather_date))
GROUP  BY crop_name, month_no;

CREATE OR REPLACE VIEW v_alert_response AS
SELECT co.cooperative_name,
       COUNT(*) AS alerts_total,
       SUM(CASE WHEN a.acknowledged_at IS NOT NULL THEN 1 ELSE 0 END) AS alerts_acknowledged,
       ROUND(AVG((CAST(a.acknowledged_at AS DATE) - CAST(a.created_at AS DATE)) * 24), 2) AS avg_hours_to_acknowledge,
       ROUND(AVG((CAST(a.resolved_at AS DATE) - CAST(a.created_at AS DATE)) * 24), 2)     AS avg_hours_to_resolve
FROM   alerts a
JOIN   sites s         ON s.site_id = a.site_id
JOIN   cooperatives co ON co.cooperative_id = s.cooperative_id
GROUP  BY co.cooperative_name;

CREATE OR REPLACE VIEW v_site_year_summary AS
SELECT s.site_code, d.district_name, cr.crop_name,
       EXTRACT(YEAR FROM w.weather_date) AS yr,
       ROUND(AVG(w.temp_max), 1) AS avg_temp_max,
       ROUND(AVG(w.temp_min), 1) AS avg_temp_min,
       ROUND(SUM(w.rain_mm), 0)  AS total_rain_mm,
       COUNT(*) AS days_recorded
FROM   weather_daily w
JOIN   sites s         ON s.site_id = w.site_id
JOIN   cooperatives co ON co.cooperative_id = s.cooperative_id
JOIN   districts d     ON d.district_id = co.district_id
JOIN   crops cr        ON cr.crop_id = s.crop_id
WHERE  w.weather_date <= DATE '2025-12-31'
GROUP  BY s.site_code, d.district_name, cr.crop_name, EXTRACT(YEAR FROM w.weather_date);

-- CHECK 1: compile errors. EMPTY = good.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;

-- Q1: the 5 sites with the most heat-stress days in 2025. (Some sites may show 0: tell me what you see.)
SELECT site_code, district_name, crop_name, heat_stress_days
FROM   v_heat_days_by_site_year WHERE yr = 2025
ORDER  BY heat_stress_days DESC, site_code FETCH FIRST 5 ROWS ONLY;

-- Q3: average monthly rainfall for coffee and tea sites. Expect 24 rows (12 months x 2 crops).
SELECT month_no, crop_name, avg_monthly_rain_mm FROM v_monthly_rain_by_crop ORDER BY month_no, crop_name;

-- Q2 and Q5 depend on the alerts created in the demos (they may be empty until you run them).
SELECT * FROM v_open_critical_alerts;
SELECT * FROM v_alert_response;

-- Chart data: 20 sites x 6 years = 120 rows.
SELECT COUNT(*) AS site_year_rows FROM v_site_year_summary;

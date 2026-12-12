-- =========================================================
-- 12_views.sql : views that answer the proposal questions
-- Run as AIRQ. Requires: GRANT CREATE VIEW TO airq;
-- These views are also the only source the AI feature may read.
-- =========================================================

-- Base view: every real reading with district and province names
-- (source = 'CAMS' keeps manual demo readings out of the analysis)
CREATE OR REPLACE VIEW v_district_readings AS
SELECT d.district_name, p.province_name, r.reading_time,
       r.pm2_5, r.pm10, r.co, r.no2, r.so2, r.o3, r.dust, r.uv_index,
       r.us_aqi, c.category_name
FROM   air_readings r
JOIN   districts d ON d.grid_area_id = r.grid_area_id
JOIN   provinces p ON p.province_id = d.province_id
LEFT JOIN aqi_categories c ON c.category_id = r.category_id
WHERE  r.source = 'CAMS';

-- Q1: Unhealthy hours (AQI > 150) per district, last 12 months of data
CREATE OR REPLACE VIEW v_q1_unhealthy_hours AS
SELECT district_name, province_name,
       COUNT(CASE WHEN us_aqi > 150 THEN 1 END) AS unhealthy_hours,
       COUNT(CASE WHEN us_aqi > 100 THEN 1 END) AS sensitive_or_worse_hours,
       COUNT(*)                                 AS total_hours
FROM   v_district_readings
WHERE  reading_time > (SELECT ADD_MONTHS(MAX(reading_time), -12)
                       FROM air_readings WHERE source = 'CAMS')
GROUP  BY district_name, province_name;

-- Q2: Average PM2.5 by hour of day, per district
CREATE OR REPLACE VIEW v_q2_hourly_pm25 AS
SELECT district_name,
       TO_NUMBER(TO_CHAR(reading_time, 'HH24')) AS hour_of_day,
       ROUND(AVG(pm2_5), 1)                     AS avg_pm2_5
FROM   v_district_readings
GROUP  BY district_name, TO_NUMBER(TO_CHAR(reading_time, 'HH24'));

-- Q3: Average PM2.5 by month and season, per district
CREATE OR REPLACE VIEW v_q3_monthly_pm25 AS
SELECT district_name, month_num,
       TO_CHAR(TO_DATE(month_num, 'MM'), 'Mon') AS month_name,
       CASE WHEN month_num IN (6, 7, 8)   THEN 'Long dry (Jun-Aug)'
            WHEN month_num IN (12, 1, 2)  THEN 'Short dry (Dec-Feb)'
            WHEN month_num IN (3, 4, 5)   THEN 'Long rains (Mar-May)'
            ELSE                               'Short rains (Sep-Nov)'
       END                                      AS season,
       avg_pm2_5
FROM  (SELECT district_name,
              EXTRACT(MONTH FROM reading_time) AS month_num,
              ROUND(AVG(pm2_5), 1)             AS avg_pm2_5
       FROM   v_district_readings
       GROUP  BY district_name, EXTRACT(MONTH FROM reading_time));

-- Q4: Days per year above the WHO daily PM2.5 guideline (15 ug/m3)
CREATE OR REPLACE VIEW v_q4_who_exceedance AS
WITH daily AS (
  SELECT district_name, TRUNC(reading_time) AS day, AVG(pm2_5) AS daily_pm2_5
  FROM   v_district_readings
  GROUP  BY district_name, TRUNC(reading_time)
)
SELECT district_name,
       EXTRACT(YEAR FROM day)                         AS year,
       COUNT(CASE WHEN daily_pm2_5 > 15 THEN 1 END)   AS days_over_who,
       COUNT(*)                                       AS days_measured,
       ROUND(100 * COUNT(CASE WHEN daily_pm2_5 > 15 THEN 1 END) / COUNT(*), 1) AS pct_days_over
FROM   daily
GROUP  BY district_name, EXTRACT(YEAR FROM day);

-- Q5: Yearly trend per district
CREATE OR REPLACE VIEW v_q5_yearly_trend AS
SELECT district_name,
       EXTRACT(YEAR FROM reading_time) AS year,
       ROUND(AVG(pm2_5), 2)            AS avg_pm2_5,
       ROUND(AVG(us_aqi), 1)           AS avg_aqi,
       COUNT(*)                        AS hours
FROM   v_district_readings
GROUP  BY district_name, EXTRACT(YEAR FROM reading_time);

-- Q6 (prediction) is added in Step 9c, once forecasts exist.






-- Daily average PM2.5 per district (input for the prediction)
CREATE OR REPLACE VIEW v_daily_pm25 AS
SELECT d.district_name, g.grid_area_id, g.grid_code,
       TO_CHAR(TRUNC(r.reading_time), 'YYYY-MM-DD') AS day,
       ROUND(AVG(r.pm2_5), 2)                       AS avg_pm2_5
FROM   air_readings r
JOIN   grid_areas g ON g.grid_area_id = r.grid_area_id
JOIN   districts d  ON d.grid_area_id = g.grid_area_id
WHERE  r.source = 'CAMS'
GROUP  BY d.district_name, g.grid_area_id, g.grid_code, TRUNC(r.reading_time);
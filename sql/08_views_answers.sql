-- 08_views_answers.sql
-- Reporting views and proposal question answers
-- Student: Mpole Qketzia (29027)
-- These views are also the ONLY data source the AI feature is allowed to query.

CREATE OR REPLACE VIEW vw_household_access AS
SELECT
  h.household_id, h.cluster_no, h.hh_no, h.period_id,
  p.survey_year, p.survey_round,
  s.state_id, s.state_name, z.zone_name,
  a.area_name,
  h.wealth_quintile, h.wealth_score, h.hh_size,
  h.head_sex, h.head_age, h.head_edu_code,
  sv.water_source_code, sv.toilet_code, sv.electricity_code, sv.cooking_code, sv.handwash_code, sv.soap_observed,
  es.water_improved, es.sanitation_improved, es.electricity_access, es.clean_cooking, es.handwash_basic,
  es.service_access_score, es.score_status, es.computed_at
FROM households h
JOIN ref_states s ON s.state_id = h.state_id
JOIN ref_zones z ON z.zone_id = s.zone_id
JOIN ref_areas a ON a.area_id = h.area_id
JOIN ref_survey_periods p ON p.period_id = h.period_id
JOIN household_services sv ON sv.household_id = h.household_id
LEFT JOIN equity_scores es ON es.household_id = h.household_id AND es.period_id = h.period_id;

-- Q1: % households with access to key services by region and urban/rural
CREATE OR REPLACE VIEW vw_q1_access_by_state_area AS
SELECT
  state_name, zone_name, area_name,
  COUNT(*) AS households,
  ROUND(AVG(CASE WHEN water_improved='Y' THEN 1 ELSE 0 END)*100,2) AS pct_improved_water,
  ROUND(AVG(CASE WHEN sanitation_improved='Y' THEN 1 ELSE 0 END)*100,2) AS pct_improved_sanitation,
  ROUND(AVG(CASE WHEN electricity_access='Y' THEN 1 ELSE 0 END)*100,2) AS pct_electricity,
  ROUND(AVG(CASE WHEN clean_cooking='Y' THEN 1 ELSE 0 END)*100,2) AS pct_clean_cooking,
  ROUND(AVG(CASE WHEN handwash_basic='Y' THEN 1 ELSE 0 END)*100,2) AS pct_basic_handwash
FROM vw_household_access
WHERE score_status = 'COMPUTED'
GROUP BY state_name, zone_name, area_name;

-- Q2: equity gaps by urban/rural and wealth quintile
CREATE OR REPLACE VIEW vw_q2_equity_gaps AS
SELECT
  area_name,
  wealth_quintile,
  COUNT(*) AS households,
  ROUND(AVG(service_access_score),2) AS avg_access_score,
  ROUND(AVG(CASE WHEN water_improved='Y' THEN 1 ELSE 0 END)*100,2) AS pct_improved_water,
  ROUND(AVG(CASE WHEN sanitation_improved='Y' THEN 1 ELSE 0 END)*100,2) AS pct_improved_sanitation,
  ROUND(AVG(CASE WHEN electricity_access='Y' THEN 1 ELSE 0 END)*100,2) AS pct_electricity
FROM vw_household_access
WHERE score_status='COMPUTED' AND wealth_quintile IS NOT NULL
GROUP BY area_name, wealth_quintile;

-- Q3: indicators across regions vs thresholds
CREATE OR REPLACE VIEW vw_q3_region_thresholds AS
SELECT
  state_name, zone_name,
  COUNT(*) AS households,
  ROUND(AVG(CASE WHEN water_improved='Y' THEN 1 ELSE 0 END)*100,2) AS pct_improved_water,
  ROUND(AVG(CASE WHEN sanitation_improved='Y' THEN 1 ELSE 0 END)*100,2) AS pct_improved_sanitation,
  ROUND(AVG(CASE WHEN electricity_access='Y' THEN 1 ELSE 0 END)*100,2) AS pct_electricity,
  ROUND(AVG(CASE WHEN clean_cooking='Y' THEN 1 ELSE 0 END)*100,2) AS pct_clean_cooking,
  CASE WHEN AVG(CASE WHEN water_improved='Y' THEN 1 ELSE 0 END)*100 < 60 THEN 'BELOW' ELSE 'OK' END AS water_flag,
  CASE WHEN AVG(CASE WHEN sanitation_improved='Y' THEN 1 ELSE 0 END)*100 < 50 THEN 'BELOW' ELSE 'OK' END AS sanitation_flag,
  CASE WHEN AVG(CASE WHEN electricity_access='Y' THEN 1 ELSE 0 END)*100 < 55 THEN 'BELOW' ELSE 'OK' END AS electricity_flag,
  CASE WHEN AVG(CASE WHEN clean_cooking='Y' THEN 1 ELSE 0 END)*100 < 30 THEN 'BELOW' ELSE 'OK' END AS cooking_flag
FROM vw_household_access
WHERE score_status='COMPUTED'
GROUP BY state_name, zone_name;

-- Q4: composite score/ranking per region/period and drivers
CREATE OR REPLACE VIEW vw_q4_region_ranking AS
SELECT
  period_id, survey_year, state_name, zone_name,
  COUNT(*) AS households,
  ROUND(AVG(service_access_score),2) AS avg_access_score,
  RANK() OVER (PARTITION BY period_id ORDER BY AVG(service_access_score) DESC) AS score_rank,
  ROUND(AVG(CASE WHEN water_improved='Y' THEN 1 ELSE 0 END)*100,2) AS pct_improved_water,
  ROUND(AVG(CASE WHEN sanitation_improved='Y' THEN 1 ELSE 0 END)*100,2) AS pct_improved_sanitation,
  ROUND(AVG(CASE WHEN electricity_access='Y' THEN 1 ELSE 0 END)*100,2) AS pct_electricity,
  ROUND(AVG(CASE WHEN clean_cooking='Y' THEN 1 ELSE 0 END)*100,2) AS pct_clean_cooking,
  ROUND(AVG(CASE WHEN handwash_basic='Y' THEN 1 ELSE 0 END)*100,2) AS pct_basic_handwash
FROM vw_household_access
WHERE score_status='COMPUTED'
GROUP BY period_id, survey_year, state_name, zone_name;

-- Q5: load/correction/rejection summary
CREATE OR REPLACE VIEW vw_q5_load_summary AS
SELECT
  l.batch_id, l.source_file, l.status, l.run_by,
  l.started_at, l.ended_at, l.total_rows, l.loaded_rows, l.rejected_rows,
  ROUND(CASE WHEN l.total_rows=0 THEN 0 ELSE (l.rejected_rows/l.total_rows)*100 END,2) AS rejection_pct
FROM load_log l;

CREATE OR REPLACE VIEW vw_q5_rejection_reasons AS
SELECT batch_id, reject_reason, COUNT(*) AS reject_count
FROM rejected_rows
GROUP BY batch_id, reject_reason
ORDER BY batch_id, reject_count DESC;

-- AI-safe views (read-only layer; AI must only query these)
CREATE OR REPLACE VIEW vw_ai_region_summary AS
SELECT state_name, zone_name, households, avg_access_score, score_rank,
       pct_improved_water, pct_improved_sanitation, pct_electricity, pct_clean_cooking, pct_basic_handwash
FROM vw_q4_region_ranking;

CREATE OR REPLACE VIEW vw_ai_equity_gaps AS
SELECT area_name, wealth_quintile, households, avg_access_score, pct_improved_water, pct_improved_sanitation, pct_electricity
FROM vw_q2_equity_gaps;

CREATE OR REPLACE VIEW vw_ai_load_quality AS
SELECT batch_id, source_file, status, total_rows, loaded_rows, rejected_rows, rejection_pct
FROM vw_q5_load_summary;

CREATE OR REPLACE VIEW vw_ai_alerts AS
SELECT alert_id, alert_type, scope_level, scope_id, metric_name, metric_value, threshold_value, alert_message, created_at
FROM alerts;

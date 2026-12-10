-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/03_views.sql
-- Purpose: Read-only analytical views used by the PL/SQL interface, the
--          Python charts and the "Ask Your System" AI layer.
--          The AI layer is only allowed to SELECT from these views.
-- ============================================================================

SET DEFINE OFF

-- ---------------------------------------------------------------------------
-- 1. ZONE x PERIOD LOSS FACT VIEW
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_zone_period_loss AS
SELECT z.zone_code,
       z.zone_name,
       z.tariff_category,
       z.use_category,
       z.loss_threshold_pct,
       p.period_code,
       p.period_year,
       p.period_month,
       p.period_start_date,
       w.record_id,
       w.billed_vol,
       w.supplied_vol,
       w.loss_vol,
       w.loss_pct,
       w.drop_pct,
       w.meters_observed,
       w.meters_missing,
       w.meters_zero,
       CASE WHEN w.loss_pct > z.loss_threshold_pct THEN 'EXCEEDED' ELSE 'WITHIN_LIMIT' END AS threshold_status,
       (SELECT COUNT(*)
          FROM leak_alerts a
         WHERE a.record_id = w.record_id
           AND a.alert_status IN ('OPEN','IN_PROGRESS')) AS active_alert_count
FROM water_records w
JOIN water_zones z       ON z.zone_id  = w.zone_id
JOIN reporting_periods p ON p.period_id = w.period_id;

-- ---------------------------------------------------------------------------
-- 2. ZONE KEY PERFORMANCE INDICATORS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_zone_kpis AS
SELECT z.zone_id,
       z.zone_code,
       z.zone_name,
       z.tariff_category,
       z.use_category,
       z.loss_threshold_pct,
       COUNT(*)                                        AS periods_observed,
       ROUND(AVG(w.loss_pct), 2)                       AS avg_loss_pct,
       ROUND(MAX(w.loss_pct), 2)                       AS max_loss_pct,
       ROUND(SUM(w.billed_vol), 2)                     AS total_billed_m3,
       ROUND(SUM(w.supplied_vol), 2)                   AS total_supplied_m3,
       ROUND(SUM(w.loss_vol), 2)                       AS total_loss_m3,
       ROUND(AVG(CASE WHEN w.meters_observed > 0
                      THEN w.meters_missing / w.meters_observed * 100 END), 2) AS avg_missing_pct,
       ROUND(AVG(CASE WHEN w.meters_observed > 0
                      THEN w.meters_zero / w.meters_observed * 100 END), 2)    AS avg_zero_pct,
       (SELECT COUNT(*)
          FROM leak_alerts a
         WHERE a.zone_id = z.zone_id
           AND a.alert_status IN ('OPEN','IN_PROGRESS')) AS active_alert_count
FROM water_records w
JOIN water_zones z ON z.zone_id = w.zone_id
GROUP BY z.zone_id, z.zone_code, z.zone_name, z.tariff_category,
         z.use_category, z.loss_threshold_pct;

-- ---------------------------------------------------------------------------
-- 3. ACTIVE ALERTS WITH THE LATEST INSPECTION
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_active_alerts AS
SELECT a.alert_id,
       z.zone_code,
       z.zone_name,
       p.period_code,
       a.alert_type,
       a.severity,
       a.metric_value,
       a.threshold_value,
       a.alert_message,
       a.alert_status,
       a.created_at,
       ROUND(CAST(SYSTIMESTAMP AS DATE) - CAST(a.created_at AS DATE), 1) AS age_days,
       i.inspection_id,
       i.status          AS inspection_status,
       u.full_name       AS assigned_officer,
       i.findings,
       i.action_taken
FROM leak_alerts a
JOIN water_zones z       ON z.zone_id  = a.zone_id
JOIN reporting_periods p ON p.period_id = a.period_id
LEFT JOIN (
    SELECT x.*
    FROM (SELECT fi.*,
                 ROW_NUMBER() OVER (PARTITION BY fi.alert_id ORDER BY fi.inspection_id DESC) AS rn
          FROM field_inspections fi) x
    WHERE x.rn = 1
) i ON i.alert_id = a.alert_id
LEFT JOIN sys_users u ON u.user_id = i.officer_user_id
WHERE a.alert_status IN ('OPEN','IN_PROGRESS');

-- ---------------------------------------------------------------------------
-- 4. TWO-MODEL FORECAST COMPARISON
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_forecast_comparison AS
SELECT f.forecast_id,
       z.zone_code,
       z.zone_name,
       z.loss_threshold_pct,
       p.period_code       AS target_period,
       f.method_name,
       f.predicted_loss_pct,
       f.predicted_billed_m3,
       f.mae,
       f.mape,
       f.risk_flag,
       CASE WHEN f.predicted_loss_pct > z.loss_threshold_pct THEN 'ALERT' ELSE 'OK' END AS forecast_status,
       f.created_at
FROM forecast_runs f
JOIN water_zones z       ON z.zone_id  = f.zone_id
JOIN reporting_periods p ON p.period_id = f.target_period_id;

-- ---------------------------------------------------------------------------
-- 5. ETL QUALITY REPORT
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_etl_batch_summary AS
SELECT b.batch_id,
       b.source_name,
       b.status,
       b.rows_read,
       b.rows_loaded,
       b.rows_rejected,
       ROUND(b.rows_loaded / NULLIF(b.rows_read, 0) * 100, 2) AS loaded_pct,
       b.started_at,
       b.finished_at,
       u.username AS run_by
FROM etl_batches b
LEFT JOIN sys_users u ON u.user_id = b.run_by;

CREATE OR REPLACE VIEW vw_rejection_reasons AS
SELECT batch_id,
       reject_code,
       reject_reason,
       COUNT(*) AS rejected_rows
FROM etl_rejected_rows
GROUP BY batch_id, reject_code, reject_reason;

-- ---------------------------------------------------------------------------
-- 6. MONTHLY NETWORK OVERVIEW (for trend charts)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_monthly_overview AS
SELECT p.period_code,
       p.period_year,
       p.period_month,
       ROUND(SUM(w.billed_vol), 2)   AS billed_m3,
       ROUND(SUM(w.supplied_vol), 2) AS supplied_m3,
       ROUND(SUM(w.loss_vol), 2)     AS loss_m3,
       ROUND(CASE WHEN SUM(w.supplied_vol) > 0
                  THEN SUM(w.loss_vol) / SUM(w.supplied_vol) * 100
                  ELSE 0 END, 2)      AS loss_pct,
       SUM(w.meters_observed)         AS meters_observed,
       SUM(w.meters_missing)          AS meters_missing,
       SUM(w.meters_zero)             AS meters_zero
FROM water_records w
JOIN reporting_periods p ON p.period_id = w.period_id
GROUP BY p.period_code, p.period_year, p.period_month;

-- ---------------------------------------------------------------------------
-- 7. ALERT COUNTS FOR DASHBOARDS
-- ---------------------------------------------------------------------------
CREATE OR REPLACE VIEW vw_alert_summary AS
SELECT alert_type,
       severity,
       alert_status,
       COUNT(*) AS alert_count
FROM leak_alerts
GROUP BY alert_type, severity, alert_status;

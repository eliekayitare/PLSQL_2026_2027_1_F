-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/11_verify.sql
-- Purpose: Post-run verification queries for screenshots and the report.
-- ============================================================================

SET DEFINE OFF
SET VERIFY OFF
SET PAGESIZE 300
SET LINESIZE 220
COLUMN batch_id FORMAT A24
COLUMN zone_code FORMAT A32
COLUMN period_code FORMAT A9
COLUMN method_name FORMAT A20
COLUMN reject_code FORMAT A26

PROMPT ================================================================
PROMPT 1. OBJECT INVENTORY (tables, views, packages, triggers)
PROMPT ================================================================
SELECT object_type, COUNT(*) AS object_count
  FROM user_objects
 WHERE object_type IN ('TABLE','VIEW','PACKAGE','PACKAGE BODY','TRIGGER')
 GROUP BY object_type
 ORDER BY object_type;

PROMPT ================================================================
PROMPT 2. INVALID OBJECTS (must be empty)
PROMPT ================================================================
SELECT object_name, object_type, status
  FROM user_objects
 WHERE status <> 'VALID'
 ORDER BY object_type, object_name;

PROMPT ================================================================
PROMPT 3. ROW COUNTS
PROMPT ================================================================
SELECT 'SYS_ROLES'         AS table_name, COUNT(*) AS row_count FROM sys_roles
UNION ALL SELECT 'SYS_USERS',         COUNT(*) FROM sys_users
UNION ALL SELECT 'SYS_PARAMETERS',    COUNT(*) FROM sys_parameters
UNION ALL SELECT 'WATER_ZONES',       COUNT(*) FROM water_zones
UNION ALL SELECT 'REPORTING_PERIODS', COUNT(*) FROM reporting_periods
UNION ALL SELECT 'WATER_RECORDS',     COUNT(*) FROM water_records
UNION ALL SELECT 'LEAK_ALERTS',       COUNT(*) FROM leak_alerts
UNION ALL SELECT 'FIELD_INSPECTIONS', COUNT(*) FROM field_inspections
UNION ALL SELECT 'FORECAST_RUNS',     COUNT(*) FROM forecast_runs
UNION ALL SELECT 'STG_AGUAH_RAW',     COUNT(*) FROM stg_aguah_raw
UNION ALL SELECT 'ETL_REJECTED_ROWS', COUNT(*) FROM etl_rejected_rows
UNION ALL SELECT 'ETL_BATCHES',       COUNT(*) FROM etl_batches
UNION ALL SELECT 'AUDIT_LOG',         COUNT(*) FROM audit_log;

PROMPT ================================================================
PROMPT 4. ETL LOADED vs REJECTED
PROMPT ================================================================
SELECT batch_id, rows_read, rows_loaded, rows_rejected, loaded_pct, status
  FROM vw_etl_batch_summary
 ORDER BY started_at DESC;

SELECT reject_code, rejected_rows, reject_reason
  FROM vw_rejection_reasons
 ORDER BY rejected_rows DESC;

PROMPT ================================================================
PROMPT 5. TOP 10 ZONES BY AVERAGE LOSS %
PROMPT ================================================================
SELECT zone_code, periods_observed, avg_loss_pct, max_loss_pct,
       total_loss_m3, avg_missing_pct, avg_zero_pct, active_alert_count
  FROM vw_zone_kpis
 ORDER BY avg_loss_pct DESC
 FETCH FIRST 10 ROWS ONLY;

PROMPT ================================================================
PROMPT 6. TOP 10 ZONE-PERIOD LOSS VOLUMES
PROMPT ================================================================
SELECT zone_code, period_code, billed_vol, supplied_vol, loss_vol,
       loss_pct, threshold_status
  FROM vw_zone_period_loss
 ORDER BY loss_vol DESC
 FETCH FIRST 10 ROWS ONLY;

PROMPT ================================================================
PROMPT 7. ALERT SUMMARY
PROMPT ================================================================
SELECT alert_type, severity, alert_status, alert_count
  FROM vw_alert_summary
 ORDER BY alert_type, severity, alert_status;

PROMPT ================================================================
PROMPT 8. FORECAST COMPARISON (NEXT PERIOD, BOTH METHODS)
PROMPT ================================================================
SELECT zone_code, method_name, predicted_loss_pct, predicted_billed_m3,
       mae, mape, risk_flag
  FROM vw_forecast_comparison
 WHERE target_period = (SELECT MAX(period_code) FROM reporting_periods)
 ORDER BY predicted_loss_pct DESC, zone_code, method_name
 FETCH FIRST 20 ROWS ONLY;

PROMPT ================================================================
PROMPT 9. IMMUTABLE HISTORY SUMMARY
PROMPT ================================================================
SELECT action_type, COUNT(*) AS events
  FROM audit_log
 GROUP BY action_type
 ORDER BY events DESC;

PROMPT ================================================================
PROMPT 10. DATA QUALITY INDEX
PROMPT ================================================================
SELECT ROUND(SUM(meters_missing) / SUM(meters_observed) * 100, 2) AS missing_pct,
       ROUND(SUM(meters_zero)    / SUM(meters_observed) * 100, 2) AS zero_pct,
       ROUND(SUM(loss_vol)       / SUM(supplied_vol)     * 100, 2) AS overall_loss_pct
  FROM water_records;

EXIT

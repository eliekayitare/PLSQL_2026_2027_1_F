-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/02_seed.sql
-- Purpose: Roles, demo users, configuration parameters and reporting periods.
-- ============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------------
-- 1. ROLES
-- ---------------------------------------------------------------------------
MERGE INTO sys_roles t
USING (SELECT 'ADMIN' AS role_code, 'System Administrator' AS role_name,
              'Manages users, thresholds, ETL runs and forecasting' AS description FROM dual
       UNION ALL
       SELECT 'ANALYST', 'Water Loss Analyst',
              'Reads NRW trends and runs the two forecasting models' FROM dual
       UNION ALL
       SELECT 'FIELD_OFFICER', 'Field Operations Officer',
              'Works on leak alerts and records field inspections' FROM dual) s
ON (t.role_code = s.role_code)
WHEN MATCHED THEN UPDATE SET t.role_name = s.role_name, t.description = s.description
WHEN NOT MATCHED THEN INSERT (role_code, role_name, description)
     VALUES (s.role_code, s.role_name, s.description);

-- ---------------------------------------------------------------------------
-- 2. DEMO USERS (one inactive account to prove the access rule)
-- ---------------------------------------------------------------------------
MERGE INTO sys_users t
USING (
    SELECT 'belyse.admin' AS username, 'Umwali Karima Belyse' AS full_name,
           'ADMIN' AS role_code, 'ACTIVE' AS account_status FROM dual
    UNION ALL SELECT 'analyst.nrw', 'Claudine Uwimana', 'ANALYST', 'ACTIVE' FROM dual
    UNION ALL SELECT 'field.ops1', 'Patrick Nshimiyimana', 'FIELD_OFFICER', 'ACTIVE' FROM dual
    UNION ALL SELECT 'field.ops2', 'Aline Mukamana', 'FIELD_OFFICER', 'ACTIVE' FROM dual
    UNION ALL SELECT 'inactive.user', 'Suspended Account', 'FIELD_OFFICER', 'INACTIVE' FROM dual
) s
ON (t.username = s.username)
WHEN MATCHED THEN UPDATE SET t.full_name = s.full_name, t.account_status = s.account_status
WHEN NOT MATCHED THEN INSERT (username, full_name, role_id, account_status)
     VALUES (s.username, s.full_name,
             (SELECT role_id FROM sys_roles WHERE role_code = s.role_code),
             s.account_status);

-- ---------------------------------------------------------------------------
-- 3. CONFIGURATION PARAMETERS
-- ---------------------------------------------------------------------------
MERGE INTO sys_parameters t
USING (
    SELECT 'HIGH_LOSS_PCT_THRESHOLD' AS param_name, 20 AS param_value, '%' AS unit_label,
           'Default zone loss % above which a HIGH_LOSS alert is created' AS description FROM dual
    UNION ALL SELECT 'SUDDEN_DROP_PCT_THRESHOLD', 25, '%',
           'Period-over-period billed volume drop % that triggers a SUDDEN_DROP alert' FROM dual
    UNION ALL SELECT 'FORECAST_WARN_PCT', 15, '%',
           'Predicted loss % from which a forecast is marked WARNING' FROM dual
    UNION ALL SELECT 'FORECAST_HIGH_RISK_PCT', 20, '%',
           'Predicted loss % from which a forecast is marked HIGH_RISK' FROM dual
    UNION ALL SELECT 'MIN_VALID_YEAR', 2009, 'YEAR',
           'Earliest reporting year accepted from the AguaH dataset' FROM dual
    UNION ALL SELECT 'MAX_VALID_YEAR', 2016, 'YEAR',
           'Latest reporting year accepted (2016 is the forecast target)' FROM dual
    UNION ALL SELECT 'MAX_VALID_READING', 10000, 'm3',
           'Readings above this value are rejected as outliers' FROM dual
) s
ON (t.param_name = s.param_name)
WHEN MATCHED THEN UPDATE SET t.param_value = s.param_value,
                             t.unit_label  = s.unit_label,
                             t.description = s.description,
                             t.updated_at  = SYSTIMESTAMP
WHEN NOT MATCHED THEN INSERT (param_name, param_value, unit_label, description)
     VALUES (s.param_name, s.param_value, s.unit_label, s.description);

-- ---------------------------------------------------------------------------
-- 4. REPORTING PERIODS: 2009-01 ... 2016-01
-- The real AguaH data covers 2009-01..2015-12; 2016-01 is the forecast target.
-- ---------------------------------------------------------------------------
DECLARE
    v_start DATE := DATE '2009-01-01';
BEGIN
    FOR i IN 0 .. 84 LOOP
        v_start := ADD_MONTHS(DATE '2009-01-01', i);

        MERGE INTO reporting_periods t
        USING (SELECT TO_CHAR(v_start, 'YYYY-MM') AS period_code,
                      EXTRACT(YEAR  FROM v_start)   AS period_year,
                      EXTRACT(MONTH FROM v_start)   AS period_month,
                      v_start                       AS period_start_date
               FROM dual) s
        ON (t.period_code = s.period_code)
        WHEN MATCHED THEN UPDATE SET t.period_start_date = s.period_start_date
        WHEN NOT MATCHED THEN INSERT (period_code, period_year, period_month, period_start_date)
             VALUES (s.period_code, s.period_year, s.period_month, s.period_start_date);
    END LOOP;
END;
/

COMMIT;

-- ---------------------------------------------------------------------------
-- 5. SANITY CHECK
-- ---------------------------------------------------------------------------
SELECT 'ROLES' AS entity, COUNT(*) AS rows_created FROM sys_roles
UNION ALL SELECT 'USERS',        COUNT(*) FROM sys_users
UNION ALL SELECT 'PARAMETERS',   COUNT(*) FROM sys_parameters
UNION ALL SELECT 'PERIODS',      COUNT(*) FROM reporting_periods;

SELECT u.username, r.role_code, u.account_status
FROM sys_users u JOIN sys_roles r ON r.role_id = u.role_id
ORDER BY u.user_id;

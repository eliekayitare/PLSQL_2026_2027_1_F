-- =====================================================================
-- 01_create_tables.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR (connected to XEPDB1)
-- Creates the 16 main tables with primary keys, foreign keys and
-- constraints. Staging tables come in the next script.
--
-- Safe to re-run: step 0 drops these tables first if they exist.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Drop existing tables (children first), so the script can be re-run
-- ---------------------------------------------------------------------
DECLARE
  TYPE t_names IS TABLE OF VARCHAR2(30);
  v_tables t_names := t_names(
    'AUDIT_LOG', 'PREDICTIONS', 'ALERTS', 'ALERT_LIMITS',
    'HEALTH_INDICATOR_VALUES', 'CANCER_PROJECTIONS', 'CANCER_STATS',
    'REJECTED_ROWS', 'LOAD_BATCHES', 'APP_USERS', 'ROLES',
    'INDICATORS', 'CANCER_TYPES', 'COUNTRY_ALIASES', 'COUNTRIES',
    'DATA_SOURCES');
BEGIN
  FOR i IN 1 .. v_tables.COUNT LOOP
    BEGIN
      EXECUTE IMMEDIATE 'DROP TABLE ' || v_tables(i) || ' CASCADE CONSTRAINTS PURGE';
    EXCEPTION
      WHEN OTHERS THEN
        IF SQLCODE != -942 THEN RAISE; END IF;   -- -942 = table does not exist
    END;
  END LOOP;
END;
/

-- =====================================================================
-- A. REFERENCE TABLES
-- =====================================================================

-- 1. Where the data comes from
CREATE TABLE data_sources (
  source_code   VARCHAR2(10)   CONSTRAINT pk_data_sources PRIMARY KEY,
  source_name   VARCHAR2(150)  NOT NULL,
  url           VARCHAR2(300)  NOT NULL,
  citation      VARCHAR2(1000),
  CONSTRAINT ck_source_code CHECK (source_code IN ('GBD', 'WB', 'GLOBOCAN'))
);

-- 2. The 54 African countries, keyed on the ISO 3-letter code
CREATE TABLE countries (
  country_code  CHAR(3)        CONSTRAINT pk_countries PRIMARY KEY,
  iso_num       NUMBER(3)      NOT NULL CONSTRAINT uq_countries_iso_num UNIQUE,
  country_name  VARCHAR2(100)  NOT NULL CONSTRAINT uq_countries_name UNIQUE,
  region        VARCHAR2(10)   NOT NULL,
  CONSTRAINT ck_country_code_upper CHECK (country_code = UPPER(country_code)),
  CONSTRAINT ck_country_region CHECK (region IN ('Northern', 'Eastern', 'Western', 'Central', 'Southern'))
);

-- 3. How each source spells each country (used to match names when cleaning)
CREATE TABLE country_aliases (
  alias_id      NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_country_aliases PRIMARY KEY,
  source_code   VARCHAR2(10)   NOT NULL CONSTRAINT fk_alias_source  REFERENCES data_sources (source_code),
  alias_name    VARCHAR2(100)  NOT NULL,
  country_code  CHAR(3)        NOT NULL CONSTRAINT fk_alias_country REFERENCES countries (country_code),
  CONSTRAINT uq_alias UNIQUE (source_code, alias_name)
);

-- 4. The two cancers, with each source's own name/code for them
CREATE TABLE cancer_types (
  cancer_code   VARCHAR2(10)   CONSTRAINT pk_cancer_types PRIMARY KEY,
  cancer_name   VARCHAR2(50)   NOT NULL,
  gbd_name      VARCHAR2(50)   NOT NULL CONSTRAINT uq_cancer_gbd_name UNIQUE,
  globocan_id   NUMBER(3)      NOT NULL CONSTRAINT uq_cancer_globocan_id UNIQUE,
  CONSTRAINT ck_cancer_code CHECK (cancer_code IN ('BREAST', 'CERVIX'))
);

-- 5. World Bank indicators
CREATE TABLE indicators (
  indicator_code VARCHAR2(30)  CONSTRAINT pk_indicators PRIMARY KEY,
  indicator_name VARCHAR2(150) NOT NULL,
  unit           VARCHAR2(50)  NOT NULL
);

-- =====================================================================
-- B. USERS AND SECURITY
-- =====================================================================

-- 6. The three roles
CREATE TABLE roles (
  role_code     VARCHAR2(10)   CONSTRAINT pk_roles PRIMARY KEY,
  role_name     VARCHAR2(50)   NOT NULL,
  description   VARCHAR2(300),
  CONSTRAINT ck_role_code CHECK (role_code IN ('ANALYST', 'OFFICER', 'ADMIN'))
);

-- 7. People who use the system
CREATE TABLE app_users (
  user_id       NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_app_users PRIMARY KEY,
  username      VARCHAR2(30)   NOT NULL CONSTRAINT uq_app_users_username UNIQUE,
  full_name     VARCHAR2(100)  NOT NULL,
  role_code     VARCHAR2(10)   NOT NULL CONSTRAINT fk_user_role    REFERENCES roles (role_code),
  country_code  CHAR(3)                 CONSTRAINT fk_user_country REFERENCES countries (country_code),
  is_active     CHAR(1)        DEFAULT 'Y' NOT NULL,
  created_at    TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_user_active   CHECK (is_active IN ('Y', 'N')),
  CONSTRAINT ck_username_lower CHECK (username = LOWER(username)),
  -- a health officer must belong to a country
  CONSTRAINT ck_officer_country CHECK (role_code <> 'OFFICER' OR country_code IS NOT NULL)
);

-- =====================================================================
-- C. LOADING HISTORY
-- =====================================================================

-- 8. One row per file load
CREATE TABLE load_batches (
  batch_id      NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_load_batches PRIMARY KEY,
  source_code   VARCHAR2(10)   NOT NULL CONSTRAINT fk_batch_source   REFERENCES data_sources (source_code),
  file_name     VARCHAR2(200)  NOT NULL,
  loaded_by     NUMBER         NOT NULL CONSTRAINT fk_batch_loader   REFERENCES app_users (user_id),
  started_at    TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  finished_at   TIMESTAMP,
  rows_read     NUMBER         DEFAULT 0 NOT NULL,
  rows_loaded   NUMBER         DEFAULT 0 NOT NULL,
  rows_rejected NUMBER         DEFAULT 0 NOT NULL,
  status        VARCHAR2(10)   DEFAULT 'RUNNING' NOT NULL,
  approved_by   NUMBER                  CONSTRAINT fk_batch_approver REFERENCES app_users (user_id),
  approved_at   TIMESTAMP,
  CONSTRAINT ck_batch_status CHECK (status IN ('RUNNING', 'LOADED', 'FAILED', 'APPROVED')),
  CONSTRAINT ck_batch_counts CHECK (rows_read >= 0 AND rows_loaded >= 0 AND rows_rejected >= 0),
  -- an approved batch must say who approved it and when
  CONSTRAINT ck_batch_approval CHECK (status <> 'APPROVED' OR (approved_by IS NOT NULL AND approved_at IS NOT NULL))
);

-- 9. Bad rows are never lost: kept here with the reason
CREATE TABLE rejected_rows (
  reject_id     NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_rejected_rows PRIMARY KEY,
  batch_id      NUMBER         NOT NULL CONSTRAINT fk_reject_batch REFERENCES load_batches (batch_id),
  source_row_no NUMBER,
  raw_data      VARCHAR2(4000) NOT NULL,
  reason        VARCHAR2(400)  NOT NULL,
  rejected_at   TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL
);

-- =====================================================================
-- D. MAIN DATA
-- =====================================================================

-- 10. GBD: deaths and new cases among women, by country, cancer and year
CREATE TABLE cancer_stats (
  stat_id        NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_cancer_stats PRIMARY KEY,
  country_code   CHAR(3)       NOT NULL CONSTRAINT fk_stat_country REFERENCES countries (country_code),
  cancer_code    VARCHAR2(10)  NOT NULL CONSTRAINT fk_stat_cancer  REFERENCES cancer_types (cancer_code),
  stat_year      NUMBER(4)     NOT NULL,
  deaths_num     NUMBER(12,2),            -- number of deaths
  deaths_rate    NUMBER(10,4),            -- deaths per 100,000 women (all ages)
  deaths_asr     NUMBER(10,4),            -- age-standardised death rate
  incidence_num  NUMBER(12,2),            -- number of new cases
  incidence_rate NUMBER(10,4),
  incidence_asr  NUMBER(10,4),
  mir_pct        NUMBER(6,2),             -- deaths / cases x 100, filled by a trigger
  batch_id       NUMBER        NOT NULL CONSTRAINT fk_stat_batch   REFERENCES load_batches (batch_id),
  CONSTRAINT uq_cancer_stats UNIQUE (country_code, cancer_code, stat_year),
  CONSTRAINT ck_stat_year CHECK (stat_year BETWEEN 1990 AND 2100),
  CONSTRAINT ck_stat_non_negative CHECK (
        NVL(deaths_num, 0) >= 0 AND NVL(deaths_rate, 0) >= 0 AND NVL(deaths_asr, 0) >= 0
    AND NVL(incidence_num, 0) >= 0 AND NVL(incidence_rate, 0) >= 0 AND NVL(incidence_asr, 0) >= 0)
);

-- 11. GLOBOCAN: 2024 figure and projections to 2070
CREATE TABLE cancer_projections (
  projection_id   NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_cancer_projections PRIMARY KEY,
  country_code    CHAR(3)      NOT NULL CONSTRAINT fk_proj_country REFERENCES countries (country_code),
  cancer_code     VARCHAR2(10) NOT NULL CONSTRAINT fk_proj_cancer  REFERENCES cancer_types (cancer_code),
  measure         VARCHAR2(10) NOT NULL,
  base_year       NUMBER(4)    DEFAULT 2024 NOT NULL,
  base_value      NUMBER(12)   NOT NULL,
  proj_year       NUMBER(4)    NOT NULL,
  predicted_value NUMBER(12)   NOT NULL,
  batch_id        NUMBER       NOT NULL CONSTRAINT fk_proj_batch   REFERENCES load_batches (batch_id),
  CONSTRAINT uq_cancer_projections UNIQUE (country_code, cancer_code, measure, proj_year),
  CONSTRAINT ck_proj_measure CHECK (measure IN ('INCIDENCE', 'MORTALITY')),
  CONSTRAINT ck_proj_years   CHECK (proj_year >= base_year AND proj_year <= 2100),
  CONSTRAINT ck_proj_values  CHECK (base_value >= 0 AND predicted_value >= 0)
);

-- 12. World Bank: one value per country, indicator and year
CREATE TABLE health_indicator_values (
  value_id        NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_health_indicator_values PRIMARY KEY,
  country_code    CHAR(3)      NOT NULL CONSTRAINT fk_hiv_country   REFERENCES countries (country_code),
  indicator_code  VARCHAR2(30) NOT NULL CONSTRAINT fk_hiv_indicator REFERENCES indicators (indicator_code),
  value_year      NUMBER(4)    NOT NULL,
  indicator_value NUMBER(18,4) NOT NULL,
  batch_id        NUMBER       NOT NULL CONSTRAINT fk_hiv_batch     REFERENCES load_batches (batch_id),
  CONSTRAINT uq_health_indicator_values UNIQUE (country_code, indicator_code, value_year),
  CONSTRAINT ck_hiv_year  CHECK (value_year BETWEEN 1960 AND 2100),
  CONSTRAINT ck_hiv_value CHECK (indicator_value >= 0)
);

-- =====================================================================
-- E. RULES, ALERTS AND PREDICTIONS
-- =====================================================================

-- 13. MIR alert limit for each cancer type, set by an analyst
CREATE TABLE alert_limits (
  cancer_code   VARCHAR2(10)  CONSTRAINT pk_alert_limits PRIMARY KEY
                              CONSTRAINT fk_limit_cancer REFERENCES cancer_types (cancer_code),
  mir_limit_pct NUMBER(5,2)   NOT NULL,
  set_by        NUMBER        NOT NULL CONSTRAINT fk_limit_user REFERENCES app_users (user_id),
  set_at        TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_mir_limit CHECK (mir_limit_pct BETWEEN 1 AND 100)
);

-- 14. Alerts, created automatically when MIR is above the limit
CREATE TABLE alerts (
  alert_id      NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_alerts PRIMARY KEY,
  country_code  CHAR(3)       NOT NULL CONSTRAINT fk_alert_country REFERENCES countries (country_code),
  cancer_code   VARCHAR2(10)  NOT NULL CONSTRAINT fk_alert_cancer  REFERENCES cancer_types (cancer_code),
  stat_year     NUMBER(4)     NOT NULL,
  mir_pct       NUMBER(6,2)   NOT NULL,
  mir_limit_pct NUMBER(5,2)   NOT NULL,
  status        VARCHAR2(12)  DEFAULT 'OPEN' NOT NULL,
  created_at    TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  handled_by    NUMBER                 CONSTRAINT fk_alert_user REFERENCES app_users (user_id),
  handled_at    TIMESTAMP,
  comment_text  VARCHAR2(500),
  CONSTRAINT ck_alert_status CHECK (status IN ('OPEN', 'ACKNOWLEDGED', 'CLOSED')),
  -- once an alert is handled, we must know who did it and when
  CONSTRAINT ck_alert_handled CHECK (status = 'OPEN' OR (handled_by IS NOT NULL AND handled_at IS NOT NULL))
);

-- 15. Predictions made by the system with two methods
CREATE TABLE predictions (
  prediction_id   NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_predictions PRIMARY KEY,
  country_code    CHAR(3)       NOT NULL CONSTRAINT fk_pred_country REFERENCES countries (country_code),
  cancer_code     VARCHAR2(10)  NOT NULL CONSTRAINT fk_pred_cancer  REFERENCES cancer_types (cancer_code),
  measure         VARCHAR2(10)  NOT NULL,
  target_year     NUMBER(4)     NOT NULL,
  method          VARCHAR2(12)  NOT NULL,
  predicted_value NUMBER(12,2)  NOT NULL,
  created_by      NUMBER        NOT NULL CONSTRAINT fk_pred_user REFERENCES app_users (user_id),
  created_at      TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uq_predictions UNIQUE (country_code, cancer_code, measure, target_year, method),
  CONSTRAINT ck_pred_measure CHECK (measure IN ('INCIDENCE', 'MORTALITY')),
  CONSTRAINT ck_pred_method  CHECK (method IN ('LINEAR', 'MOVING_AVG')),
  CONSTRAINT ck_pred_value   CHECK (predicted_value >= 0)
);

-- 16. History: who changed what, and when
CREATE TABLE audit_log (
  audit_id      NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_audit_log PRIMARY KEY,
  table_name    VARCHAR2(30)   NOT NULL,
  record_key    VARCHAR2(100)  NOT NULL,
  action        VARCHAR2(10)   NOT NULL,
  column_name   VARCHAR2(30),
  old_value     VARCHAR2(4000),
  new_value     VARCHAR2(4000),
  changed_by    VARCHAR2(30)   NOT NULL,
  changed_at    TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_audit_action CHECK (action IN ('INSERT', 'UPDATE', 'DELETE'))
);

-- ---------------------------------------------------------------------
-- Check: should list 16 tables
-- ---------------------------------------------------------------------
SELECT table_name FROM user_tables ORDER BY table_name;

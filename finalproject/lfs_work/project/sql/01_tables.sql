/* =====================================================================
   Rwanda Youth Employment & Labour Market Insights System
   Student : Rwigamba Irakoze Corban (20251SEN254)
   File    : 01_tables.sql
   Run as  : LFS_OWNER   (sqlplus lfs_owner/Owner#2026@localhost:1521/XEPDB1)
   Purpose : Create every table, with primary keys, foreign keys,
             check / unique / not-null constraints and indexes.
   WARNING : Re-running this file DROPS all tables (and their data).
   ---------------------------------------------------------------------
   Table groups (22 tables; SOURCE_COLUMN_MAP, the 23rd, is in 05)
     A. Reference data ........ PROVINCE, DISTRICT, EDUCATION_LEVEL,
                                 LABOUR_STATUS, SECTOR, SURVEY, SYSTEM_PARAMETER
     B. Users & access ........ APP_ROLE, APP_ACTION, ROLE_PERMISSION,
                                 APP_USER
     C. Loading & cleaning .... LOAD_BATCH, STG_LFS_RAW, REJECTED_RECORD
     D. Unstructured data ..... SURVEY_DOCUMENT, CODEBOOK_ENTRY, CODE_LABEL
     E. Clean survey data ..... RESPONDENT
     F. Decisions & outputs ... REPORT, FORECAST, ALERT
     G. History ............... AUDIT_LOG
   ===================================================================== */

SET DEFINE OFF

-- ---------- clean re-run: drop every table of this schema ----------
BEGIN
  FOR t IN (SELECT table_name FROM user_tables WHERE table_name NOT LIKE 'EXT\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'DROP TABLE "' || t.table_name || '" CASCADE CONSTRAINTS PURGE';
  END LOOP;
END;
/

/* =====================================================================
   A. REFERENCE DATA
   ===================================================================== */

-- Rwanda's 5 provinces (codes come from the NISR codebook)
CREATE TABLE province (
  province_id    NUMBER(1)      CONSTRAINT pk_province PRIMARY KEY,
  province_name  VARCHAR2(40)   NOT NULL,
  CONSTRAINT uq_province_name UNIQUE (province_name),
  CONSTRAINT ck_province_id   CHECK (province_id BETWEEN 1 AND 5)
);

-- Rwanda's 30 districts. First digit of the code = province.
CREATE TABLE district (
  district_id    NUMBER(2)      CONSTRAINT pk_district PRIMARY KEY,
  district_name  VARCHAR2(40)   NOT NULL,
  province_id    NUMBER(1)      NOT NULL
                 CONSTRAINT fk_district_province REFERENCES province (province_id),
  CONSTRAINT uq_district_name   UNIQUE (district_name),
  CONSTRAINT ck_district_code   CHECK (district_id BETWEEN 11 AND 57),
  -- business consistency: district 24 (Huye) must belong to province 2
  CONSTRAINT ck_district_prov   CHECK (TRUNC(district_id / 10) = province_id)
);

-- Highest level of education COMPLETED (NISR variable "attained", 1-5)
CREATE TABLE education_level (
  edu_level_id   NUMBER(1)      CONSTRAINT pk_education_level PRIMARY KEY,
  edu_level_name VARCHAR2(40)   NOT NULL,
  sort_order     NUMBER(2)      NOT NULL,
  CONSTRAINT uq_edu_level_name UNIQUE (edu_level_name),
  CONSTRAINT ck_edu_level_id   CHECK (edu_level_id BETWEEN 1 AND 5)
);

-- Labour force status (NISR variable "status1"). Business rule 5:
-- only these source-dataset categories are valid.
CREATE TABLE labour_status (
  status_id        NUMBER(1)    CONSTRAINT pk_labour_status PRIMARY KEY,
  status_name      VARCHAR2(30) NOT NULL,
  in_labour_force  CHAR(1)      NOT NULL,
  CONSTRAINT uq_status_name   UNIQUE (status_name),
  CONSTRAINT ck_status_id     CHECK (status_id IN (1, 2, 3)),
  CONSTRAINT ck_status_in_lf  CHECK (in_labour_force IN ('Y', 'N'))
);

-- Economic sector of a job: the 21 sections of ISIC Rev.4 (NISR variable "indd03")
CREATE TABLE sector (
  sector_id      NUMBER(2)      CONSTRAINT pk_sector PRIMARY KEY,
  isic_section   CHAR(1)        NOT NULL,
  sector_name    VARCHAR2(80)   NOT NULL,
  CONSTRAINT uq_sector_section UNIQUE (isic_section),
  CONSTRAINT ck_sector_id      CHECK (sector_id BETWEEN 1 AND 21)
);

-- One row per survey year (one source file each)
CREATE TABLE survey (
  survey_year      NUMBER(4)      CONSTRAINT pk_survey PRIMARY KEY,
  frequency        VARCHAR2(12)   NOT NULL,
  rounds_per_year  NUMBER(1)      NOT NULL,
  weight_column    VARCHAR2(30)   NOT NULL,   -- which source column is the ANNUAL weight
  source_file      VARCHAR2(100)  NOT NULL,
  source_url       VARCHAR2(300)  NOT NULL,
  notes            VARCHAR2(1000),
  CONSTRAINT uq_survey_file    UNIQUE (source_file),
  CONSTRAINT ck_survey_year    CHECK (survey_year BETWEEN 2016 AND 2100),
  CONSTRAINT ck_survey_freq    CHECK (frequency IN ('BI-ANNUAL', 'QUARTERLY')),
  CONSTRAINT ck_survey_rounds  CHECK (rounds_per_year IN (2, 4))
);

-- Business-rule settings that an Admin may change at run time
-- (youth age limits, alert thresholds ...). Changing a value here is how a
-- business rule is changed live during the demo - no code change needed.
CREATE TABLE system_parameter (
  param_code     VARCHAR2(40)   CONSTRAINT pk_system_parameter PRIMARY KEY,
  num_value      NUMBER,
  text_value     VARCHAR2(200),
  min_allowed    NUMBER,
  max_allowed    NUMBER,
  description    VARCHAR2(400)  NOT NULL,
  updated_by     VARCHAR2(30)   DEFAULT 'SYSTEM' NOT NULL,
  updated_at     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_param_code_upper CHECK (param_code = UPPER(param_code)),
  CONSTRAINT ck_param_has_value  CHECK (num_value IS NOT NULL OR text_value IS NOT NULL),
  CONSTRAINT ck_param_range      CHECK (num_value IS NULL
                                        OR ((min_allowed IS NULL OR num_value >= min_allowed)
                                        AND (max_allowed IS NULL OR num_value <= max_allowed)))
);

/* =====================================================================
   B. USERS, ROLES AND ACCESS
   ===================================================================== */

CREATE TABLE app_role (
  role_code      VARCHAR2(20)   CONSTRAINT pk_app_role PRIMARY KEY,
  role_name      VARCHAR2(50)   NOT NULL,
  description    VARCHAR2(300)  NOT NULL,
  CONSTRAINT uq_role_name UNIQUE (role_name)
);

-- Every action a user can perform in the system
CREATE TABLE app_action (
  action_code    VARCHAR2(40)   CONSTRAINT pk_app_action PRIMARY KEY,
  description    VARCHAR2(300)  NOT NULL,
  CONSTRAINT ck_action_upper CHECK (action_code = UPPER(action_code))
);

-- Which role may perform which action (many-to-many)
CREATE TABLE role_permission (
  role_code      VARCHAR2(20)   NOT NULL
                 CONSTRAINT fk_perm_role   REFERENCES app_role (role_code),
  action_code    VARCHAR2(40)   NOT NULL
                 CONSTRAINT fk_perm_action REFERENCES app_action (action_code),
  granted_at     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_role_permission PRIMARY KEY (role_code, action_code)
);

CREATE TABLE app_user (
  user_id        NUMBER GENERATED BY DEFAULT AS IDENTITY
                 CONSTRAINT pk_app_user PRIMARY KEY,
  username       VARCHAR2(30)   NOT NULL,
  full_name      VARCHAR2(100)  NOT NULL,
  email          VARCHAR2(120)  NOT NULL,
  password_hash  RAW(32)        NOT NULL,     -- SHA-256 of username:password
  role_code      VARCHAR2(20)   NOT NULL
                 CONSTRAINT fk_user_role REFERENCES app_role (role_code),
  is_active      CHAR(1)        DEFAULT 'Y' NOT NULL,
  failed_logins  NUMBER(2)      DEFAULT 0   NOT NULL,
  last_login_at  TIMESTAMP,
  created_at     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  updated_at     TIMESTAMP,
  CONSTRAINT uq_user_username UNIQUE (username),
  CONSTRAINT uq_user_email    UNIQUE (email),
  CONSTRAINT ck_user_active   CHECK (is_active IN ('Y', 'N')),
  CONSTRAINT ck_user_lower    CHECK (username = LOWER(username)),
  CONSTRAINT ck_user_email    CHECK (REGEXP_LIKE(email, '^[^@ ]+@[^@ ]+\.[a-z]{2,}$', 'i')),
  CONSTRAINT ck_user_failed   CHECK (failed_logins BETWEEN 0 AND 99)
);

/* =====================================================================
   C. LOADING AND CLEANING
   ===================================================================== */

-- One row each time a survey file is loaded and cleaned
CREATE TABLE load_batch (
  batch_id        NUMBER GENERATED BY DEFAULT AS IDENTITY
                  CONSTRAINT pk_load_batch PRIMARY KEY,
  survey_year     NUMBER(4)      NOT NULL
                  CONSTRAINT fk_batch_survey REFERENCES survey (survey_year),
  started_by      VARCHAR2(30)   NOT NULL,
  started_at      TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  finished_at     TIMESTAMP,
  status          VARCHAR2(10)   DEFAULT 'RUNNING' NOT NULL,
  rows_staged     NUMBER         DEFAULT 0 NOT NULL,
  rows_loaded     NUMBER         DEFAULT 0 NOT NULL,
  rows_rejected   NUMBER         DEFAULT 0 NOT NULL,   -- invalid or duplicate
  rows_excluded   NUMBER         DEFAULT 0 NOT NULL,   -- valid but out of scope (age < 16)
  error_message   VARCHAR2(4000),
  CONSTRAINT ck_batch_status CHECK (status IN ('RUNNING', 'COMPLETED', 'FAILED')),
  CONSTRAINT ck_batch_counts CHECK (rows_staged >= 0 AND rows_loaded >= 0
                                    AND rows_rejected >= 0 AND rows_excluded >= 0),
  CONSTRAINT ck_batch_dates  CHECK (finished_at IS NULL OR finished_at >= started_at)
);

-- STAGING: raw values exactly as they are in the CSV (all text, no rules).
-- Filled from the external tables in Step 2; cleaned into RESPONDENT in Step 3.
CREATE TABLE stg_lfs_raw (
  stg_id          NUMBER GENERATED BY DEFAULT AS IDENTITY
                  CONSTRAINT pk_stg_lfs_raw PRIMARY KEY,
  survey_year     NUMBER(4)      NOT NULL,
  source_row_id   VARCHAR2(20),          -- "id" column of the CSV
  person_ref      VARCHAR2(30),          -- pid (or hhid when pid missing)
  household_ref   VARCHAR2(30),
  round_raw       VARCHAR2(20),
  province_raw    VARCHAR2(20),
  district_raw    VARCHAR2(20),
  area_raw        VARCHAR2(20),
  sex_raw         VARCHAR2(20),
  age_raw         VARCHAR2(20),
  edu_attending_raw VARCHAR2(20),        -- b02a
  edu_years_raw   VARCHAR2(20),          -- b02b
  attained_raw    VARCHAR2(20),
  status_raw      VARCHAR2(20),
  weight_raw      VARCHAR2(40),
  cash_raw        VARCHAR2(40),
  sector_raw      VARCHAR2(20),          -- indd03 (ISIC section of the job)
  row_hash        VARCHAR2(64),          -- SHA-256 of all source columns except id (duplicate test)
  raw_record      VARCHAR2(4000),        -- the original line, for the reject report
  staged_at       TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL
);
CREATE INDEX ix_stg_year_hash ON stg_lfs_raw (survey_year, row_hash);

-- Bad rows are NEVER lost: they are kept here with the reason (business rule 6)
CREATE TABLE rejected_record (
  reject_id        NUMBER GENERATED BY DEFAULT AS IDENTITY
                   CONSTRAINT pk_rejected_record PRIMARY KEY,
  batch_id         NUMBER         NOT NULL
                   CONSTRAINT fk_reject_batch REFERENCES load_batch (batch_id),
  survey_year      NUMBER(4)      NOT NULL
                   CONSTRAINT fk_reject_survey REFERENCES survey (survey_year),
  source_row_id    VARCHAR2(20),
  reject_category  VARCHAR2(12)   NOT NULL,
  reason_code      VARCHAR2(30)   NOT NULL,
  reason_text      VARCHAR2(500)  NOT NULL,
  raw_record       VARCHAR2(4000),
  rejected_at      TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_reject_category CHECK (reject_category IN ('INVALID', 'DUPLICATE', 'OUT_OF_SCOPE'))
);
CREATE INDEX ix_reject_batch  ON rejected_record (batch_id);
CREATE INDEX ix_reject_reason ON rejected_record (survey_year, reason_code);

/* =====================================================================
   D. UNSTRUCTURED / SEMI-STRUCTURED DATA
   ===================================================================== */

-- README text files and codebooks, stored as free text (CLOB)
CREATE TABLE survey_document (
  doc_id         NUMBER GENERATED BY DEFAULT AS IDENTITY
                 CONSTRAINT pk_survey_document PRIMARY KEY,
  survey_year    NUMBER(4)
                 CONSTRAINT fk_doc_survey REFERENCES survey (survey_year),
  doc_type       VARCHAR2(10)   NOT NULL,
  file_name      VARCHAR2(200)  NOT NULL,
  content        CLOB           NOT NULL,
  loaded_at      TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_doc_type  CHECK (doc_type IN ('README', 'CODEBOOK')),
  CONSTRAINT uq_doc_file  UNIQUE (survey_year, file_name)
);

-- One row per variable of the codebook (metadata.csv), parsed by PL/SQL
CREATE TABLE codebook_entry (
  survey_year    NUMBER(4)      NOT NULL
                 CONSTRAINT fk_cb_survey REFERENCES survey (survey_year),
  variable_name  VARCHAR2(40)   NOT NULL,
  data_type      VARCHAR2(20),
  description    VARCHAR2(4000),
  CONSTRAINT pk_codebook_entry PRIMARY KEY (survey_year, variable_name)
);

-- Code labels extracted with REGEXP from the free-text descriptions,
-- e.g. "11 = Nyarugenge, 12 = Gasabo" -> (11,'Nyarugenge'), (12,'Gasabo')
CREATE TABLE code_label (
  survey_year    NUMBER(4)      NOT NULL,
  variable_name  VARCHAR2(40)   NOT NULL,
  code_value     VARCHAR2(10)   NOT NULL,
  code_text      VARCHAR2(200)  NOT NULL,
  CONSTRAINT pk_code_label PRIMARY KEY (survey_year, variable_name, code_value),
  CONSTRAINT fk_label_cb FOREIGN KEY (survey_year, variable_name)
             REFERENCES codebook_entry (survey_year, variable_name)
);

/* =====================================================================
   E. CLEAN SURVEY DATA (the main fact table)
   ===================================================================== */

-- One row per working-age person (16+) interviewed, after cleaning
CREATE TABLE respondent (
  respondent_id    NUMBER GENERATED BY DEFAULT AS IDENTITY
                   CONSTRAINT pk_respondent PRIMARY KEY,
  survey_year      NUMBER(4)      NOT NULL
                   CONSTRAINT fk_resp_survey REFERENCES survey (survey_year),
  source_row_id    NUMBER(10)     NOT NULL,
  batch_id         NUMBER         NOT NULL
                   CONSTRAINT fk_resp_batch REFERENCES load_batch (batch_id),
  person_ref       VARCHAR2(30),
  survey_round     NUMBER(2),
  district_id      NUMBER(2)      NOT NULL
                   CONSTRAINT fk_resp_district REFERENCES district (district_id),
  area_type        CHAR(1),                       -- U / R, NULL = not recorded (2019)
  sex              CHAR(1)        NOT NULL,
  age              NUMBER(3)      NOT NULL,
  edu_level_id     NUMBER(1)
                   CONSTRAINT fk_resp_edu REFERENCES education_level (edu_level_id),
  edu_derived      CHAR(1)        DEFAULT 'N' NOT NULL,  -- Y = derived from b02a/b02b
  status_id        NUMBER(1)      NOT NULL
                   CONSTRAINT fk_resp_status REFERENCES labour_status (status_id),
  survey_weight    NUMBER         NOT NULL,       -- annual weight (business rule 7)
  monthly_cash_rwf NUMBER(12,2),
  sector_id        NUMBER(2)                      -- only for employed people
                   CONSTRAINT fk_resp_sector REFERENCES sector (sector_id),
  cash_outlier     CHAR(1)        DEFAULT 'N' NOT NULL,
  is_youth         CHAR(1)        DEFAULT 'N' NOT NULL,  -- set by trigger from SYSTEM_PARAMETER
  age_group        VARCHAR2(10),                  -- set by trigger
  created_at       TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uq_resp_source  UNIQUE (survey_year, source_row_id),   -- business rule 3
  CONSTRAINT ck_resp_area    CHECK (area_type IN ('U', 'R')),
  CONSTRAINT ck_resp_sex     CHECK (sex IN ('M', 'F')),
  CONSTRAINT ck_resp_age     CHECK (age BETWEEN 16 AND 120),
  CONSTRAINT ck_resp_weight  CHECK (survey_weight > 0),
  CONSTRAINT ck_resp_cash    CHECK (monthly_cash_rwf IS NULL OR monthly_cash_rwf >= 0),
  CONSTRAINT ck_resp_flags   CHECK (cash_outlier IN ('Y', 'N') AND is_youth IN ('Y', 'N')
                                    AND edu_derived IN ('Y', 'N'))
);
CREATE INDEX ix_resp_year_youth ON respondent (survey_year, is_youth);
CREATE INDEX ix_resp_district   ON respondent (district_id);
CREATE INDEX ix_resp_edu        ON respondent (edu_level_id);
CREATE INDEX ix_resp_status     ON respondent (status_id);
CREATE INDEX ix_resp_batch      ON respondent (batch_id);
CREATE INDEX ix_resp_sector     ON respondent (sector_id);

/* =====================================================================
   F. DECISIONS AND OUTPUTS
   ===================================================================== */

-- Reports written by analysts; officers may only read APPROVED ones
CREATE TABLE report (
  report_id      NUMBER GENERATED BY DEFAULT AS IDENTITY
                 CONSTRAINT pk_report PRIMARY KEY,
  title          VARCHAR2(200)  NOT NULL,
  question_no    NUMBER(1),
  survey_year    NUMBER(4)
                 CONSTRAINT fk_report_survey REFERENCES survey (survey_year),
  summary        VARCHAR2(4000) NOT NULL,
  status         VARCHAR2(10)   DEFAULT 'DRAFT' NOT NULL,
  created_by     NUMBER         NOT NULL
                 CONSTRAINT fk_report_author   REFERENCES app_user (user_id),
  created_at     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  submitted_at   TIMESTAMP,
  reviewed_by    NUMBER
                 CONSTRAINT fk_report_reviewer REFERENCES app_user (user_id),
  reviewed_at    TIMESTAMP,
  review_comment VARCHAR2(1000),
  CONSTRAINT ck_report_status   CHECK (status IN ('DRAFT', 'SUBMITTED', 'APPROVED', 'REJECTED')),
  CONSTRAINT ck_report_question CHECK (question_no IS NULL OR question_no BETWEEN 1 AND 5),
  CONSTRAINT ck_report_selfrev  CHECK (reviewed_by IS NULL OR reviewed_by <> created_by)
);

-- Predicted values (two methods are stored side by side and compared)
CREATE TABLE forecast (
  forecast_id     NUMBER GENERATED BY DEFAULT AS IDENTITY
                  CONSTRAINT pk_forecast PRIMARY KEY,
  indicator_code  VARCHAR2(30)   NOT NULL,     -- e.g. YOUTH_UR
  group_type      VARCHAR2(20)   NOT NULL,     -- NATIONAL / SEX / AREA
  group_value     VARCHAR2(40)   NOT NULL,     -- ALL / Male / Urban ...
  target_year     NUMBER(4)      NOT NULL,
  method          VARCHAR2(10)   NOT NULL,
  predicted_value NUMBER(6,2)    NOT NULL,
  backtest_mae    NUMBER(6,2),                 -- mean absolute error on held-out years
  is_selected     CHAR(1)        DEFAULT 'N' NOT NULL,  -- best method for this group
  created_by      NUMBER         NOT NULL
                  CONSTRAINT fk_forecast_user REFERENCES app_user (user_id),
  created_at      TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uq_forecast        UNIQUE (indicator_code, group_type, group_value, target_year, method),
  CONSTRAINT ck_forecast_method CHECK (method IN ('LINEAR', 'HOLT')),
  CONSTRAINT ck_forecast_sel    CHECK (is_selected IN ('Y', 'N')),
  CONSTRAINT ck_forecast_value  CHECK (predicted_value BETWEEN 0 AND 100)
);

-- Warnings created automatically by triggers
CREATE TABLE alert (
  alert_id       NUMBER GENERATED BY DEFAULT AS IDENTITY
                 CONSTRAINT pk_alert PRIMARY KEY,
  alert_type     VARCHAR2(30)   NOT NULL,
  severity       VARCHAR2(10)   NOT NULL,
  message        VARCHAR2(1000) NOT NULL,
  source_table   VARCHAR2(30),
  source_id      NUMBER,
  status         VARCHAR2(12)   DEFAULT 'OPEN' NOT NULL,
  created_at     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  ack_by         NUMBER
                 CONSTRAINT fk_alert_user REFERENCES app_user (user_id),
  ack_at         TIMESTAMP,
  CONSTRAINT ck_alert_severity CHECK (severity IN ('INFO', 'WARNING', 'CRITICAL')),
  CONSTRAINT ck_alert_status   CHECK (status IN ('OPEN', 'ACKNOWLEDGED')),
  CONSTRAINT ck_alert_ack      CHECK ((status = 'OPEN' AND ack_by IS NULL)
                                   OR (status = 'ACKNOWLEDGED' AND ack_by IS NOT NULL))
);

/* =====================================================================
   G. HISTORY (who did what, and when)
   ===================================================================== */

CREATE TABLE audit_log (
  audit_id       NUMBER GENERATED BY DEFAULT AS IDENTITY
                 CONSTRAINT pk_audit_log PRIMARY KEY,
  event_time     TIMESTAMP      DEFAULT SYSTIMESTAMP NOT NULL,
  app_username   VARCHAR2(30)   NOT NULL,       -- application user (website login)
  db_username    VARCHAR2(30)   DEFAULT USER NOT NULL,
  event_type     VARCHAR2(20)   NOT NULL,
  table_name     VARCHAR2(30),
  record_key     VARCHAR2(100),
  old_value      VARCHAR2(4000),
  new_value      VARCHAR2(4000),
  details        VARCHAR2(1000),
  CONSTRAINT ck_audit_event CHECK (event_type IN ('INSERT', 'UPDATE', 'DELETE',
                                   'LOGIN', 'LOGIN_FAILED', 'ACCESS_DENIED',
                                   'DATA_LOAD', 'FORECAST', 'PARAM_CHANGE'))
);
CREATE INDEX ix_audit_time ON audit_log (event_time);
CREATE INDEX ix_audit_user ON audit_log (app_username);

-- ---------- table comments (shown in SQL Developer) ----------
COMMENT ON TABLE province         IS 'Rwanda provinces (NISR codes 1-5)';
COMMENT ON TABLE district         IS 'Rwanda districts (NISR codes 11-57); first digit = province';
COMMENT ON TABLE education_level  IS 'Highest education level completed (NISR attained 1-5)';
COMMENT ON TABLE labour_status    IS 'Valid labour force status categories (NISR status1)';
COMMENT ON TABLE sector           IS 'Economic sectors: 21 ISIC Rev.4 sections (NISR indd03)';
COMMENT ON TABLE survey           IS 'Labour Force Survey years loaded (2017-2025)';
COMMENT ON TABLE system_parameter IS 'Business rule settings changeable by Admin at run time';
COMMENT ON TABLE app_role         IS 'Application roles: ADMIN, ANALYST, OFFICER';
COMMENT ON TABLE app_action       IS 'Every action a user can perform';
COMMENT ON TABLE role_permission  IS 'Which role may perform which action';
COMMENT ON TABLE app_user         IS 'Application users; inactive users cannot act';
COMMENT ON TABLE load_batch       IS 'One load + clean run per survey year with totals';
COMMENT ON TABLE stg_lfs_raw      IS 'Staging: raw CSV values as text before cleaning';
COMMENT ON TABLE rejected_record  IS 'Rows not loaded, with reason (never deleted)';
COMMENT ON TABLE survey_document  IS 'Unstructured survey documents (README, codebook) as CLOB';
COMMENT ON TABLE codebook_entry   IS 'Variables of each survey codebook';
COMMENT ON TABLE code_label       IS 'Code labels parsed from codebook free text with REGEXP';
COMMENT ON TABLE respondent       IS 'Clean working-age (16+) survey respondents';
COMMENT ON TABLE report           IS 'Analyst reports with approval workflow';
COMMENT ON TABLE forecast         IS 'Predicted youth unemployment by method and group';
COMMENT ON TABLE alert            IS 'Automatic warnings raised by triggers';
COMMENT ON TABLE audit_log        IS 'History: who did what and when';

-- ---------- verification ----------
SELECT COUNT(*) AS tables_created FROM user_tables;

SELECT constraint_type, COUNT(*) AS how_many
FROM   user_constraints
WHERE  constraint_name NOT LIKE 'SYS\_%' ESCAPE '\'
GROUP  BY constraint_type
ORDER  BY constraint_type;

-- =====================================================================
-- 02_core_tables.sql
-- Project : Vehicle Safety Recall and Complaint Tracker (NHTSA)
-- Run as  : NHTSA_PROJ (after 01_complaints_staging.sql)
-- 14 core tables (+ 2 staging tables: stg_complaints, stg_recalls).
-- Every CHECK constraint is NAMED so that the step-4 query can count it.
-- Create order matters: parents first, children after.
-- =====================================================================

-- ---------- A. ACCESS CONTROL (rule R1, R6, R7) ----------------------
CREATE TABLE roles (
  role_id      NUMBER(3)     CONSTRAINT pk_roles PRIMARY KEY,
  role_name    VARCHAR2(30)  NOT NULL CONSTRAINT uq_roles_name UNIQUE,
  description  VARCHAR2(200)
);

CREATE TABLE users (
  user_id     NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_users PRIMARY KEY,
  username    VARCHAR2(50)  NOT NULL CONSTRAINT uq_users_username UNIQUE,
  full_name   VARCHAR2(100) NOT NULL,
  email       VARCHAR2(120),
  role_id     NUMBER(3)     NOT NULL CONSTRAINT fk_users_role REFERENCES roles(role_id),
  status      VARCHAR2(10)  DEFAULT 'ACTIVE' NOT NULL
              CONSTRAINT ck_users_status CHECK (status IN ('ACTIVE','INACTIVE')),
  created_at  DATE          DEFAULT SYSDATE NOT NULL
);

-- ---------- B. VEHICLE REFERENCE DATA --------------------------------
CREATE TABLE makes (
  make_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_makes PRIMARY KEY,
  make_name  VARCHAR2(60) NOT NULL CONSTRAINT uq_makes_name UNIQUE
);

CREATE TABLE models (
  model_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_models PRIMARY KEY,
  make_id     NUMBER NOT NULL CONSTRAINT fk_models_make REFERENCES makes(make_id),
  model_name  VARCHAR2(256) NOT NULL,
  CONSTRAINT uq_models_make_name UNIQUE (make_id, model_name)
);

CREATE TABLE components (
  component_id     NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_components PRIMARY KEY,
  component_name   VARCHAR2(200) NOT NULL CONSTRAINT uq_components_name UNIQUE,
  component_group  VARCHAR2(100)   -- text before the first ':' e.g. SERVICE BRAKES
);

-- ---------- C. LOAD CONTROL (step 5: load report) --------------------
CREATE TABLE load_runs (
  load_id        NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_load_runs PRIMARY KEY,
  source_name    VARCHAR2(12) NOT NULL
                 CONSTRAINT ck_load_source CHECK (source_name IN ('COMPLAINTS','RECALLS')),
  started_at     TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  finished_at    TIMESTAMP,
  rows_read      NUMBER DEFAULT 0 NOT NULL,
  rows_loaded    NUMBER DEFAULT 0 NOT NULL,
  rows_rejected  NUMBER DEFAULT 0 NOT NULL,
  run_by_user_id NUMBER CONSTRAINT fk_load_user REFERENCES users(user_id)
);

-- ---------- D. THE REAL DATA ------------------------------------------
-- Complaints: CMPLID from NHTSA is the primary key (ODINO repeats per component)
CREATE TABLE complaints (
  cmplid          NUMBER(9) CONSTRAINT pk_complaints PRIMARY KEY,
  odino           NUMBER(9) NOT NULL,
  model_id        NUMBER NOT NULL CONSTRAINT fk_cmpl_model REFERENCES models(model_id),
  model_year      NUMBER(4) NOT NULL
                  CONSTRAINT ck_cmpl_year CHECK (model_year BETWEEN 1950 AND 2100),
  component_id    NUMBER CONSTRAINT fk_cmpl_component REFERENCES components(component_id),
  crash_flag      CHAR(1) DEFAULT 'N' NOT NULL
                  CONSTRAINT ck_cmpl_crash CHECK (crash_flag IN ('Y','N')),
  fire_flag       CHAR(1) DEFAULT 'N' NOT NULL
                  CONSTRAINT ck_cmpl_fire CHECK (fire_flag IN ('Y','N')),
  injured         NUMBER(3) DEFAULT 0 NOT NULL
                  CONSTRAINT ck_cmpl_injured CHECK (injured >= 0),
  deaths          NUMBER(3) DEFAULT 0 NOT NULL
                  CONSTRAINT ck_cmpl_deaths CHECK (deaths >= 0),
  fail_date       DATE,
  received_date   DATE NOT NULL,
  state_code      CHAR(2),
  miles           NUMBER(7),
  source_type     VARCHAR2(4),
  description     VARCHAR2(4000),          -- unstructured driver text
  severity_class  VARCHAR2(10)             -- filled by trigger
                  CONSTRAINT ck_cmpl_severity CHECK (severity_class IN ('MINOR','SERIOUS','CRITICAL')),
  load_id         NUMBER CONSTRAINT fk_cmpl_load REFERENCES load_runs(load_id)
);

-- Recalls: RECORD_ID from NHTSA is the primary key (CAMPNO repeats per make/model/year)
CREATE TABLE recalls (
  recall_id           NUMBER(9) CONSTRAINT pk_recalls PRIMARY KEY,
  campaign_no         VARCHAR2(12) NOT NULL,
  model_id            NUMBER NOT NULL CONSTRAINT fk_rcl_model REFERENCES models(model_id),
  model_year          NUMBER(4) NOT NULL
                      CONSTRAINT ck_rcl_year CHECK (model_year BETWEEN 1950 AND 2100),
  component_name      VARCHAR2(256),
  recall_date         DATE NOT NULL,        -- RCDATE
  potential_units     NUMBER(9) CONSTRAINT ck_rcl_units CHECK (potential_units >= 0),
  defect_summary      CLOB,                 -- up to 6000 chars (unstructured)
  consequence_summary VARCHAR2(4000),
  corrective_action   CLOB,
  load_id             NUMBER CONSTRAINT fk_rcl_load REFERENCES load_runs(load_id)
);

-- ---------- E. REJECTED ROWS (nothing is deleted silently, rule R3) --
CREATE TABLE rejected_rows (
  reject_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_rejected PRIMARY KEY,
  load_id      NUMBER NOT NULL CONSTRAINT fk_rej_load REFERENCES load_runs(load_id),
  source_name  VARCHAR2(12) NOT NULL
               CONSTRAINT ck_rej_source CHECK (source_name IN ('COMPLAINTS','RECALLS')),
  stg_id       NUMBER NOT NULL,             -- points back to the staging row
  source_key   VARCHAR2(30),                -- CMPLID or RECORD_ID as text
  rule_code    VARCHAR2(5)  NOT NULL,       -- e.g. R2, R3
  reason       VARCHAR2(200) NOT NULL,
  raw_data     VARCHAR2(1000),              -- key raw values for review
  rejected_at  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- ---------- F. AUTOMATIC TOTALS (trigger: update totals per model) ---
CREATE TABLE model_totals (
  model_id            NUMBER CONSTRAINT pk_model_totals PRIMARY KEY
                      CONSTRAINT fk_totals_model REFERENCES models(model_id),
  total_complaints    NUMBER DEFAULT 0 NOT NULL,
  serious_complaints  NUMBER DEFAULT 0 NOT NULL,
  critical_complaints NUMBER DEFAULT 0 NOT NULL,
  last_updated        TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- ---------- G. THRESHOLDS AND ALERTS (rules R4, R5, R6) --------------
CREATE TABLE thresholds (
  threshold_id   NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_thresholds PRIMARY KEY,
  model_id       NUMBER CONSTRAINT fk_thr_model REFERENCES models(model_id), -- NULL = default for all
  period_days    NUMBER(3) DEFAULT 30 NOT NULL
                 CONSTRAINT ck_thr_period CHECK (period_days > 0),
  watch_count    NUMBER(6) NOT NULL CONSTRAINT ck_thr_watch CHECK (watch_count > 0),
  warning_count  NUMBER(6) NOT NULL CONSTRAINT ck_thr_warning CHECK (warning_count > 0),
  critical_count NUMBER(6) NOT NULL CONSTRAINT ck_thr_critical CHECK (critical_count > 0),
  set_by         NUMBER NOT NULL CONSTRAINT fk_thr_user REFERENCES users(user_id),
  updated_at     TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_thr_order CHECK (watch_count < warning_count AND warning_count < critical_count)
);

CREATE TABLE alerts (
  alert_id         NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_alerts PRIMARY KEY,
  model_id         NUMBER NOT NULL CONSTRAINT fk_alert_model REFERENCES models(model_id),
  threshold_id     NUMBER NOT NULL CONSTRAINT fk_alert_threshold REFERENCES thresholds(threshold_id),
  severity         VARCHAR2(10) NOT NULL
                   CONSTRAINT ck_alert_severity CHECK (severity IN ('WATCH','WARNING','CRITICAL')),
  status           VARCHAR2(12) DEFAULT 'NEW' NOT NULL
                   CONSTRAINT ck_alert_status CHECK (status IN ('NEW','ACKNOWLEDGED','RESOLVED')),
  complaint_count  NUMBER(8) NOT NULL,
  period_start     DATE NOT NULL,
  period_end       DATE NOT NULL,
  created_at       TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  acknowledged_by  NUMBER CONSTRAINT fk_alert_ack_user REFERENCES users(user_id),
  acknowledged_at  TIMESTAMP,
  resolved_by      NUMBER CONSTRAINT fk_alert_res_user REFERENCES users(user_id),
  resolved_at      TIMESTAMP,
  status_note      VARCHAR2(500),
  CONSTRAINT ck_alert_period CHECK (period_end >= period_start)
);

-- ---------- H. PREDICTIONS (step 11) ---------------------------------
CREATE TABLE predictions (
  prediction_id    NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_predictions PRIMARY KEY,
  make_id          NUMBER NOT NULL CONSTRAINT fk_pred_make REFERENCES makes(make_id),
  target_month     DATE NOT NULL,
  predicted_count  NUMBER(10,1) NOT NULL CONSTRAINT ck_pred_count CHECK (predicted_count >= 0),
  method           VARCHAR2(12) NOT NULL
                   CONSTRAINT ck_pred_method CHECK (method IN ('LINEAR','MOVING_AVG')),
  is_selected      CHAR(1) DEFAULT 'N' NOT NULL
                   CONSTRAINT ck_pred_selected CHECK (is_selected IN ('Y','N')),
  created_at       TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- ---------- I. HISTORY (step 9: who, what, when) ---------------------
CREATE TABLE audit_history (
  history_id         NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_audit PRIMARY KEY,
  table_name         VARCHAR2(30) NOT NULL,
  record_id          VARCHAR2(40) NOT NULL,
  action             VARCHAR2(10) NOT NULL
                     CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE')),
  column_name        VARCHAR2(30),
  old_value          VARCHAR2(500),
  new_value          VARCHAR2(500),
  changed_by_user_id NUMBER CONSTRAINT fk_audit_user REFERENCES users(user_id),  -- application user
  db_user            VARCHAR2(30) DEFAULT USER NOT NULL,                          -- database user
  changed_at         TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- ---------- J. INDEXES on foreign keys used by reports ---------------
CREATE INDEX ix_cmpl_model_date ON complaints (model_id, received_date);
CREATE INDEX ix_cmpl_component  ON complaints (component_id);
CREATE INDEX ix_cmpl_odino      ON complaints (odino);
CREATE INDEX ix_rcl_model_year  ON recalls (model_id, model_year);
CREATE INDEX ix_rcl_campaign    ON recalls (campaign_no);
CREATE INDEX ix_alert_model_st  ON alerts (model_id, status);
CREATE INDEX ix_audit_table_rec ON audit_history (table_name, record_id);
CREATE INDEX ix_rej_load        ON rejected_rows (load_id, rule_code);

-- ---------- K. SEED THE 4 ROLES (from the proposal) ------------------
INSERT INTO roles (role_id, role_name, description) VALUES (1, 'ADMIN', 'Creates users, assigns roles, reads full audit history and load reports');
INSERT INTO roles (role_id, role_name, description) VALUES (2, 'SAFETY_ANALYST', 'Views complaints, recalls, alerts; acknowledges and closes alerts; sets thresholds');
INSERT INTO roles (role_id, role_name, description) VALUES (3, 'DATA_STEWARD', 'Runs loading and cleaning; reviews rejected rows');
INSERT INTO roles (role_id, role_name, description) VALUES (4, 'CONSUMER_ADVOCATE', 'Read-only access to summaries');
COMMIT;

-- ---------- L. STEP 4 OF THE DEMO: prove the design exists -----------
-- Counts primary keys, foreign keys and NAMED check constraints per table.
SELECT t.table_name,
       COUNT(CASE WHEN c.constraint_type = 'P' THEN 1 END) AS pk,
       COUNT(CASE WHEN c.constraint_type = 'R' THEN 1 END) AS fk,
       COUNT(CASE WHEN c.constraint_type = 'C'
                   AND c.generated = 'USER NAME' THEN 1 END) AS checks
FROM   user_tables t
LEFT   JOIN user_constraints c ON c.table_name = t.table_name
WHERE  t.table_name NOT LIKE 'STG\_%'  ESCAPE '\'
AND    t.table_name NOT LIKE 'EXT\_%'  ESCAPE '\'
GROUP  BY t.table_name
ORDER  BY t.table_name;

-- ---------- M. RESET (only if you must start again; reverse order) ---
-- DROP TABLE audit_history; DROP TABLE predictions; DROP TABLE alerts;
-- DROP TABLE thresholds; DROP TABLE model_totals; DROP TABLE rejected_rows;
-- DROP TABLE recalls; DROP TABLE complaints; DROP TABLE load_runs;
-- DROP TABLE components; DROP TABLE models; DROP TABLE makes;
-- DROP TABLE users; DROP TABLE roles;

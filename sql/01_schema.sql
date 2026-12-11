-- 01_schema.sql
-- Household Service-Access Equity Monitor (Nigeria MICS 2021)
-- Student: Mpole Qketzia (29027) | INSY 8311

SET DEFINE OFF;

-- Drop in dependency order (safe rerun)
BEGIN
  -- Triggers first
  FOR o IN (SELECT object_name FROM user_objects
            WHERE object_type = 'TRIGGER' AND object_name LIKE 'TRG\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'DROP TRIGGER ' || o.object_name;
  END LOOP;
  -- Packages and standalone procedure
  FOR o IN (SELECT object_name, object_type FROM user_objects
            WHERE object_type IN ('PACKAGE','PROCEDURE','FUNCTION')
              AND (object_name LIKE 'PKG\_%' ESCAPE '\' OR object_name = 'PROC_WRITE_AUDIT')) LOOP
    EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' ' || o.object_name;
  END LOOP;
  -- Views
  FOR o IN (SELECT object_name FROM user_objects
            WHERE object_type = 'VIEW' AND object_name LIKE 'VW\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'DROP VIEW ' || o.object_name;
  END LOOP;
  -- Tables (including external table)
  FOR t IN (
    SELECT table_name FROM user_tables WHERE table_name IN (
      'PREDICTIONS','ALERTS','AUDIT_LOG','EQUITY_SCORES','HOUSEHOLD_SERVICES',
      'HOUSEHOLDS','REJECTED_ROWS','STG_HH_RAW','LOAD_LOG','APP_USERS','APP_ROLES',
      'REF_INDICATOR_CODES','REF_SURVEY_PERIODS','REF_AREAS','REF_STATES','REF_ZONES',
      'EXT_HH_RAW'
    )
  ) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
  END LOOP;
  -- Sequences
  FOR s IN (SELECT sequence_name FROM user_sequences
            WHERE sequence_name LIKE 'SEQ\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'DROP SEQUENCE ' || s.sequence_name;
  END LOOP;
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

CREATE TABLE ref_zones (
  zone_id    NUMBER(2)    CONSTRAINT pk_ref_zones PRIMARY KEY,
  zone_name  VARCHAR2(50) CONSTRAINT nn_zone_name NOT NULL CONSTRAINT uq_zone_name UNIQUE
);

CREATE TABLE ref_states (
  state_id   NUMBER(2)    CONSTRAINT pk_ref_states PRIMARY KEY,
  state_name VARCHAR2(60) CONSTRAINT nn_state_name NOT NULL CONSTRAINT uq_state_name UNIQUE,
  zone_id    NUMBER(2)    CONSTRAINT nn_state_zone NOT NULL,
  CONSTRAINT fk_states_zone FOREIGN KEY (zone_id) REFERENCES ref_zones(zone_id)
);

CREATE TABLE ref_areas (
  area_id   NUMBER(1)    CONSTRAINT pk_ref_areas PRIMARY KEY,
  area_name VARCHAR2(20) CONSTRAINT nn_area_name NOT NULL CONSTRAINT uq_area_name UNIQUE,
  CONSTRAINT ck_area_id CHECK (area_id IN (1,2))
);

CREATE TABLE ref_survey_periods (
  period_id   NUMBER(4)    CONSTRAINT pk_ref_periods PRIMARY KEY,
  survey_year NUMBER(4)    CONSTRAINT nn_survey_year NOT NULL,
  survey_round VARCHAR2(20) CONSTRAINT nn_survey_round NOT NULL,
  source_name VARCHAR2(120) CONSTRAINT nn_source_name NOT NULL,
  CONSTRAINT uq_period_year_round UNIQUE (survey_year, survey_round)
);

CREATE TABLE ref_indicator_codes (
  code_id        NUMBER(6)    CONSTRAINT pk_ref_codes PRIMARY KEY,
  indicator_group VARCHAR2(30) CONSTRAINT nn_ind_group NOT NULL,
  code_value     VARCHAR2(10) CONSTRAINT nn_code_value NOT NULL,
  code_label     VARCHAR2(200) CONSTRAINT nn_code_label NOT NULL,
  is_improved    CHAR(1)      DEFAULT 'N' CONSTRAINT nn_is_improved NOT NULL,
  is_valid       CHAR(1)      DEFAULT 'Y' CONSTRAINT nn_is_valid NOT NULL,
  CONSTRAINT ck_is_improved CHECK (is_improved IN ('Y','N')),
  CONSTRAINT ck_is_valid CHECK (is_valid IN ('Y','N')),
  CONSTRAINT uq_indicator_code UNIQUE (indicator_group, code_value)
);

CREATE TABLE app_roles (
  role_code   VARCHAR2(30)  CONSTRAINT pk_app_roles PRIMARY KEY,
  role_name   VARCHAR2(60)  CONSTRAINT nn_role_name NOT NULL,
  description VARCHAR2(300)
);

CREATE TABLE app_users (
  user_id     NUMBER(10)    CONSTRAINT pk_app_users PRIMARY KEY,
  username    VARCHAR2(50)  CONSTRAINT nn_username NOT NULL CONSTRAINT uq_username UNIQUE,
  full_name   VARCHAR2(120) CONSTRAINT nn_full_name NOT NULL,
  role_code   VARCHAR2(30)  CONSTRAINT nn_user_role NOT NULL,
  status      VARCHAR2(20)  DEFAULT 'ACTIVE' CONSTRAINT nn_user_status NOT NULL,
  created_at  DATE          DEFAULT SYSDATE CONSTRAINT nn_user_created NOT NULL,
  CONSTRAINT fk_users_role FOREIGN KEY (role_code) REFERENCES app_roles(role_code),
  CONSTRAINT ck_user_status CHECK (status IN ('ACTIVE','INACTIVE'))
);

CREATE TABLE load_log (
  batch_id      NUMBER(10)    CONSTRAINT pk_load_log PRIMARY KEY,
  source_file   VARCHAR2(200) CONSTRAINT nn_load_source NOT NULL,
  total_rows    NUMBER(10)    DEFAULT 0 CONSTRAINT nn_total_rows NOT NULL,
  loaded_rows   NUMBER(10)    DEFAULT 0 CONSTRAINT nn_loaded_rows NOT NULL,
  rejected_rows NUMBER(10)    DEFAULT 0 CONSTRAINT nn_rejected_rows NOT NULL,
  started_at    DATE          DEFAULT SYSDATE CONSTRAINT nn_started_at NOT NULL,
  ended_at      DATE,
  status        VARCHAR2(20)  DEFAULT 'RUNNING' CONSTRAINT nn_load_status NOT NULL,
  run_by        VARCHAR2(50),
  CONSTRAINT ck_load_status CHECK (status IN ('RUNNING','COMPLETED','FAILED'))
);

CREATE TABLE stg_hh_raw (
  stg_id      NUMBER(12)    CONSTRAINT pk_stg_hh PRIMARY KEY,
  batch_id    NUMBER(10)    CONSTRAINT nn_stg_batch NOT NULL,
  raw_line_no NUMBER(10),
  hh1         VARCHAR2(50),
  hh2         VARCHAR2(50),
  hh6         VARCHAR2(20),
  hh7         VARCHAR2(20),
  zone        VARCHAR2(20),
  hh48        VARCHAR2(20),
  hhsex       VARCHAR2(20),
  hhage       VARCHAR2(20),
  helevel     VARCHAR2(20),
  ws1         VARCHAR2(20),
  ws11        VARCHAR2(20),
  hc8         VARCHAR2(20),
  hc11        VARCHAR2(20),
  hc14        VARCHAR2(20),
  eu1         VARCHAR2(20),
  hw1         VARCHAR2(20),
  hw7a        VARCHAR2(20),
  windex5     VARCHAR2(20),
  wscore      VARCHAR2(50),
  hhweight    VARCHAR2(50),
  load_ts     DATE          DEFAULT SYSDATE,
  CONSTRAINT fk_stg_batch FOREIGN KEY (batch_id) REFERENCES load_log(batch_id)
);

CREATE TABLE rejected_rows (
  reject_id     NUMBER(12)    CONSTRAINT pk_rejected PRIMARY KEY,
  batch_id      NUMBER(10)    CONSTRAINT nn_rej_batch NOT NULL,
  raw_line_no   NUMBER(10),
  raw_data      VARCHAR2(4000),
  reject_reason VARCHAR2(500) CONSTRAINT nn_reject_reason NOT NULL,
  rejected_at   DATE          DEFAULT SYSDATE CONSTRAINT nn_rejected_at NOT NULL,
  CONSTRAINT fk_rej_batch FOREIGN KEY (batch_id) REFERENCES load_log(batch_id)
);

CREATE TABLE households (
  household_id     NUMBER(12)    CONSTRAINT pk_households PRIMARY KEY,
  cluster_no       NUMBER(10)    CONSTRAINT nn_cluster NOT NULL,
  hh_no            NUMBER(10)    CONSTRAINT nn_hh_no NOT NULL,
  state_id         NUMBER(2)     CONSTRAINT nn_hh_state NOT NULL,
  area_id          NUMBER(1)     CONSTRAINT nn_hh_area NOT NULL,
  period_id        NUMBER(4)     CONSTRAINT nn_hh_period NOT NULL,
  hh_size          NUMBER(3),
  head_sex         VARCHAR2(10),
  head_age         NUMBER(3),
  head_edu_code    NUMBER(2),
  wealth_quintile  NUMBER(1),
  wealth_score     NUMBER(12,8),
  hh_weight        NUMBER(18,8),
  source_record_key VARCHAR2(80) CONSTRAINT nn_source_key NOT NULL,
  created_at       DATE          DEFAULT SYSDATE CONSTRAINT nn_hh_created NOT NULL,
  CONSTRAINT uq_hh_source UNIQUE (source_record_key),
  CONSTRAINT fk_hh_state FOREIGN KEY (state_id) REFERENCES ref_states(state_id),
  CONSTRAINT fk_hh_area FOREIGN KEY (area_id) REFERENCES ref_areas(area_id),
  CONSTRAINT fk_hh_period FOREIGN KEY (period_id) REFERENCES ref_survey_periods(period_id),
  CONSTRAINT ck_hh_size CHECK (hh_size IS NULL OR hh_size BETWEEN 1 AND 80),
  CONSTRAINT ck_head_age CHECK (head_age IS NULL OR head_age BETWEEN 10 AND 120),
  CONSTRAINT ck_wealth_q CHECK (wealth_quintile IS NULL OR wealth_quintile BETWEEN 1 AND 5)
);

CREATE TABLE household_services (
  service_id        NUMBER(12)   CONSTRAINT pk_hh_services PRIMARY KEY,
  household_id      NUMBER(12)   CONSTRAINT nn_svc_hh NOT NULL CONSTRAINT uq_svc_hh UNIQUE,
  water_source_code NUMBER(3),
  toilet_code       NUMBER(3),
  electricity_code  NUMBER(1),
  cooking_code      NUMBER(3),
  handwash_code     NUMBER(1),
  soap_observed     VARCHAR2(5),
  computer_code     NUMBER(1),
  dwelling_own_code NUMBER(1),
  CONSTRAINT fk_svc_hh FOREIGN KEY (household_id) REFERENCES households(household_id)
);

CREATE TABLE equity_scores (
  score_id            NUMBER(12)   CONSTRAINT pk_equity_scores PRIMARY KEY,
  household_id        NUMBER(12)   CONSTRAINT nn_score_hh NOT NULL,
  period_id           NUMBER(4)    CONSTRAINT nn_score_period NOT NULL,
  water_improved      CHAR(1),
  sanitation_improved CHAR(1),
  electricity_access  CHAR(1),
  clean_cooking       CHAR(1),
  handwash_basic      CHAR(1),
  service_access_score NUMBER(5,2),
  score_status        VARCHAR2(30) DEFAULT 'PENDING' CONSTRAINT nn_score_status NOT NULL,
  computed_at         DATE         DEFAULT SYSDATE,
  computed_by         VARCHAR2(50),
  CONSTRAINT uq_score_hh_period UNIQUE (household_id, period_id),
  CONSTRAINT fk_score_hh FOREIGN KEY (household_id) REFERENCES households(household_id),
  CONSTRAINT fk_score_period FOREIGN KEY (period_id) REFERENCES ref_survey_periods(period_id),
  CONSTRAINT ck_score_status CHECK (score_status IN ('PENDING','COMPUTED','INSUFFICIENT_DATA')),
  CONSTRAINT ck_score_range CHECK (service_access_score IS NULL OR service_access_score BETWEEN 0 AND 100),
  CONSTRAINT ck_yn_water CHECK (water_improved IS NULL OR water_improved IN ('Y','N','U')),
  CONSTRAINT ck_yn_san CHECK (sanitation_improved IS NULL OR sanitation_improved IN ('Y','N','U')),
  CONSTRAINT ck_yn_elec CHECK (electricity_access IS NULL OR electricity_access IN ('Y','N','U')),
  CONSTRAINT ck_yn_cook CHECK (clean_cooking IS NULL OR clean_cooking IN ('Y','N','U')),
  CONSTRAINT ck_yn_hw CHECK (handwash_basic IS NULL OR handwash_basic IN ('Y','N','U'))
);

CREATE TABLE audit_log (
  audit_id    NUMBER(12)    CONSTRAINT pk_audit_log PRIMARY KEY,
  table_name  VARCHAR2(60)  CONSTRAINT nn_audit_table NOT NULL,
  record_key  VARCHAR2(120),
  action_type VARCHAR2(20)  CONSTRAINT nn_audit_action NOT NULL,
  old_summary VARCHAR2(1000),
  new_summary VARCHAR2(1000),
  changed_by  VARCHAR2(50),
  changed_at  DATE          DEFAULT SYSDATE CONSTRAINT nn_audit_at NOT NULL,
  db_user     VARCHAR2(50)  DEFAULT USER,
  session_id  NUMBER
);

CREATE TABLE alerts (
  alert_id        NUMBER(12)    CONSTRAINT pk_alerts PRIMARY KEY,
  alert_type      VARCHAR2(40)  CONSTRAINT nn_alert_type NOT NULL,
  scope_level     VARCHAR2(20)  CONSTRAINT nn_alert_scope NOT NULL,
  scope_id        VARCHAR2(60),
  metric_name     VARCHAR2(60)  CONSTRAINT nn_alert_metric NOT NULL,
  metric_value    NUMBER(12,4),
  threshold_value NUMBER(12,4),
  alert_message   VARCHAR2(500) CONSTRAINT nn_alert_msg NOT NULL,
  created_at      DATE          DEFAULT SYSDATE CONSTRAINT nn_alert_at NOT NULL,
  created_by      VARCHAR2(50)  DEFAULT USER
);

CREATE TABLE predictions (
  pred_id         NUMBER(12)   CONSTRAINT pk_predictions PRIMARY KEY,
  scope_level     VARCHAR2(20) CONSTRAINT nn_pred_scope NOT NULL,
  scope_id        VARCHAR2(60) CONSTRAINT nn_pred_scope_id NOT NULL,
  period_label    VARCHAR2(20) CONSTRAINT nn_pred_period NOT NULL,
  method_name     VARCHAR2(60) CONSTRAINT nn_pred_method NOT NULL,
  predicted_value NUMBER(10,4) CONSTRAINT nn_pred_value NOT NULL,
  actual_value    NUMBER(10,4),
  notes           VARCHAR2(400),
  created_at      DATE         DEFAULT SYSDATE,
  created_by      VARCHAR2(50) DEFAULT USER
);

-- Sequences
CREATE SEQUENCE seq_stg_hh       START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_reject       START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_batch        START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_household    START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_service      START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_score        START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_audit        START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_alert        START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_prediction   START WITH 1 INCREMENT BY 1 NOCACHE;
CREATE SEQUENCE seq_user         START WITH 100 INCREMENT BY 1 NOCACHE;

CREATE INDEX ix_hh_state ON households(state_id);
CREATE INDEX ix_hh_area ON households(area_id);
CREATE INDEX ix_hh_period ON households(period_id);
CREATE INDEX ix_score_period ON equity_scores(period_id);
CREATE INDEX ix_score_status ON equity_scores(score_status);
CREATE INDEX ix_audit_table ON audit_log(table_name, changed_at);
CREATE INDEX ix_rej_batch ON rejected_rows(batch_id);
CREATE INDEX ix_stg_batch ON stg_hh_raw(batch_id);

COMMIT;

-- =====================================================================
-- Food Safe Watch - 01_create_tables.sql
-- Run as FOODSAFE (XEPDB1).
--
-- 16 related tables, in 4 groups:
--   A. Users and access ........ ROLES, APP_USERS
--   B. Reference (lookups) ..... BOROUGHS, CUISINES, INSPECTION_TYPES, VIOLATION_CODES
--   C. Core business data ...... RESTAURANTS, INSPECTIONS, INSPECTION_VIOLATIONS,
--                                ALERTS, REINSPECTIONS, SCORE_LIMITS, PREDICTIONS
--   D. Control and history ..... LOAD_RUNS, REJECTED_ROWS, AUDIT_HISTORY
--
-- Naming:  PK_<table>, FK_<child>_<parent>, UQ_<table>_<col>, CK_<table>_<rule>
-- The script can be re-run: it drops the tables first (children before parents).
-- =====================================================================


BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE table_name IN ('AUDIT_HISTORY','REJECTED_ROWS','LOAD_RUNS',
                                 'PREDICTIONS','REINSPECTIONS','ALERTS',
                                 'INSPECTION_VIOLATIONS','INSPECTIONS','RESTAURANTS',
                                 'SCORE_LIMITS','VIOLATION_CODES','INSPECTION_TYPES',
                                 'CUISINES','BOROUGHS','APP_USERS','ROLES'))
  LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
  END LOOP;
END;
/

-- =====================================================================
-- A. USERS AND ACCESS
-- =====================================================================

-- The three roles from the proposal.
CREATE TABLE roles (
  role_id      NUMBER(2)      CONSTRAINT pk_roles PRIMARY KEY,
  role_name    VARCHAR2(20)   NOT NULL,
  description  VARCHAR2(200),
  CONSTRAINT uq_roles_name  UNIQUE (role_name),
  CONSTRAINT ck_roles_name  CHECK (role_name IN ('PUBLIC','INSPECTOR','ADMIN'))
);

-- People who use the system. is_active = 'N' blocks every action (rule 1).
CREATE TABLE app_users (
  user_id      NUMBER         GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_app_users PRIMARY KEY,
  username     VARCHAR2(30)   NOT NULL,
  full_name    VARCHAR2(100)  NOT NULL,
  role_id      NUMBER(2)      NOT NULL,
  is_active    CHAR(1)        DEFAULT 'Y' NOT NULL,
  created_at   DATE           DEFAULT SYSDATE NOT NULL,
  CONSTRAINT uq_app_users_username UNIQUE (username),
  CONSTRAINT ck_app_users_active   CHECK (is_active IN ('Y','N')),
  CONSTRAINT fk_app_users_roles    FOREIGN KEY (role_id) REFERENCES roles (role_id)
);

-- =====================================================================
-- B. REFERENCE TABLES (filled from the data during the load)
-- =====================================================================

CREATE TABLE boroughs (
  borough_id    NUMBER        GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_boroughs PRIMARY KEY,
  borough_name  VARCHAR2(20)  NOT NULL,
  CONSTRAINT uq_boroughs_name UNIQUE (borough_name)
);

CREATE TABLE cuisines (
  cuisine_id    NUMBER        GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_cuisines PRIMARY KEY,
  cuisine_name  VARCHAR2(40)  NOT NULL,
  CONSTRAINT uq_cuisines_name UNIQUE (cuisine_name)
);

-- e.g. "Cycle Inspection / Initial Inspection"
CREATE TABLE inspection_types (
  type_id       NUMBER        GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_inspection_types PRIMARY KEY,
  type_name     VARCHAR2(70)  NOT NULL,
  is_reinspection CHAR(1)     DEFAULT 'N' NOT NULL,
  CONSTRAINT uq_inspection_types_name UNIQUE (type_name),
  CONSTRAINT ck_inspection_types_re   CHECK (is_reinspection IN ('Y','N'))
);

-- Violation codes; the code itself (e.g. '04L') is the natural key.
-- category is NOT in the source file: it is derived from the free-text
-- description during the load (unstructured text -> structured value).
CREATE TABLE violation_codes (
  violation_code  VARCHAR2(10)   CONSTRAINT pk_violation_codes PRIMARY KEY,
  description     VARCHAR2(400)  NOT NULL,
  critical_flag   VARCHAR2(15)   NOT NULL,
  category        VARCHAR2(40)   NOT NULL,
  CONSTRAINT ck_violation_codes_flag
    CHECK (critical_flag IN ('Critical','Not Critical','Not Applicable')),
  CONSTRAINT ck_violation_codes_category
    CHECK (category IN ('Pests and animals','Permits, signs and paperwork','Worker hygiene',
                        'Food handling and source','Food temperature','Facility and equipment','Other'))
);

-- =====================================================================
-- C. CORE BUSINESS DATA
-- =====================================================================

-- Limits used by the rules. Stored as data (not hard-coded) so the ADMIN can
-- change them - and so a rule can be changed live in the demo.
CREATE TABLE score_limits (
  limit_name    VARCHAR2(30)   CONSTRAINT pk_score_limits PRIMARY KEY,
  limit_value   NUMBER         NOT NULL,
  description   VARCHAR2(200),
  updated_by    VARCHAR2(30),
  updated_at    DATE           DEFAULT SYSDATE,
  CONSTRAINT ck_score_limits_value CHECK (limit_value >= 0)
);

-- One row per restaurant. restaurant_id = CAMIS from the city data.
CREATE TABLE restaurants (
  restaurant_id   NUMBER(10)     CONSTRAINT pk_restaurants PRIMARY KEY,
  dba_name        VARCHAR2(100)  NOT NULL,
  borough_id      NUMBER         NOT NULL,
  cuisine_id      NUMBER,
  building        VARCHAR2(15),
  street          VARCHAR2(60),
  zipcode         VARCHAR2(5),
  phone           VARCHAR2(15),
  latitude        NUMBER(10,7),
  longitude       NUMBER(10,7),
  status          VARCHAR2(15)   DEFAULT 'ACTIVE' NOT NULL,
  fail_streak     NUMBER(3)      DEFAULT 0 NOT NULL,   -- failed inspections in a row (rule 7)
  CONSTRAINT ck_restaurants_status CHECK (status IN ('ACTIVE','CLOSURE_REVIEW','CLOSED')),
  CONSTRAINT ck_restaurants_streak CHECK (fail_streak >= 0),
  CONSTRAINT ck_restaurants_zip    CHECK (zipcode IS NULL OR REGEXP_LIKE(zipcode, '^[0-9]{5}$')),
  CONSTRAINT fk_restaurants_boroughs FOREIGN KEY (borough_id) REFERENCES boroughs (borough_id),
  CONSTRAINT fk_restaurants_cuisines FOREIGN KEY (cuisine_id) REFERENCES cuisines (cuisine_id)
);

-- One row per inspection visit. grade is filled by a trigger from the score (rule 4).
CREATE TABLE inspections (
  inspection_id    NUMBER         GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_inspections PRIMARY KEY,
  restaurant_id    NUMBER(10)     NOT NULL,
  type_id          NUMBER         NOT NULL,
  inspection_date  DATE           NOT NULL,
  score            NUMBER(3)      NOT NULL,
  grade            CHAR(1),
  critical_count   NUMBER(3)      DEFAULT 0 NOT NULL,
  action_text      VARCHAR2(150),
  inspector_id     NUMBER,                              -- NULL for rows loaded from the city file
  source           VARCHAR2(10)   DEFAULT 'MANUAL' NOT NULL,
  created_at       DATE           DEFAULT SYSDATE NOT NULL,
  CONSTRAINT uq_inspections_visit  UNIQUE (restaurant_id, inspection_date, type_id),
  CONSTRAINT ck_inspections_score  CHECK (score >= 0),                         -- rule 3
  CONSTRAINT ck_inspections_date   CHECK (inspection_date > DATE '1901-01-01'), -- rule 3 (placeholder 1900)
  CONSTRAINT ck_inspections_grade  CHECK (grade IN ('A','B','C')),
  CONSTRAINT ck_inspections_crit   CHECK (critical_count >= 0),
  CONSTRAINT ck_inspections_source CHECK (source IN ('LOAD','MANUAL')),
  CONSTRAINT fk_inspections_restaurants FOREIGN KEY (restaurant_id) REFERENCES restaurants (restaurant_id),
  CONSTRAINT fk_inspections_types       FOREIGN KEY (type_id)       REFERENCES inspection_types (type_id),
  CONSTRAINT fk_inspections_users       FOREIGN KEY (inspector_id)  REFERENCES app_users (user_id)
);

-- Which violations were cited in which inspection (many-to-many).
CREATE TABLE inspection_violations (
  inspection_id    NUMBER        NOT NULL,
  violation_code   VARCHAR2(10)  NOT NULL,
  CONSTRAINT pk_inspection_violations PRIMARY KEY (inspection_id, violation_code),
  CONSTRAINT fk_insp_viol_inspections FOREIGN KEY (inspection_id)  REFERENCES inspections (inspection_id),
  CONSTRAINT fk_insp_viol_codes       FOREIGN KEY (violation_code) REFERENCES violation_codes (violation_code)
);

-- Alerts created by triggers (rules 5, 6, 7) and by the prediction.
-- A closed alert must have a closing note (rule 8).
CREATE TABLE alerts (
  alert_id        NUMBER         GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_alerts PRIMARY KEY,
  restaurant_id   NUMBER(10),
  inspection_id   NUMBER,
  alert_type      VARCHAR2(20)   NOT NULL,
  status          VARCHAR2(10)   DEFAULT 'OPEN' NOT NULL,
  message         VARCHAR2(300)  NOT NULL,
  created_at      DATE           DEFAULT SYSDATE NOT NULL,
  closed_by       NUMBER,
  closed_at       DATE,
  closing_note    VARCHAR2(300),
  CONSTRAINT ck_alerts_type   CHECK (alert_type IN ('HIGH_RISK','CRITICAL_VIOLATION',
                                                    'CLOSURE_REVIEW','PREDICTION_WARNING')),
  CONSTRAINT ck_alerts_status CHECK (status IN ('OPEN','CONFIRMED','CLOSED')),
  CONSTRAINT ck_alerts_close  CHECK (status <> 'CLOSED'
                                     OR (closing_note IS NOT NULL AND closed_by IS NOT NULL)),
  CONSTRAINT fk_alerts_restaurants FOREIGN KEY (restaurant_id) REFERENCES restaurants (restaurant_id),
  CONSTRAINT fk_alerts_inspections FOREIGN KEY (inspection_id) REFERENCES inspections (inspection_id),
  CONSTRAINT fk_alerts_users       FOREIGN KEY (closed_by)     REFERENCES app_users (user_id)
);

-- Re-inspections scheduled automatically (score >= 28, within 30 days) or by an inspector.
CREATE TABLE reinspections (
  reinspection_id       NUMBER       GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_reinspections PRIMARY KEY,
  restaurant_id         NUMBER(10)   NOT NULL,
  source_inspection_id  NUMBER       NOT NULL,
  due_date              DATE         NOT NULL,
  status                VARCHAR2(10) DEFAULT 'SCHEDULED' NOT NULL,
  scheduled_by          NUMBER,
  done_inspection_id    NUMBER,
  CONSTRAINT ck_reinspections_status CHECK (status IN ('SCHEDULED','DONE','CANCELLED')),
  CONSTRAINT fk_reinsp_restaurants FOREIGN KEY (restaurant_id)        REFERENCES restaurants (restaurant_id),
  CONSTRAINT fk_reinsp_source      FOREIGN KEY (source_inspection_id) REFERENCES inspections (inspection_id),
  CONSTRAINT fk_reinsp_done        FOREIGN KEY (done_inspection_id)   REFERENCES inspections (inspection_id),
  CONSTRAINT fk_reinsp_users       FOREIGN KEY (scheduled_by)         REFERENCES app_users (user_id)
);

-- Monthly average-score forecasts, two methods compared (question 5).
CREATE TABLE predictions (
  prediction_id    NUMBER        GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_predictions PRIMARY KEY,
  borough_id       NUMBER        NOT NULL,
  target_month     DATE          NOT NULL,
  method           VARCHAR2(20)  NOT NULL,
  predicted_score  NUMBER(6,2)   NOT NULL,
  actual_score     NUMBER(6,2),
  abs_error        NUMBER(6,2),
  created_at       DATE          DEFAULT SYSDATE NOT NULL,
  CONSTRAINT uq_predictions UNIQUE (borough_id, target_month, method),
  CONSTRAINT ck_predictions_method CHECK (method IN ('MOVING_AVERAGE','LINEAR_TREND')),
  CONSTRAINT ck_predictions_month  CHECK (target_month = TRUNC(target_month, 'MM')),
  CONSTRAINT fk_predictions_boroughs FOREIGN KEY (borough_id) REFERENCES boroughs (borough_id)
);

-- =====================================================================
-- D. CONTROL AND HISTORY
-- =====================================================================

-- One row per run of the data load: the load report.
CREATE TABLE load_runs (
  run_id          NUMBER         GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_load_runs PRIMARY KEY,
  boroughs        VARCHAR2(100)  NOT NULL,
  started_at      DATE           DEFAULT SYSDATE NOT NULL,
  finished_at     DATE,
  rows_read       NUMBER         DEFAULT 0 NOT NULL,
  rows_duplicate  NUMBER         DEFAULT 0 NOT NULL,
  rows_rejected   NUMBER         DEFAULT 0 NOT NULL,
  rows_text_cleaned NUMBER       DEFAULT 0 NOT NULL,   -- accepted rows whose free text was fixed
  restaurants_loaded NUMBER      DEFAULT 0 NOT NULL,
  inspections_loaded NUMBER      DEFAULT 0 NOT NULL,
  violations_loaded  NUMBER      DEFAULT 0 NOT NULL,
  run_by          VARCHAR2(30),
  status          VARCHAR2(10)   DEFAULT 'RUNNING' NOT NULL,
  CONSTRAINT ck_load_runs_status CHECK (status IN ('RUNNING','DONE','FAILED'))
);

-- Bad rows are never lost: they are kept here with the reason.
CREATE TABLE rejected_rows (
  reject_id         NUMBER          GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_rejected_rows PRIMARY KEY,
  run_id            NUMBER          NOT NULL,
  camis             VARCHAR2(20),
  dba               VARCHAR2(100),
  boro              VARCHAR2(20),
  inspection_date   VARCHAR2(20),
  inspection_type   VARCHAR2(70),
  violation_code    VARCHAR2(10),
  score             VARCHAR2(10),
  reject_reason     VARCHAR2(200)   NOT NULL,
  rejected_at       DATE            DEFAULT SYSDATE NOT NULL,
  CONSTRAINT fk_rejected_rows_runs FOREIGN KEY (run_id) REFERENCES load_runs (run_id)
);

-- Who changed what, and when (rule 9). Filled by triggers.
CREATE TABLE audit_history (
  audit_id     NUMBER          GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_audit_history PRIMARY KEY,
  table_name   VARCHAR2(30)    NOT NULL,
  record_id    VARCHAR2(40)    NOT NULL,
  action       VARCHAR2(10)    NOT NULL,
  changed_by   VARCHAR2(30)    NOT NULL,
  changed_at   TIMESTAMP       DEFAULT SYSTIMESTAMP NOT NULL,
  old_values   VARCHAR2(1000),
  new_values   VARCHAR2(1000),
  CONSTRAINT ck_audit_action CHECK (action IN ('INSERT','UPDATE','DELETE'))
);

-- ---------- Indexes on foreign keys used often in queries ----------
CREATE INDEX ix_restaurants_borough   ON restaurants (borough_id);
CREATE INDEX ix_restaurants_cuisine   ON restaurants (cuisine_id);
CREATE INDEX ix_inspections_date      ON inspections (inspection_date);
CREATE INDEX ix_insp_viol_code        ON inspection_violations (violation_code);
CREATE INDEX ix_alerts_restaurant     ON alerts (restaurant_id, status);
CREATE INDEX ix_reinsp_restaurant     ON reinspections (restaurant_id, status);
CREATE INDEX ix_rejected_run          ON rejected_rows (run_id);

-- ---------- Starting data: roles and score limits ----------
INSERT INTO roles VALUES (1, 'PUBLIC',    'Views grades, scores and violations only');
INSERT INTO roles VALUES (2, 'INSPECTOR', 'Records inspections, schedules re-inspections, confirms and closes alerts');
INSERT INTO roles VALUES (3, 'ADMIN',     'Manages users and score limits, loads and cleans data');

INSERT INTO score_limits (limit_name, limit_value, description, updated_by) VALUES
  ('GRADE_A_MAX',          13, 'Highest score that still gets grade A',              'SETUP');
INSERT INTO score_limits (limit_name, limit_value, description, updated_by) VALUES
  ('GRADE_B_MAX',          27, 'Highest score that still gets grade B (28+ = C)',    'SETUP');
INSERT INTO score_limits (limit_name, limit_value, description, updated_by) VALUES
  ('HIGH_RISK_SCORE',      28, 'Score that creates a High-Risk Alert',               'SETUP');
INSERT INTO score_limits (limit_name, limit_value, description, updated_by) VALUES
  ('REINSPECT_DAYS',       30, 'Days allowed before the re-inspection is due',       'SETUP');
INSERT INTO score_limits (limit_name, limit_value, description, updated_by) VALUES
  ('CRITICAL_ALERT_COUNT',  3, 'Critical violations in one inspection that create an alert', 'SETUP');
INSERT INTO score_limits (limit_name, limit_value, description, updated_by) VALUES
  ('FAILS_FOR_CLOSURE',     3, 'Failed inspections in a row that flag Closure Review', 'SETUP');

-- Sample users: one per role plus one inactive account (to test rule 1).
INSERT INTO app_users (username, full_name, role_id, is_active) VALUES ('public1',   'Public Viewer',     1, 'Y');
INSERT INTO app_users (username, full_name, role_id, is_active) VALUES ('inspector1','Jean Inspector',    2, 'Y');
INSERT INTO app_users (username, full_name, role_id, is_active) VALUES ('admin1',    'Olga Uwizeye',      3, 'Y');
INSERT INTO app_users (username, full_name, role_id, is_active) VALUES ('inspector2','Former Inspector',  2, 'N');

COMMIT;

-- ---------- Check ----------
SELECT table_name, num_rows FROM user_tables ORDER BY table_name;

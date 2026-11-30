-- =====================================================================
-- Tactical Intelligence System
-- Phase 2 / Task 2.9 : Business rules, alerts, audit, pipeline, predictions
--
--   BUSINESS_RULES, ALERTS, AUDIT_LOG                         (area 3)
--   ETL_RUNS, ETL_RUN_FILES, REJECTED_RECORDS,
--   MODEL_VERSIONS, MATCH_PREDICTIONS                         (area 4)
--
-- Seeds BUSINESS_RULES with the values decided on 2026-11-30
-- (docs/design/data_model.md). Staging tables are created in Phase 3
-- together with the loader that fills them.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase2/04_create_rules_audit_pipeline_tables.sql
--     SQL> @sql/tests/test_rules_audit_pipeline_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN table_name      FORMAT A18
COLUMN constraint_name FORMAT A32
COLUMN con_type        FORMAT A11
COLUMN col_list        FORMAT A40
COLUMN ref_table       FORMAT A14
COLUMN rule_text       FORMAT A60 WORD_WRAPPED
COLUMN rule_code       FORMAT A22
COLUMN unit            FORMAT A8
COLUMN description     FORMAT A62 WORD_WRAPPED
COLUMN column_expression FORMAT A60

SPOOL docs/evidence/phase2/phase2_step09_rules_audit_pipeline_tables.txt

-- ---------------------------------------------------------------------
-- 1. Safety check: right account, right container.
-- ---------------------------------------------------------------------
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 2. BUSINESS_RULES : thresholds read at run time (live modification).
-- ---------------------------------------------------------------------
CREATE TABLE business_rules (
  rule_code    VARCHAR2(30)  CONSTRAINT pk_business_rules PRIMARY KEY
                             CONSTRAINT ck_business_rules_code CHECK (REGEXP_LIKE(rule_code, '^[A-Z_]+$')),
  rule_value   NUMBER        CONSTRAINT nn_business_rules_value NOT NULL,
  min_value    NUMBER        CONSTRAINT nn_business_rules_min NOT NULL,
  max_value    NUMBER        CONSTRAINT nn_business_rules_max NOT NULL,
  unit         VARCHAR2(10)  CONSTRAINT nn_business_rules_unit NOT NULL,
  description  VARCHAR2(300) CONSTRAINT nn_business_rules_description NOT NULL,
  is_active    CHAR(1)       DEFAULT 'Y' CONSTRAINT nn_business_rules_active NOT NULL
                             CONSTRAINT ck_business_rules_active CHECK (is_active IN ('Y', 'N')),
  updated_by   NUMBER(6)     CONSTRAINT fk_business_rules_updated_by REFERENCES app_users (user_id),
  updated_at   TIMESTAMP     DEFAULT SYSTIMESTAMP CONSTRAINT nn_business_rules_updated_at NOT NULL,
  -- an admin can change the value live, but only inside a safe range
  CONSTRAINT ck_business_rules_range   CHECK (rule_value BETWEEN min_value AND max_value),
  CONSTRAINT ck_business_rules_bounds  CHECK (min_value <= max_value),
  CONSTRAINT ck_business_rules_integer CHECK (rule_value = TRUNC(rule_value))
);

CREATE INDEX ix_business_rules_updated_by ON business_rules (updated_by);

COMMENT ON TABLE  business_rules            IS 'Thresholds enforced by triggers/procedures, read at run time: changing a value changes behaviour live';
COMMENT ON COLUMN business_rules.min_value  IS 'Lowest value an admin may set (prevents e.g. a yellow-card limit of 0)';
COMMENT ON COLUMN business_rules.updated_by IS 'App user who last changed the value (full history in AUDIT_LOG)';

-- ---------------------------------------------------------------------
-- 3. ALERTS : losing streaks, workload, suspensions (Rule 6).
-- ---------------------------------------------------------------------
CREATE TABLE alerts (
  alert_id         NUMBER(10)    GENERATED ALWAYS AS IDENTITY
                                 CONSTRAINT pk_alerts PRIMARY KEY,
  alert_type       VARCHAR2(15)  CONSTRAINT nn_alerts_type NOT NULL
                                 CONSTRAINT ck_alerts_type CHECK (alert_type IN ('LOSING_STREAK', 'WORKLOAD', 'SUSPENSION')),
  severity         VARCHAR2(8)   CONSTRAINT nn_alerts_severity NOT NULL
                                 CONSTRAINT ck_alerts_severity CHECK (severity IN ('INFO', 'WARNING', 'CRITICAL')),
  team_id          NUMBER(6)     CONSTRAINT fk_alerts_team REFERENCES teams (team_id),
  player_id        NUMBER(8)     CONSTRAINT fk_alerts_player REFERENCES players (player_id),
  match_id         NUMBER(10)    CONSTRAINT fk_alerts_match REFERENCES matches (match_id),
  message          VARCHAR2(500) CONSTRAINT nn_alerts_message NOT NULL,
  status           VARCHAR2(12)  DEFAULT 'OPEN' CONSTRAINT nn_alerts_status NOT NULL
                                 CONSTRAINT ck_alerts_status CHECK (status IN ('OPEN', 'ACKNOWLEDGED')),
  created_at       TIMESTAMP     DEFAULT SYSTIMESTAMP CONSTRAINT nn_alerts_created_at NOT NULL,
  acknowledged_by  NUMBER(6)     CONSTRAINT fk_alerts_acknowledged_by REFERENCES app_users (user_id),
  acknowledged_at  TIMESTAMP,
  -- a team alert names a team; a player alert names a player
  CONSTRAINT ck_alerts_subject CHECK (
       (alert_type = 'LOSING_STREAK'             AND team_id IS NOT NULL)
    OR (alert_type IN ('WORKLOAD', 'SUSPENSION') AND player_id IS NOT NULL)),
  -- acknowledged <=> who and when are recorded
  CONSTRAINT ck_alerts_acknowledged CHECK (
       (status = 'OPEN'         AND acknowledged_by IS NULL     AND acknowledged_at IS NULL)
    OR (status = 'ACKNOWLEDGED' AND acknowledged_by IS NOT NULL AND acknowledged_at IS NOT NULL))
);

CREATE INDEX ix_alerts_team            ON alerts (team_id, status);
CREATE INDEX ix_alerts_player          ON alerts (player_id, status);
CREATE INDEX ix_alerts_match           ON alerts (match_id);
CREATE INDEX ix_alerts_acknowledged_by ON alerts (acknowledged_by);
-- no duplicate OPEN alert of the same type for the same team/player
CREATE UNIQUE INDEX ux_alerts_one_open ON alerts (
  CASE WHEN status = 'OPEN' THEN alert_type END,
  CASE WHEN status = 'OPEN' THEN team_id    END,
  CASE WHEN status = 'OPEN' THEN player_id  END);

COMMENT ON TABLE alerts IS 'Warnings for coaches: losing streaks, excessive minutes, suspensions (Rule 6)';

-- ---------------------------------------------------------------------
-- 4. AUDIT_LOG : who changed what, when (filled by triggers in Phase 7).
-- ---------------------------------------------------------------------
CREATE TABLE audit_log (
  audit_id      NUMBER(12)     GENERATED ALWAYS AS IDENTITY
                               CONSTRAINT pk_audit_log PRIMARY KEY,
  table_name    VARCHAR2(30)   CONSTRAINT nn_audit_log_table NOT NULL,
  operation     VARCHAR2(6)    CONSTRAINT nn_audit_log_operation NOT NULL
                               CONSTRAINT ck_audit_log_operation CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE')),
  record_key    VARCHAR2(100)  CONSTRAINT nn_audit_log_record_key NOT NULL,
  old_values    CLOB           CONSTRAINT ck_audit_log_old_json CHECK (old_values IS JSON),
  new_values    CLOB           CONSTRAINT ck_audit_log_new_json CHECK (new_values IS JSON),
  -- snapshot of the app user (no FK on purpose: audit history must survive
  -- any later change to APP_USERS)
  app_username  VARCHAR2(30),
  db_user       VARCHAR2(128)  DEFAULT SYS_CONTEXT('USERENV', 'SESSION_USER')
                               CONSTRAINT nn_audit_log_db_user NOT NULL,
  os_user       VARCHAR2(128)  DEFAULT SYS_CONTEXT('USERENV', 'OS_USER'),
  client_host   VARCHAR2(128)  DEFAULT SYS_CONTEXT('USERENV', 'HOST'),
  changed_at    TIMESTAMP      DEFAULT SYSTIMESTAMP CONSTRAINT nn_audit_log_changed_at NOT NULL,
  -- INSERT has no old values, DELETE has no new values, UPDATE has both
  CONSTRAINT ck_audit_log_values CHECK (
       (operation = 'INSERT' AND old_values IS NULL     AND new_values IS NOT NULL)
    OR (operation = 'UPDATE' AND old_values IS NOT NULL AND new_values IS NOT NULL)
    OR (operation = 'DELETE' AND old_values IS NOT NULL AND new_values IS NULL))
);

CREATE INDEX ix_audit_log_table_time ON audit_log (table_name, changed_at);
CREATE INDEX ix_audit_log_user_time  ON audit_log (app_username, changed_at);

COMMENT ON TABLE  audit_log            IS 'Append-only change history: table, operation, old/new values (JSON), who and when';
COMMENT ON COLUMN audit_log.old_values IS 'Row before the change, as JSON (NULL for INSERT)';
COMMENT ON COLUMN audit_log.new_values IS 'Row after the change, as JSON (NULL for DELETE)';

-- ---------------------------------------------------------------------
-- 5. ETL_RUNS, ETL_RUN_FILES, REJECTED_RECORDS : pipeline evidence.
-- ---------------------------------------------------------------------
CREATE TABLE etl_runs (
  run_id         NUMBER(8)      GENERATED ALWAYS AS IDENTITY
                                CONSTRAINT pk_etl_runs PRIMARY KEY,
  source         VARCHAR2(20)   CONSTRAINT nn_etl_runs_source NOT NULL
                                CONSTRAINT ck_etl_runs_source CHECK (source IN ('FOOTBALL_DATA', 'TRANSFERMARKT')),
  started_at     TIMESTAMP      DEFAULT SYSTIMESTAMP CONSTRAINT nn_etl_runs_started NOT NULL,
  finished_at    TIMESTAMP,
  status         VARCHAR2(8)    DEFAULT 'RUNNING' CONSTRAINT nn_etl_runs_status NOT NULL
                                CONSTRAINT ck_etl_runs_status CHECK (status IN ('RUNNING', 'SUCCESS', 'FAILED')),
  rows_read      NUMBER(10)     DEFAULT 0 CONSTRAINT nn_etl_runs_read NOT NULL
                                CONSTRAINT ck_etl_runs_read CHECK (rows_read >= 0),
  rows_loaded    NUMBER(10)     DEFAULT 0 CONSTRAINT nn_etl_runs_loaded NOT NULL
                                CONSTRAINT ck_etl_runs_loaded CHECK (rows_loaded >= 0),
  rows_rejected  NUMBER(10)     DEFAULT 0 CONSTRAINT nn_etl_runs_rejected NOT NULL
                                CONSTRAINT ck_etl_runs_rejected CHECK (rows_rejected >= 0),
  triggered_by   VARCHAR2(30),
  error_message  VARCHAR2(4000),
  CONSTRAINT ck_etl_runs_finish_time CHECK (finished_at >= started_at),
  -- a finished run has an end time; a running one does not
  CONSTRAINT ck_etl_runs_finished CHECK (
       (status = 'RUNNING'             AND finished_at IS NULL)
    OR (status IN ('SUCCESS', 'FAILED') AND finished_at IS NOT NULL)),
  -- nothing goes missing: every row read is either loaded or rejected
  CONSTRAINT ck_etl_runs_balance CHECK (status <> 'SUCCESS' OR rows_read = rows_loaded + rows_rejected),
  CONSTRAINT ck_etl_runs_failure_reason CHECK (status <> 'FAILED' OR error_message IS NOT NULL)
);

COMMENT ON TABLE etl_runs IS 'One row per data load. A successful run must satisfy rows_read = rows_loaded + rows_rejected';

CREATE TABLE etl_run_files (
  run_id      NUMBER(8)      CONSTRAINT fk_etl_run_files_run REFERENCES etl_runs (run_id),
  file_name   VARCHAR2(100),
  sha256      CHAR(64)       CONSTRAINT nn_etl_run_files_sha256 NOT NULL
                             CONSTRAINT ck_etl_run_files_sha256 CHECK (REGEXP_LIKE(sha256, '^[0-9a-f]{64}$')),
  file_bytes  NUMBER(12)     CONSTRAINT ck_etl_run_files_bytes CHECK (file_bytes > 0),
  rows_read   NUMBER(10)     DEFAULT 0 CONSTRAINT nn_etl_run_files_rows NOT NULL
                             CONSTRAINT ck_etl_run_files_rows CHECK (rows_read >= 0),
  CONSTRAINT pk_etl_run_files PRIMARY KEY (run_id, file_name)
);

COMMENT ON TABLE  etl_run_files        IS 'Raw files read by each run, with their SHA-256 (matches data/raw/manifest.csv)';
COMMENT ON COLUMN etl_run_files.sha256 IS 'Fingerprint of the exact file loaded: proves the data was not altered';

CREATE TABLE rejected_records (
  reject_id     NUMBER(10)     GENERATED ALWAYS AS IDENTITY
                               CONSTRAINT pk_rejected_records PRIMARY KEY,
  run_id        NUMBER(8)      CONSTRAINT nn_rejected_records_run NOT NULL
                               CONSTRAINT fk_rejected_records_run REFERENCES etl_runs (run_id),
  source_file   VARCHAR2(100)  CONSTRAINT nn_rejected_records_file NOT NULL,
  source_line   NUMBER(9)      CONSTRAINT ck_rejected_records_line CHECK (source_line >= 1),
  target_table  VARCHAR2(30)   CONSTRAINT nn_rejected_records_target NOT NULL,
  raw_record    CLOB           CONSTRAINT nn_rejected_records_raw NOT NULL,
  reason_code   VARCHAR2(30)   CONSTRAINT nn_rejected_records_reason NOT NULL
                               CONSTRAINT ck_rejected_records_reason CHECK (REGEXP_LIKE(reason_code, '^[A-Z_]+$')),
  reason_text   VARCHAR2(400)  CONSTRAINT nn_rejected_records_text NOT NULL,
  rejected_at   TIMESTAMP      DEFAULT SYSTIMESTAMP CONSTRAINT nn_rejected_records_time NOT NULL
);

CREATE INDEX ix_rejected_records_run    ON rejected_records (run_id);
CREATE INDEX ix_rejected_records_reason ON rejected_records (reason_code);

COMMENT ON TABLE  rejected_records            IS 'Every invalid source row, kept unchanged with the reason it was rejected (Rule 3)';
COMMENT ON COLUMN rejected_records.raw_record IS 'The source row exactly as read';

-- ---------------------------------------------------------------------
-- 6. MODEL_VERSIONS and MATCH_PREDICTIONS
-- ---------------------------------------------------------------------
CREATE TABLE model_versions (
  model_id       NUMBER(6)      GENERATED ALWAYS AS IDENTITY
                                CONSTRAINT pk_model_versions PRIMARY KEY,
  model_name     VARCHAR2(60)   CONSTRAINT nn_model_versions_name NOT NULL
                                CONSTRAINT uk_model_versions_name UNIQUE,
  target         VARCHAR2(15)   CONSTRAINT nn_model_versions_target NOT NULL
                                CONSTRAINT ck_model_versions_target
                                  CHECK (target IN ('MATCH_RESULT', 'TOTAL_GOALS', 'TOTAL_CARDS')),
  algorithm      VARCHAR2(80)   CONSTRAINT nn_model_versions_algorithm NOT NULL,
  features       VARCHAR2(1000),
  trained_at     TIMESTAMP      DEFAULT SYSTIMESTAMP CONSTRAINT nn_model_versions_trained NOT NULL,
  train_from     DATE           CONSTRAINT nn_model_versions_train_from NOT NULL,
  train_to       DATE           CONSTRAINT nn_model_versions_train_to NOT NULL,
  test_from      DATE           CONSTRAINT nn_model_versions_test_from NOT NULL,
  test_to        DATE           CONSTRAINT nn_model_versions_test_to NOT NULL,
  training_rows  NUMBER(8)      CONSTRAINT nn_model_versions_train_rows NOT NULL
                                CONSTRAINT ck_model_versions_train_rows CHECK (training_rows > 0),
  test_rows      NUMBER(8)      CONSTRAINT nn_model_versions_test_rows NOT NULL
                                CONSTRAINT ck_model_versions_test_rows CHECK (test_rows > 0),
  accuracy       NUMBER(5,4)    CONSTRAINT ck_model_versions_accuracy CHECK (accuracy BETWEEN 0 AND 1),
  log_loss       NUMBER(8,5)    CONSTRAINT ck_model_versions_log_loss CHECK (log_loss >= 0),
  mae            NUMBER(7,4)    CONSTRAINT ck_model_versions_mae CHECK (mae >= 0),
  is_active      CHAR(1)        DEFAULT 'N' CONSTRAINT nn_model_versions_active NOT NULL
                                CONSTRAINT ck_model_versions_active CHECK (is_active IN ('Y', 'N')),
  CONSTRAINT ck_model_versions_train_period CHECK (train_to >= train_from),
  CONSTRAINT ck_model_versions_test_period  CHECK (test_to >= test_from),
  -- honest evaluation: the model is tested on matches played AFTER its training data
  CONSTRAINT ck_model_versions_no_leakage   CHECK (test_from > train_to),
  -- a result model reports accuracy and log-loss; goals/cards models report MAE
  CONSTRAINT ck_model_versions_metrics CHECK (
       (target = 'MATCH_RESULT'                AND accuracy IS NOT NULL AND log_loss IS NOT NULL)
    OR (target IN ('TOTAL_GOALS', 'TOTAL_CARDS') AND mae IS NOT NULL))
);

-- only one ACTIVE model per target
CREATE UNIQUE INDEX ux_model_versions_one_active ON model_versions (
  CASE WHEN is_active = 'Y' THEN target END);

COMMENT ON TABLE  model_versions           IS 'Every trained model with its real, held-out test metrics';
COMMENT ON COLUMN model_versions.test_from IS 'Test matches start after train_to: no information from the future is used';

CREATE TABLE match_predictions (
  prediction_id    NUMBER(10)    GENERATED ALWAYS AS IDENTITY
                                 CONSTRAINT pk_match_predictions PRIMARY KEY,
  match_id         NUMBER(10)    CONSTRAINT nn_predictions_match NOT NULL
                                 CONSTRAINT fk_predictions_match REFERENCES matches (match_id),
  model_id         NUMBER(6)     CONSTRAINT nn_predictions_model NOT NULL
                                 CONSTRAINT fk_predictions_model REFERENCES model_versions (model_id),
  prob_home_win    NUMBER(5,4)   CONSTRAINT ck_predictions_p_home CHECK (prob_home_win BETWEEN 0 AND 1),
  prob_draw        NUMBER(5,4)   CONSTRAINT ck_predictions_p_draw CHECK (prob_draw     BETWEEN 0 AND 1),
  prob_away_win    NUMBER(5,4)   CONSTRAINT ck_predictions_p_away CHECK (prob_away_win BETWEEN 0 AND 1),
  exp_home_goals   NUMBER(4,2)   CONSTRAINT ck_predictions_home_goals CHECK (exp_home_goals >= 0),
  exp_away_goals   NUMBER(4,2)   CONSTRAINT ck_predictions_away_goals CHECK (exp_away_goals >= 0),
  exp_total_cards  NUMBER(4,2)   CONSTRAINT ck_predictions_cards CHECK (exp_total_cards >= 0),
  predicted_at     TIMESTAMP     DEFAULT SYSTIMESTAMP CONSTRAINT nn_predictions_time NOT NULL,
  CONSTRAINT uk_predictions_match_model UNIQUE (match_id, model_id),
  -- the three probabilities come together and add up to 1 (rounding tolerance)
  CONSTRAINT ck_predictions_probabilities CHECK (
       (prob_home_win IS NULL AND prob_draw IS NULL AND prob_away_win IS NULL)
    OR (prob_home_win IS NOT NULL AND prob_draw IS NOT NULL AND prob_away_win IS NOT NULL
        AND ABS(prob_home_win + prob_draw + prob_away_win - 1) <= 0.001)),
  -- a prediction must predict something
  CONSTRAINT ck_predictions_not_empty CHECK (
       prob_home_win IS NOT NULL OR exp_home_goals IS NOT NULL OR exp_total_cards IS NOT NULL)
);

CREATE INDEX ix_predictions_model ON match_predictions (model_id);

COMMENT ON TABLE match_predictions IS 'Probabilities and expected values per fixture, each linked to the model version that produced it';

-- ---------------------------------------------------------------------
-- 7. Seed BUSINESS_RULES (values decided 2026-11-30; ranges are the
--    limits within which an admin may change them live).
-- ---------------------------------------------------------------------
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('YELLOW_CARD_LIMIT',    5,   1,   20, 'cards',   'Yellow cards in one season that trigger a suspension (Rule 4)');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('YELLOW_BAN_MATCHES',   1,   1,   10, 'matches', 'Matches banned after reaching the yellow-card limit');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('RED_CARD_LIMIT',       1,   1,    5, 'cards',   'Red cards that trigger a suspension (Rule 4)');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('RED_BAN_MATCHES',      1,   1,   10, 'matches', 'Matches banned after a red card');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('MIN_PLAYER_AGE',      15,  10,   20, 'years',   'Youngest valid player age at match date (Rule 3)');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('MAX_PLAYER_AGE',      45,  35,   60, 'years',   'Oldest valid player age at match date (Rule 3)');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('LOSING_STREAK_ALERT',  3,   2,   10, 'losses',  'Consecutive losses that create a LOSING_STREAK alert (Rule 6)');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('WORKLOAD_MAX_MINUTES', 270, 90, 1000, 'minutes', 'Minutes played within the window that create a WORKLOAD alert (Rule 6)');
INSERT INTO business_rules (rule_code, rule_value, min_value, max_value, unit, description) VALUES
  ('WORKLOAD_WINDOW_DAYS', 7,   1,   30, 'days',    'Length of the workload window in days (Rule 6)');

COMMIT;

-- ---------------------------------------------------------------------
-- 7b. Lineage: which ETL run loaded each match. MATCHES is created in
--     script 01, before ETL_RUNS exists, so the column is added here.
--     (Added 2026-11-30. On the original database it was applied by the
--      one-time fix sql/phase3/08_fix_duplicate_ranking_and_void_run.sql.)
-- ---------------------------------------------------------------------
ALTER TABLE matches ADD (etl_run_id NUMBER(8) CONSTRAINT fk_matches_etl_run REFERENCES etl_runs (run_id));
CREATE INDEX ix_matches_etl_run ON matches (etl_run_id);
COMMENT ON COLUMN matches.etl_run_id IS 'ETL run that loaded this match (lineage)';

-- ---------------------------------------------------------------------
-- 8. Verification
-- ---------------------------------------------------------------------
SELECT rule_code, rule_value, min_value, max_value, unit, description
FROM   business_rules
ORDER  BY rule_code;

SELECT 'business_rules' AS table_name, COUNT(*) AS row_count FROM business_rules UNION ALL
SELECT 'alerts',            COUNT(*) FROM alerts            UNION ALL
SELECT 'audit_log',         COUNT(*) FROM audit_log         UNION ALL
SELECT 'etl_runs',          COUNT(*) FROM etl_runs          UNION ALL
SELECT 'etl_run_files',     COUNT(*) FROM etl_run_files     UNION ALL
SELECT 'rejected_records',  COUNT(*) FROM rejected_records  UNION ALL
SELECT 'model_versions',    COUNT(*) FROM model_versions    UNION ALL
SELECT 'match_predictions', COUNT(*) FROM match_predictions;

SELECT c.table_name,
       c.constraint_name,
       DECODE(c.constraint_type, 'P', 'PRIMARY KEY', 'R', 'FOREIGN KEY',
                                 'U', 'UNIQUE',      'C', 'CHECK', c.constraint_type) AS con_type,
       (SELECT LISTAGG(cc.column_name, ', ') WITHIN GROUP (ORDER BY cc.position)
        FROM   user_cons_columns cc
        WHERE  cc.constraint_name = c.constraint_name) AS col_list,
       (SELECT r.table_name FROM user_constraints r
        WHERE  r.constraint_name = c.r_constraint_name) AS ref_table,
       c.search_condition_vc AS rule_text
FROM   user_constraints c
WHERE  c.table_name IN ('BUSINESS_RULES', 'ALERTS', 'AUDIT_LOG', 'ETL_RUNS', 'ETL_RUN_FILES',
                        'REJECTED_RECORDS', 'MODEL_VERSIONS', 'MATCH_PREDICTIONS')
AND    c.constraint_name NOT LIKE 'SYS%'
AND    c.constraint_name NOT LIKE 'NN%'
ORDER  BY c.table_name, DECODE(c.constraint_type, 'P', 1, 'U', 2, 'R', 3, 4), c.constraint_name;

SELECT i.table_name, i.index_name, e.column_expression
FROM   user_indexes i
JOIN   user_ind_expressions e ON e.index_name = i.index_name
WHERE  i.table_name IN ('ALERTS', 'MODEL_VERSIONS')
ORDER  BY i.index_name, e.column_position;

-- The whole logical model is now in place
SELECT COUNT(*) AS tables_in_schema FROM user_tables;
SELECT constraint_type, COUNT(*) AS how_many FROM user_constraints GROUP BY constraint_type ORDER BY 1;
SELECT COUNT(*) AS indexes_in_schema FROM user_indexes;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_rules_audit_pipeline_tables.sql ===

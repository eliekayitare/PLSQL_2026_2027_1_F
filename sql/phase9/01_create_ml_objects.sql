-- =====================================================================
-- Tactical Intelligence System
-- Phase 9 / Task 9.1 : Database side of the predictions (requirement 10)
--
--   V_ML_MATCHES   one row per match with everything a model may learn from:
--                  date, teams, score, result, market odds, cards, fouls
--                  (the Python trainer reads ONLY this view, as TACTICAL_APP)
--   TIS_ML_PKG     register_model  - records a trained model with its REAL
--                                    held-out test metrics; optionally makes it
--                                    the active model of its target
--                  save_prediction - stores one fixture's prediction
--                  (both require an ADMIN signed in: action RUN_MODELS)
--
-- Honest-evaluation rules enforced by the database (MODEL_VERSIONS):
--   test_from > train_to (no data leakage), metrics required per target,
--   one ACTIVE model per target, probabilities summing to 1.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase9/01_create_ml_objects.sql
--     SQL> @sql/tests/test_ml_pkg.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A13
COLUMN table_name  FORMAT A20
COLUMN grantee     FORMAT A14
COLUMN privilege   FORMAT A10

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase9/phase9_step01_ml_objects.txt

-- New protected action: training models and saving predictions (ADMIN)
MERGE INTO app_actions a USING (SELECT 'RUN_MODELS' AS c FROM dual) s ON (a.action_code = s.c)
WHEN NOT MATCHED THEN INSERT (action_code, description)
VALUES ('RUN_MODELS', 'Train prediction models and save match predictions');
MERGE INTO role_permissions p USING (SELECT 'ADMIN' AS r, 'RUN_MODELS' AS c FROM dual) s
ON (p.role_code = s.r AND p.action_code = s.c)
WHEN NOT MATCHED THEN INSERT (role_code, action_code) VALUES (s.r, s.c);
COMMIT;

-- ---------------------------------------------------------------------
-- The model's view of a match
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ml_matches AS
SELECT m.match_id, m.match_date, m.match_status,
       m.competition_id, c.fd_code AS competition_code, c.country, c.competition_name, c.tier, m.season_id,
       m.home_team_id, m.away_team_id, ht.team_name AS home_team, at.team_name AS away_team, m.referee_id,
       m.home_goals, m.away_goals, m.result,
       -- market average odds: opening average for main leagues, closing average for extra leagues
       COALESCE(oa.home_odds, oc.home_odds) AS odds_home,
       COALESCE(oa.draw_odds, oc.draw_odds) AS odds_draw,
       COALESCE(oa.away_odds, oc.away_odds) AS odds_away,
       sh.yellow_cards + sa.yellow_cards    AS total_yellows,
       sh.red_cards + sa.red_cards          AS total_reds,
       sh.fouls + sa.fouls                  AS total_fouls,
       sh.shots AS home_shots, sa.shots AS away_shots,
       sh.shots_on_target AS home_sot, sa.shots_on_target AS away_sot
FROM   matches m
JOIN   competitions c ON c.competition_id = m.competition_id
JOIN   teams ht       ON ht.team_id = m.home_team_id
JOIN   teams at       ON at.team_id = m.away_team_id
LEFT   JOIN match_odds oa ON oa.match_id = m.match_id AND oa.bookmaker = 'AVG'
LEFT   JOIN match_odds oc ON oc.match_id = m.match_id AND oc.bookmaker = 'AVGC'
LEFT   JOIN match_team_stats sh ON sh.match_id = m.match_id AND sh.is_home = 'Y'
LEFT   JOIN match_team_stats sa ON sa.match_id = m.match_id AND sa.is_home = 'N';

COMMENT ON TABLE v_ml_matches IS 'One row per match for model training and scoring: teams, score, result, market odds, cards, fouls, shots';

-- ---------------------------------------------------------------------
-- TIS_ML_PKG
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE tis_ml_pkg AUTHID DEFINER AS

  -- Records a trained model and its held-out metrics. p_activate = 'Y' makes
  -- it the active model of its target (the previous active one is retired).
  FUNCTION register_model(p_model_name    IN VARCHAR2,
                          p_target        IN VARCHAR2,
                          p_algorithm     IN VARCHAR2,
                          p_features      IN VARCHAR2,
                          p_train_from    IN DATE,
                          p_train_to      IN DATE,
                          p_test_from     IN DATE,
                          p_test_to       IN DATE,
                          p_training_rows IN NUMBER,
                          p_test_rows     IN NUMBER,
                          p_accuracy      IN NUMBER,
                          p_log_loss      IN NUMBER,
                          p_mae           IN NUMBER,
                          p_activate      IN VARCHAR2 DEFAULT 'N') RETURN NUMBER;

  -- Stores (or replaces) one model's prediction for one match.
  PROCEDURE save_prediction(p_match_id        IN NUMBER,
                            p_model_id        IN NUMBER,
                            p_prob_home_win   IN NUMBER DEFAULT NULL,
                            p_prob_draw       IN NUMBER DEFAULT NULL,
                            p_prob_away_win   IN NUMBER DEFAULT NULL,
                            p_exp_home_goals  IN NUMBER DEFAULT NULL,
                            p_exp_away_goals  IN NUMBER DEFAULT NULL,
                            p_exp_total_cards IN NUMBER DEFAULT NULL);

END tis_ml_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_ml_pkg AS

  FUNCTION register_model(p_model_name    IN VARCHAR2,
                          p_target        IN VARCHAR2,
                          p_algorithm     IN VARCHAR2,
                          p_features      IN VARCHAR2,
                          p_train_from    IN DATE,
                          p_train_to      IN DATE,
                          p_test_from     IN DATE,
                          p_test_to       IN DATE,
                          p_training_rows IN NUMBER,
                          p_test_rows     IN NUMBER,
                          p_accuracy      IN NUMBER,
                          p_log_loss      IN NUMBER,
                          p_mae           IN NUMBER,
                          p_activate      IN VARCHAR2 DEFAULT 'N') RETURN NUMBER IS
    v_user NUMBER := tis_security_pkg.authorize('RUN_MODELS');
    v_id   model_versions.model_id%TYPE;
  BEGIN
    IF UPPER(p_target) NOT IN ('MATCH_RESULT', 'TOTAL_GOALS', 'TOTAL_CARDS') THEN
      tis_security_pkg.raise_error(20003, 'unknown target "' || p_target || '"');
    END IF;
    IF p_train_to IS NULL OR p_test_from IS NULL OR p_test_from <= p_train_to THEN
      tis_security_pkg.raise_error(20003, 'the test period must start after the training period ends '
        || '(train to ' || TO_CHAR(p_train_to, 'YYYY-MM-DD') || ', test from '
        || TO_CHAR(p_test_from, 'YYYY-MM-DD') || '): no information from the future');
    END IF;
    IF UPPER(p_target) = 'MATCH_RESULT' AND (p_accuracy IS NULL OR p_log_loss IS NULL) THEN
      tis_security_pkg.raise_error(20003, 'a MATCH_RESULT model must report its test accuracy and log-loss');
    END IF;
    IF UPPER(p_target) IN ('TOTAL_GOALS', 'TOTAL_CARDS') AND p_mae IS NULL THEN
      tis_security_pkg.raise_error(20003, 'a ' || UPPER(p_target) || ' model must report its test MAE');
    END IF;
    IF NVL(p_training_rows, 0) <= 0 OR NVL(p_test_rows, 0) <= 0 THEN
      tis_security_pkg.raise_error(20003, 'training and test row counts must be positive');
    END IF;

    IF UPPER(p_activate) = 'Y' THEN
      UPDATE model_versions SET is_active = 'N' WHERE target = UPPER(p_target) AND is_active = 'Y';
    END IF;
    INSERT INTO model_versions (model_name, target, algorithm, features, train_from, train_to,
                                test_from, test_to, training_rows, test_rows, accuracy, log_loss, mae, is_active)
    VALUES (SUBSTR(p_model_name, 1, 60), UPPER(p_target), SUBSTR(p_algorithm, 1, 80), SUBSTR(p_features, 1, 1000),
            p_train_from, p_train_to, p_test_from, p_test_to, p_training_rows, p_test_rows,
            ROUND(p_accuracy, 4), ROUND(p_log_loss, 5), ROUND(p_mae, 4),
            CASE WHEN UPPER(p_activate) = 'Y' THEN 'Y' ELSE 'N' END)
    RETURNING model_id INTO v_id;
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      tis_security_pkg.raise_error(20003, 'a model named "' || p_model_name || '" already exists');
  END register_model;

  PROCEDURE save_prediction(p_match_id        IN NUMBER,
                            p_model_id        IN NUMBER,
                            p_prob_home_win   IN NUMBER DEFAULT NULL,
                            p_prob_draw       IN NUMBER DEFAULT NULL,
                            p_prob_away_win   IN NUMBER DEFAULT NULL,
                            p_exp_home_goals  IN NUMBER DEFAULT NULL,
                            p_exp_away_goals  IN NUMBER DEFAULT NULL,
                            p_exp_total_cards IN NUMBER DEFAULT NULL) IS
    v_user NUMBER := tis_security_pkg.authorize('RUN_MODELS');
    v_n    NUMBER;
    v_h    NUMBER := ROUND(p_prob_home_win, 4);
    v_d    NUMBER := ROUND(p_prob_draw, 4);
    v_a    NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_n FROM matches WHERE match_id = p_match_id;
    IF v_n = 0 THEN
      tis_security_pkg.raise_error(20003, 'match ' || NVL(TO_CHAR(p_match_id), 'NULL') || ' does not exist');
    END IF;
    SELECT COUNT(*) INTO v_n FROM model_versions WHERE model_id = p_model_id;
    IF v_n = 0 THEN
      tis_security_pkg.raise_error(20003, 'model ' || NVL(TO_CHAR(p_model_id), 'NULL') || ' does not exist');
    END IF;
    IF p_prob_home_win IS NOT NULL THEN
      IF ABS(p_prob_home_win + p_prob_draw + p_prob_away_win - 1) > 0.001 THEN
        tis_security_pkg.raise_error(20003, 'win/draw/loss probabilities must add up to 1 (got '
          || ROUND(p_prob_home_win + p_prob_draw + p_prob_away_win, 4) || ')');
      END IF;
      v_a := 1 - v_h - v_d;            -- rounding to 4 decimals must not break "sum = 1"
    END IF;

    MERGE INTO match_predictions p
    USING (SELECT p_match_id AS match_id, p_model_id AS model_id FROM dual) s
    ON (p.match_id = s.match_id AND p.model_id = s.model_id)
    WHEN MATCHED THEN UPDATE SET
      prob_home_win = v_h, prob_draw = v_d, prob_away_win = v_a,
      exp_home_goals = ROUND(p_exp_home_goals, 2), exp_away_goals = ROUND(p_exp_away_goals, 2),
      exp_total_cards = ROUND(p_exp_total_cards, 2), predicted_at = SYSTIMESTAMP
    WHEN NOT MATCHED THEN INSERT
      (match_id, model_id, prob_home_win, prob_draw, prob_away_win, exp_home_goals, exp_away_goals, exp_total_cards)
    VALUES (p_match_id, p_model_id, v_h, v_d, v_a, ROUND(p_exp_home_goals, 2), ROUND(p_exp_away_goals, 2),
            ROUND(p_exp_total_cards, 2));
  END save_prediction;

END tis_ml_pkg;
/

SHOW ERRORS PACKAGE tis_ml_pkg
SHOW ERRORS PACKAGE BODY tis_ml_pkg

GRANT SELECT  ON v_ml_matches TO tis_app_role;
GRANT EXECUTE ON tis_ml_pkg   TO tis_app_role;

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('V_ML_MATCHES', 'TIS_ML_PKG') ORDER BY object_type, object_name;

SELECT COUNT(*) AS matches, COUNT(odds_home) AS with_odds, COUNT(total_yellows) AS with_cards,
       MIN(match_date) AS first_match, MAX(match_date) AS last_match
FROM   v_ml_matches;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_ml_pkg.sql ===

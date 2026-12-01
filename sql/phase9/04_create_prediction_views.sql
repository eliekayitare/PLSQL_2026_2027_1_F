-- =====================================================================
-- Tactical Intelligence System
-- Phase 9 / Task 9.3b : read-only views of the models and predictions
--
--   V_MODEL_VERSIONS     every registered model with its honest test metrics
--   V_MATCH_PREDICTIONS  one row per predicted match: the latest prediction
--                        of each target (result, goals, cards) side by side
--                        with the bookmakers' implied probabilities and -
--                        once the match is played - what really happened
--
-- TACTICAL_APP (predictions script, Streamlit) may SELECT them; it still
-- cannot read or change MODEL_VERSIONS / MATCH_PREDICTIONS directly:
-- writing goes only through TIS_ML_PKG (ADMIN signed in).
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase9/04_create_prediction_views.sql
--     SQL> @sql/tests/test_prediction_views.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A22
COLUMN object_type FORMAT A10
COLUMN table_name  FORMAT A22
COLUMN grantee     FORMAT A14
COLUMN privilege   FORMAT A10
COLUMN model_name  FORMAT A28
COLUMN target      FORMAT A13

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase9/phase9_step04_prediction_views.txt

CREATE OR REPLACE VIEW v_model_versions AS
SELECT model_id, model_name, target, algorithm, features, trained_at,
       train_from, train_to, test_from, test_to, training_rows, test_rows,
       accuracy, log_loss, mae, is_active
FROM   model_versions;

COMMENT ON TABLE v_model_versions IS 'Registered prediction models with their held-out test metrics (read-only)';

CREATE OR REPLACE VIEW v_match_predictions AS
WITH latest AS (
  -- the most recent prediction of each target for each match
  SELECT p.*, mv.target,
         ROW_NUMBER() OVER (PARTITION BY p.match_id, mv.target
                            ORDER BY p.predicted_at DESC, p.prediction_id DESC) AS rn
  FROM   match_predictions p
  JOIN   model_versions mv ON mv.model_id = p.model_id
),
per_match AS (
  SELECT match_id,
         MAX(CASE WHEN target = 'MATCH_RESULT' THEN model_id END)        AS result_model_id,
         MAX(CASE WHEN target = 'MATCH_RESULT' THEN prob_home_win END)   AS prob_home_win,
         MAX(CASE WHEN target = 'MATCH_RESULT' THEN prob_draw END)       AS prob_draw,
         MAX(CASE WHEN target = 'MATCH_RESULT' THEN prob_away_win END)   AS prob_away_win,
         MAX(CASE WHEN target = 'TOTAL_GOALS'  THEN model_id END)        AS goals_model_id,
         MAX(CASE WHEN target = 'TOTAL_GOALS'  THEN exp_home_goals END)  AS exp_home_goals,
         MAX(CASE WHEN target = 'TOTAL_GOALS'  THEN exp_away_goals END)  AS exp_away_goals,
         MAX(CASE WHEN target = 'TOTAL_CARDS'  THEN model_id END)        AS cards_model_id,
         MAX(CASE WHEN target = 'TOTAL_CARDS'  THEN exp_total_cards END) AS exp_total_cards,
         MAX(predicted_at)                                               AS predicted_at
  FROM   latest WHERE rn = 1
  GROUP  BY match_id
),
market AS (
  -- bookmakers' implied probabilities with their margin removed
  -- market average: 'AVG' (pre-match) when present, else 'AVGC' (closing)
  SELECT match_id,
         (1 / home_odds) / (1 / home_odds + 1 / draw_odds + 1 / away_odds) AS mkt_home,
         (1 / draw_odds) / (1 / home_odds + 1 / draw_odds + 1 / away_odds) AS mkt_draw,
         (1 / away_odds) / (1 / home_odds + 1 / draw_odds + 1 / away_odds) AS mkt_away
  FROM  (SELECT o.*, ROW_NUMBER() OVER (PARTITION BY o.match_id ORDER BY o.bookmaker) AS rn
         FROM   match_odds o WHERE o.bookmaker IN ('AVG', 'AVGC'))
  WHERE  rn = 1
)
SELECT m.match_id, m.match_date, m.kickoff_time, m.match_status,
       c.country, c.competition_name, se.season_label,
       h.team_name AS home_team, a.team_name AS away_team,
       pm.prob_home_win, pm.prob_draw, pm.prob_away_win,
       CASE GREATEST(pm.prob_home_win, pm.prob_draw, pm.prob_away_win)
         WHEN pm.prob_home_win THEN 'H' WHEN pm.prob_draw THEN 'D' WHEN pm.prob_away_win THEN 'A'
       END                                                  AS predicted_result,
       pm.exp_home_goals, pm.exp_away_goals,
       pm.exp_home_goals + pm.exp_away_goals                AS exp_total_goals,
       pm.exp_total_cards,
       ROUND(mk.mkt_home, 4) AS market_home, ROUND(mk.mkt_draw, 4) AS market_draw,
       ROUND(mk.mkt_away, 4) AS market_away,
       CASE GREATEST(mk.mkt_home, mk.mkt_draw, mk.mkt_away)
         WHEN mk.mkt_home THEN 'H' WHEN mk.mkt_draw THEN 'D' WHEN mk.mkt_away THEN 'A'
       END                                                  AS market_pick,
       -- what really happened (NULL while the match is still SCHEDULED)
       m.home_goals, m.away_goals, m.result,
       (SELECT SUM(s.yellow_cards + s.red_cards) FROM match_team_stats s
        WHERE  s.match_id = m.match_id HAVING COUNT(*) = 2) AS actual_cards,
       pm.result_model_id, pm.goals_model_id, pm.cards_model_id, pm.predicted_at
FROM   per_match pm
JOIN   matches m      ON m.match_id = pm.match_id
JOIN   competitions c ON c.competition_id = m.competition_id
JOIN   seasons se     ON se.season_id = m.season_id
JOIN   teams h        ON h.team_id = m.home_team_id
JOIN   teams a        ON a.team_id = m.away_team_id
LEFT   JOIN market mk ON mk.match_id = m.match_id;

COMMENT ON TABLE v_match_predictions IS
  'Latest prediction per target for each predicted match, next to the market''s implied probabilities and the real outcome';

GRANT SELECT ON v_model_versions    TO tis_app_role;
GRANT SELECT ON v_match_predictions TO tis_app_role;

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('V_MODEL_VERSIONS', 'V_MATCH_PREDICTIONS') ORDER BY object_name;

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  table_name IN ('V_MODEL_VERSIONS', 'V_MATCH_PREDICTIONS', 'MODEL_VERSIONS', 'MATCH_PREDICTIONS')
ORDER  BY table_name;

PROMPT --- the active models (registered in Task 9.2)
SELECT model_id, model_name, target, accuracy, log_loss, mae, is_active
FROM   v_model_versions ORDER BY model_id;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_prediction_views.sql ===

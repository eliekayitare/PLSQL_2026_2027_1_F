-- =====================================================================
-- Tactical Intelligence System
-- Tests for V_MODEL_VERSIONS / V_MATCH_PREDICTIONS (Phase 9 / Task 9.3b).
-- Test models are registered NOT active, predictions are saved through
-- TIS_ML_PKG as a signed-in test admin, and everything is ROLLED BACK.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_prediction_views.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase9/test_prediction_views.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_played NUMBER; v_sched NUMBER; v_active NUMBER; v_n NUMBER; v_txt VARCHAR2(400);
  v_r1 NUMBER; v_r2 NUMBER; v_g NUMBER; v_c NUMBER;
  v_pass PLS_INTEGER := 0;
  v_fail PLS_INTEGER := 0;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 54) || p_actual);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 54) || 'expected ' || p_expected || ', got ' || NVL(p_actual, 'NULL'));
    END IF;
  END;

  FUNCTION reg(p_name VARCHAR2, p_target VARCHAR2) RETURN NUMBER IS
  BEGIN
    RETURN tis_ml_pkg.register_model(p_name, p_target, 'TEST', 'TEST', DATE '2005-07-01', DATE '2024-06-30',
                                     DATE '2024-07-01', DATE '2026-06-30', 1000, 100,
                                     CASE WHEN p_target = 'MATCH_RESULT' THEN 0.5 END,
                                     CASE WHEN p_target = 'MATCH_RESULT' THEN 1.0 END,
                                     CASE WHEN p_target <> 'MATCH_RESULT' THEN 1.2 END, 'N');
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Prediction view tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ') ===');

  -- a real played Premier League match with statistics and market odds, and a real fixture
  SELECT m.match_id INTO v_played
  FROM   matches m JOIN competitions c ON c.competition_id = m.competition_id
  WHERE  c.fd_code = 'E0' AND m.match_status = 'PLAYED'
  AND    EXISTS (SELECT 1 FROM match_odds o WHERE o.match_id = m.match_id AND o.bookmaker = 'AVG')
  AND    (SELECT COUNT(*) FROM match_team_stats s WHERE s.match_id = m.match_id) = 2
  ORDER  BY m.match_date DESC, m.match_id DESC FETCH FIRST 1 ROW ONLY;
  SELECT MIN(match_id) INTO v_sched FROM matches WHERE match_status = 'SCHEDULED';
  SELECT COUNT(*) INTO v_active FROM model_versions WHERE is_active = 'Y';

  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST', 'ADMIN', c_hash);
  DBMS_SESSION.SET_IDENTIFIER('t_admin');
  v_r1 := reg('TEST result A', 'MATCH_RESULT');
  v_r2 := reg('TEST result B', 'MATCH_RESULT');
  v_g  := reg('TEST goals',    'TOTAL_GOALS');
  v_c  := reg('TEST cards',    'TOTAL_CARDS');

  -- one prediction per target model (as the predictions script does)
  tis_ml_pkg.save_prediction(v_played, v_r1, 0.5, 0.3, 0.2);
  tis_ml_pkg.save_prediction(v_played, v_g, p_exp_home_goals => 1.5, p_exp_away_goals => 1.0);
  tis_ml_pkg.save_prediction(v_played, v_c, p_exp_total_cards => 4.2);
  tis_ml_pkg.save_prediction(v_sched,  v_r1, 0.4, 0.3, 0.3);

  SELECT COUNT(*) INTO v_n FROM v_match_predictions WHERE match_id = v_played;
  expect_value('three targets -> ONE row per match',          TO_CHAR(v_n), '1');

  SELECT prob_home_win || '/' || prob_draw || '/' || prob_away_win || ' ' || predicted_result
         || ', goals ' || exp_total_goals || ', cards ' || exp_total_cards INTO v_txt
  FROM   v_match_predictions WHERE match_id = v_played;
  expect_value('probabilities, pick, goals and cards side by side', v_txt, '.5/.3/.2 H, goals 2.5, cards 4.2');

  SELECT CASE WHEN v.result = m.result AND v.home_goals = m.home_goals
               AND v.actual_cards = (SELECT SUM(yellow_cards + red_cards) FROM match_team_stats WHERE match_id = m.match_id)
              THEN 'matches the MATCHES row' ELSE 'differs' END INTO v_txt
  FROM   v_match_predictions v JOIN matches m ON m.match_id = v.match_id WHERE v.match_id = v_played;
  expect_value('real outcome shown for a played match',      v_txt, 'matches the MATCHES row');

  SELECT CASE WHEN ABS(market_home + market_draw + market_away - 1) <= 0.0003 THEN 'sum 1' ELSE 'sum ' ||
              (market_home + market_draw + market_away) END
         || ', pick ' || CASE WHEN market_pick = (SELECT CASE LEAST(home_odds, draw_odds, away_odds)
                                                          WHEN home_odds THEN 'H' WHEN draw_odds THEN 'D' ELSE 'A' END
                                                  FROM match_odds WHERE match_id = v_played AND bookmaker = 'AVG')
                                 THEN '= lowest odds' ELSE 'wrong' END INTO v_txt
  FROM   v_match_predictions WHERE match_id = v_played;
  expect_value('market probabilities: margin removed, favourite', v_txt, 'sum 1, pick = lowest odds');

  -- a newer model's prediction replaces the older one in the view
  tis_ml_pkg.save_prediction(v_played, v_r2, 0.2, 0.3, 0.5);
  SELECT predicted_result || ' by model ' || CASE result_model_id WHEN v_r2 THEN 'B' ELSE 'A' END INTO v_txt
  FROM   v_match_predictions WHERE match_id = v_played;
  expect_value('latest prediction of a target is the one shown', v_txt, 'A by model B');

  SELECT match_status || ', result ' || NVL(result, '-') || ', pick ' || predicted_result INTO v_txt
  FROM   v_match_predictions WHERE match_id = v_sched;
  expect_value('fixture: predicted, no result yet',          v_txt, 'SCHEDULED, result -, pick H');

  SELECT COUNT(*) INTO v_n FROM model_versions WHERE is_active = 'Y';
  expect_value('test models registered inactive: active unchanged', TO_CHAR(v_n), TO_CHAR(v_active));
  SELECT COUNT(*) INTO v_n FROM v_model_versions WHERE model_id IN (v_r1, v_r2, v_g, v_c);
  expect_value('V_MODEL_VERSIONS lists registered models',    TO_CHAR(v_n), '4');

  DBMS_SESSION.CLEAR_IDENTIFIER;
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

SELECT (SELECT COUNT(*) FROM match_predictions) AS predictions,
       (SELECT COUNT(*) FROM model_versions WHERE is_active = 'Y') AS active_models,
       NVL(SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER'), '(none)') AS identifier
FROM   dual;

SPOOL OFF

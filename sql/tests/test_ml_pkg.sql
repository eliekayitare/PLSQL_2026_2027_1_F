-- =====================================================================
-- Tactical Intelligence System
-- Tests for TIS_ML_PKG (Phase 9 / Task 9.1). Everything is ROLLED BACK.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_ml_pkg.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase9/test_ml_pkg.txt

DECLARE
  c_hash CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_team NUMBER; v_m1 NUMBER; v_m2 NUMBER;
  v_match NUMBER; v_n NUMBER; v_txt VARCHAR2(400);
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

  PROCEDURE expect_error(p_test VARCHAR2, p_user VARCHAR2, p_code PLS_INTEGER, p_call VARCHAR2) IS
  BEGIN
    DBMS_SESSION.SET_IDENTIFIER(p_user);
    EXECUTE IMMEDIATE 'DECLARE x NUMBER; BEGIN ' || p_call || '; END;';
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 54) || 'ACCEPTED (should be ORA' || p_code || ')');
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = p_code THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 54) || SUBSTR(SQLERRM, 1, 120));
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 54) || 'expected ORA' || p_code || ', got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  FUNCTION reg(p_name VARCHAR2, p_target VARCHAR2, p_train_to VARCHAR2, p_test_from VARCHAR2,
               p_acc VARCHAR2, p_ll VARCHAR2, p_mae VARCHAR2, p_active VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'x := tis_ml_pkg.register_model(''' || p_name || ''', ''' || p_target || ''', ''TEST algorithm'', ''TEST features'','
        || ' DATE ''2005-07-01'', DATE ''' || p_train_to || ''', DATE ''' || p_test_from || ''', DATE ''2026-06-30'','
        || ' 1000, 100, ' || p_acc || ', ' || p_ll || ', ' || p_mae || ', ''' || p_active || ''')';
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== TIS_ML_PKG tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ') ===');

  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_team;
  INSERT INTO app_users (username, full_name, role_code, password_hash) VALUES ('t_admin', 'TEST', 'ADMIN', c_hash);
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id) VALUES ('t_coach', 'TEST', 'COACH', c_hash, v_team);
  SELECT MAX(match_id) INTO v_match FROM matches;          -- any real match (prediction rows are rolled back)

  -- the view
  SELECT (SELECT COUNT(*) FROM v_ml_matches) - (SELECT COUNT(*) FROM matches) INTO v_n FROM dual;
  expect_value('V_ML_MATCHES: one row per match (no doubles)', TO_CHAR(v_n), '0');
  SELECT COUNT(*) INTO v_n FROM v_ml_matches WHERE odds_home IS NOT NULL AND odds_home <= 1;
  expect_value('V_ML_MATCHES: no impossible odds',            TO_CHAR(v_n), '0');

  -- registering models
  expect_error('coach cannot register models',  't_coach', -20002, reg('TEST m0', 'MATCH_RESULT', '2024-06-30', '2024-07-01', '0.5', '1.0', 'NULL', 'N'));
  expect_error('test period inside training (leakage)', 't_admin', -20003, reg('TEST leak', 'MATCH_RESULT', '2024-06-30', '2024-01-01', '0.5', '1.0', 'NULL', 'N'));
  expect_error('result model without log-loss', 't_admin', -20003, reg('TEST noll', 'MATCH_RESULT', '2024-06-30', '2024-07-01', '0.5', 'NULL', 'NULL', 'N'));
  expect_error('goals model without MAE',       't_admin', -20003, reg('TEST nomae', 'TOTAL_GOALS', '2024-06-30', '2024-07-01', 'NULL', 'NULL', 'NULL', 'N'));
  DBMS_SESSION.SET_IDENTIFIER('t_admin');
  v_m1 := tis_ml_pkg.register_model('TEST result v1', 'MATCH_RESULT', 'TEST', 'TEST', DATE '2005-07-01', DATE '2024-06-30',
                                    DATE '2024-07-01', DATE '2026-06-30', 1000, 100, 0.5, 1.0, NULL, 'Y');
  v_m2 := tis_ml_pkg.register_model('TEST result v2', 'MATCH_RESULT', 'TEST', 'TEST', DATE '2005-07-01', DATE '2024-06-30',
                                    DATE '2024-07-01', DATE '2026-06-30', 1000, 100, 0.52, 0.99, NULL, 'Y');
  SELECT LISTAGG(model_name || '=' || is_active, ' ') WITHIN GROUP (ORDER BY model_id) INTO v_txt
  FROM   model_versions WHERE model_id IN (v_m1, v_m2);
  expect_value('activating v2 retires v1 (one active per target)', v_txt, 'TEST result v1=N TEST result v2=Y');
  expect_error('same model name twice',         't_admin', -20003, reg('TEST result v1', 'MATCH_RESULT', '2024-06-30', '2024-07-01', '0.5', '1.0', 'NULL', 'N'));

  -- saving predictions
  expect_error('probabilities adding up to 1.1', 't_admin', -20003,
               'tis_ml_pkg.save_prediction(' || v_match || ', ' || v_m2 || ', 0.5, 0.3, 0.3)');
  expect_error('unknown match',                  't_admin', -20003,
               'tis_ml_pkg.save_prediction(-1, ' || v_m2 || ', 0.5, 0.3, 0.2)');
  DBMS_SESSION.SET_IDENTIFIER('t_admin');
  tis_ml_pkg.save_prediction(v_match, v_m2, 1/3, 1/3, 1/3, 1.456, 1.104, 4.25);
  SELECT prob_home_win || '/' || prob_draw || '/' || prob_away_win || ' goals ' || exp_home_goals || '-' || exp_away_goals
         || ' cards ' || exp_total_cards INTO v_txt
  FROM   match_predictions WHERE match_id = v_match AND model_id = v_m2;
  expect_value('thirds rounded, still summing exactly to 1',  v_txt, '.3333/.3333/.3334 goals 1.46-1.1 cards 4.25');
  tis_ml_pkg.save_prediction(v_match, v_m2, 0.5, 0.3, 0.2);
  SELECT COUNT(*) || ' row, home ' || MAX(prob_home_win) INTO v_txt
  FROM   match_predictions WHERE match_id = v_match AND model_id = v_m2;
  expect_value('saving again replaces, no duplicate',         v_txt, '1 row, home .5');
  expect_error('coach cannot save predictions', 't_coach', -20002,
               'tis_ml_pkg.save_prediction(' || v_match || ', ' || v_m2 || ', 0.5, 0.3, 0.2)');

  DBMS_SESSION.CLEAR_IDENTIFIER;
  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

SELECT (SELECT COUNT(*) FROM model_versions) AS models, (SELECT COUNT(*) FROM match_predictions) AS predictions,
       NVL(SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER'), '(none)') AS identifier
FROM   dual;

SPOOL OFF

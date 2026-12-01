-- =====================================================================
-- Tactical Intelligence System
-- Tests: a results load COMPLETES a scheduled fixture (Phase 9 / Task 9.3c)
-- Everything is ROLLED BACK.
--
-- A test FOOTBALL_DATA run stages three rows for file 2627/E0.csv:
--   line 2  the result of a REAL scheduled Premier League fixture
--   line 3  a match that is already PLAYED          -> ALREADY_LOADED
--   line 4  a brand-new match (not scheduled)        -> new PLAYED match
-- and the real ETL_LOAD_PKG.load_fd_matches loads them.
--
-- Run AS TACTICAL_ADMIN, from the project folder, with no FOOTBALL_DATA
-- run RUNNING (run it BEFORE staging new results):
--     SQL> @sql/tests/test_complete_fixtures.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase9/test_complete_fixtures.txt

DECLARE
  c_file CONSTANT VARCHAR2(40) := 'football_data/2627/E0.csv';
  c_sha  CONSTANT VARCHAR2(64) := RPAD('cd', 64, '0');
  v_run NUMBER; v_fix NUMBER; v_preds NUMBER; v_sched NUMBER; v_n NUMBER; v_txt VARCHAR2(400);
  v_fix_date DATE; v_fix_home VARCHAR2(100); v_fix_away VARCHAR2(100);
  v_pl_date DATE;  v_pl_home VARCHAR2(100);  v_pl_away VARCHAR2(100);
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

  PROCEDURE stage(p_line NUMBER, p_date DATE, p_home VARCHAR2, p_away VARCHAR2,
                  p_hg NUMBER, p_ag NUMBER, p_res VARCHAR2) IS
  BEGIN
    INSERT INTO stg_fd_matches (run_id, source_file, source_line, raw_record, div, match_date, kickoff_time,
                                home_team, away_team, fthg, ftag, ftr, hthg, htag, htr, referee,
                                hs, as_, hst, ast, hf, af, hc, ac, hy, ay, hr, ar,
                                b365h, b365d, b365a, avgh, avgd, avga)
    VALUES (v_run, c_file, p_line, 'TEST,E0,' || TO_CHAR(p_date, 'DD/MM/YYYY') || ',' || p_home || ',' || p_away,
            'E0', TO_CHAR(p_date, 'DD/MM/YYYY'), '16:30', p_home, p_away,
            TO_CHAR(p_hg), TO_CHAR(p_ag), p_res, '0', '0', 'D', NULL,
            '13', '15', '5', '5', '10', '12', '6', '4', '2', '3', '0', '0',
            '2.20', '3.50', '3.30', '2.25', '3.45', '3.20');
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Complete-fixture tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ') ===');

  -- a real scheduled Premier League fixture that has predictions
  SELECT m.match_id, m.match_date, hm.source_name, am.source_name
  INTO   v_fix, v_fix_date, v_fix_home, v_fix_away
  FROM   matches m JOIN competitions c ON c.competition_id = m.competition_id
  JOIN   team_name_map hm ON hm.team_id = m.home_team_id AND hm.source = 'FOOTBALL_DATA' AND hm.country = c.country
  JOIN   team_name_map am ON am.team_id = m.away_team_id AND am.source = 'FOOTBALL_DATA' AND am.country = c.country
  WHERE  c.fd_code = 'E0' AND m.match_status = 'SCHEDULED'
  AND    EXISTS (SELECT 1 FROM match_predictions p WHERE p.match_id = m.match_id)
  ORDER  BY m.match_id, hm.source_name, am.source_name FETCH FIRST 1 ROW ONLY;
  -- a real played Premier League match
  SELECT m.match_date, hm.source_name, am.source_name INTO v_pl_date, v_pl_home, v_pl_away
  FROM   matches m JOIN competitions c ON c.competition_id = m.competition_id
  JOIN   team_name_map hm ON hm.team_id = m.home_team_id AND hm.source = 'FOOTBALL_DATA' AND hm.country = c.country
  JOIN   team_name_map am ON am.team_id = m.away_team_id AND am.source = 'FOOTBALL_DATA' AND am.country = c.country
  WHERE  c.fd_code = 'E0' AND m.match_status = 'PLAYED' AND m.match_date >= DATE '2026-07-01'
  ORDER  BY m.match_date DESC, m.match_id DESC, hm.source_name, am.source_name FETCH FIRST 1 ROW ONLY;
  SELECT COUNT(*) INTO v_preds FROM match_predictions WHERE match_id = v_fix;
  SELECT COUNT(*) INTO v_sched FROM matches WHERE match_status = 'SCHEDULED';
  DBMS_OUTPUT.PUT_LINE('fixture ' || v_fix || ': ' || v_fix_home || ' v ' || v_fix_away || ' ('
                       || TO_CHAR(v_fix_date, 'YYYY-MM-DD') || '), ' || v_preds || ' predictions');

  v_run := etl_control_pkg.start_run('FOOTBALL_DATA', 'TEST');
  stage(2, v_fix_date, v_fix_home, v_fix_away, 2, 2, 'D');
  stage(3, v_pl_date, v_pl_home, v_pl_away, 1, 0, 'H');
  stage(4, DATE '2027-05-16', v_fix_away, v_fix_home, 1, 0, 'H');
  etl_control_pkg.register_file(v_run, c_file, c_sha, 1000, 3);
  etl_load_pkg.load_fd_matches(v_run);

  SELECT status || ': ' || rows_read || ' = ' || rows_loaded || ' + ' || rows_rejected INTO v_txt
  FROM   etl_runs WHERE run_id = v_run;
  expect_value('run closed and balanced',                     v_txt, 'SUCCESS: 3 = 2 + 1');
  SELECT LISTAGG(source_line || ' ' || reason_code, ', ') WITHIN GROUP (ORDER BY source_line) INTO v_txt
  FROM   rejected_records WHERE run_id = v_run;
  expect_value('an already PLAYED match is still ALREADY_LOADED', v_txt, '3 ALREADY_LOADED');

  SELECT match_status || ' ' || home_goals || '-' || away_goals || ' ' || result || ', ' || kickoff_time INTO v_txt
  FROM   matches WHERE match_id = v_fix;
  expect_value('the fixture itself is completed (same match_id)', v_txt, 'PLAYED 2-2 D, 16:30');
  SELECT COUNT(*) INTO v_n FROM matches m JOIN matches f ON f.match_id = v_fix
  WHERE  m.competition_id = f.competition_id AND m.match_date = f.match_date
  AND    m.home_team_id = f.home_team_id AND m.away_team_id = f.away_team_id;
  expect_value('no second match created for it',              TO_CHAR(v_n), '1');

  SELECT COUNT(*) INTO v_n FROM match_predictions WHERE match_id = v_fix;
  expect_value('its predictions stay linked to it',           TO_CHAR(v_n), TO_CHAR(v_preds));
  SELECT result || ', cards ' || actual_cards || ', ' || CASE WHEN prob_home_win IS NOT NULL THEN 'prediction kept' END
  INTO   v_txt FROM v_match_predictions WHERE match_id = v_fix;
  expect_value('V_MATCH_PREDICTIONS: prediction next to result', v_txt, 'D, cards 5, prediction kept');

  SELECT COUNT(*) || ' rows, AVG home ' || TO_CHAR(MAX(CASE bookmaker WHEN 'AVG' THEN home_odds END), 'FM0.00')
  INTO   v_txt FROM match_odds WHERE match_id = v_fix;
  expect_value('odds merged (no duplicate key), prices updated', v_txt, '2 rows, AVG home 2.25');
  SELECT COUNT(*) INTO v_n FROM match_team_stats WHERE match_id = v_fix;
  expect_value('its team statistics loaded',                  TO_CHAR(v_n), '2');

  SELECT COUNT(*) INTO v_n FROM matches m
  WHERE  m.etl_run_id = v_run AND m.match_date = DATE '2027-05-16' AND m.match_status = 'PLAYED';
  expect_value('a new match is still inserted',               TO_CHAR(v_n), '1');
  SELECT COUNT(*) INTO v_n FROM matches WHERE match_status = 'SCHEDULED';
  expect_value('other fixtures stay SCHEDULED',               TO_CHAR(v_n), TO_CHAR(v_sched - 1));

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

SELECT (SELECT COUNT(*) FROM matches WHERE match_status = 'SCHEDULED') AS scheduled,
       (SELECT COUNT(*) FROM match_predictions)                         AS predictions,
       (SELECT COUNT(*) FROM etl_runs WHERE status = 'RUNNING')         AS running_runs
FROM   dual;

SPOOL OFF

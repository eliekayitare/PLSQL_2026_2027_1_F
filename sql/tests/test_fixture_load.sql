-- =====================================================================
-- Tactical Intelligence System
-- Tests for the fixture load (Phase 9 / Task 9.3a). Everything is ROLLED BACK.
--
-- A test run is staged with one row for every rule (valid fixtures,
-- an already played match, unknown team/competition, bad date, duplicate,
-- bad odds, missing team, same teams, bad time), loaded by the real
-- ETL_FIXTURES_PKG, and the outcome of every row is checked. Team names
-- come from real matches; the test rows are marked TEST.
--
-- Run AS TACTICAL_ADMIN, from the project folder, BEFORE staging real
-- fixtures (only one FD_FIXTURES run may be RUNNING at a time):
--     SQL> @sql/tests/test_fixture_load.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase9/test_fixture_load.txt

DECLARE
  c_sha CONSTANT VARCHAR2(64) := RPAD('ab', 64, '0');
  v_run  NUMBER; v_run2 NUMBER; v_n NUMBER; v_txt VARCHAR2(1000);
  v_m1   NUMBER;
  -- a real Premier League match (already PLAYED) and its football-data spellings
  v_pl_date DATE; v_pl_home VARCHAR2(100); v_pl_away VARCHAR2(100);
  -- a real Brazilian pair (calendar-year league)
  v_br_home VARCHAR2(100); v_br_away VARCHAR2(100);
  v_pass PLS_INTEGER := 0;
  v_fail PLS_INTEGER := 0;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 52) || p_actual);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 52) || 'expected ' || p_expected || ', got ' || NVL(p_actual, 'NULL'));
    END IF;
  END;

  PROCEDURE stage(p_run NUMBER, p_line NUMBER, p_div VARCHAR2, p_country VARCHAR2, p_league VARCHAR2,
                  p_date VARCHAR2, p_time VARCHAR2, p_home VARCHAR2, p_away VARCHAR2,
                  p_b365h VARCHAR2 DEFAULT '2.10', p_avgh VARCHAR2 DEFAULT '2.05') IS
  BEGIN
    INSERT INTO stg_fd_fixtures (run_id, source_file, source_line, raw_record, div, country, league,
                                 match_date, kickoff_time, home_team, away_team, referee,
                                 b365h, b365d, b365a, avgh, avgd, avga)
    VALUES (p_run, 'TEST/fixtures.csv', p_line,
            'TEST,' || p_div || p_country || ',' || p_date || ',' || p_time || ',' || p_home || ',' || p_away,
            p_div, p_country, p_league, p_date, p_time, p_home, p_away,
            CASE WHEN p_div IS NOT NULL THEN 'TEST Referee' END,
            p_b365h, '3.40', '3.50', p_avgh, '3.35', '3.45');
  END;

  FUNCTION fixture(p_line NUMBER) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT m.match_id INTO v
    FROM   stg_fd_fixtures s, matches m, competitions c, team_name_map h
    WHERE  s.run_id = v_run AND s.source_line = p_line
    AND    m.etl_run_id = v_run AND m.match_date = TO_DATE(s.match_date, 'DD/MM/YYYY')
    AND    c.competition_id = m.competition_id
    AND    h.team_id = m.home_team_id AND h.source = 'FOOTBALL_DATA' AND h.country = c.country
    AND    h.source_name = s.home_team;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Fixture load tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ') ===');

  -- real names: the latest played Premier League match, and a Brazilian pair
  SELECT m.match_date, hm.source_name, am.source_name INTO v_pl_date, v_pl_home, v_pl_away
  FROM   matches m JOIN competitions c ON c.competition_id = m.competition_id
  JOIN   team_name_map hm ON hm.team_id = m.home_team_id AND hm.source = 'FOOTBALL_DATA' AND hm.country = c.country
  JOIN   team_name_map am ON am.team_id = m.away_team_id AND am.source = 'FOOTBALL_DATA' AND am.country = c.country
  WHERE  c.fd_code = 'E0' AND m.match_status = 'PLAYED'
  ORDER  BY m.match_date DESC, m.match_id DESC, hm.source_name, am.source_name FETCH FIRST 1 ROW ONLY;
  SELECT hm.source_name, am.source_name INTO v_br_home, v_br_away
  FROM   matches m JOIN competitions c ON c.competition_id = m.competition_id
  JOIN   team_name_map hm ON hm.team_id = m.home_team_id AND hm.source = 'FOOTBALL_DATA' AND hm.country = c.country
  JOIN   team_name_map am ON am.team_id = m.away_team_id AND am.source = 'FOOTBALL_DATA' AND am.country = c.country
  WHERE  c.country = 'Brazil' AND c.competition_name = 'Serie A' AND m.match_status = 'PLAYED'
  ORDER  BY m.match_date DESC, m.match_id DESC, hm.source_name, am.source_name FETCH FIRST 1 ROW ONLY;
  DBMS_OUTPUT.PUT_LINE('using ' || v_pl_home || ' v ' || v_pl_away || ' (' || TO_CHAR(v_pl_date, 'YYYY-MM-DD')
                       || ') and ' || v_br_home || ' v ' || v_br_away);

  -- ---- run 1: one row per rule -------------------------------------------------
  v_run := etl_control_pkg.start_run('FD_FIXTURES', 'TEST');
  stage(v_run,  2, 'E0', NULL, NULL, '15/05/2027', '15:00', v_pl_away, v_pl_home);                  -- valid
  stage(v_run,  3, 'E0', NULL, NULL, TO_CHAR(v_pl_date, 'DD/MM/YYYY'), '15:00', v_pl_home, v_pl_away); -- played
  stage(v_run,  4, 'E0', NULL, NULL, '16/05/2027', '15:00', 'Nowhere FC TEST', v_pl_home);
  stage(v_run,  5, 'ZZ9', NULL, NULL, '16/05/2027', '15:00', v_pl_home, v_pl_away);
  stage(v_run,  6, 'E0', NULL, NULL, '31/02/2027', '15:00', v_pl_home, v_pl_away);
  stage(v_run,  7, 'E0', NULL, NULL, '15/05/2027', '15:00', v_pl_away, v_pl_home);                  -- = line 2
  stage(v_run,  8, 'E0', NULL, NULL, '22/05/2027', '15:00', v_pl_home, v_pl_away, p_b365h => '0.5'); -- bad odds
  stage(v_run,  9, NULL, 'Brazil', 'Serie A', '06/12/2026', '19:00', v_br_home, v_br_away);        -- valid, calendar year
  stage(v_run, 10, 'E0', NULL, NULL, '23/05/2027', '15:00', NULL, v_pl_away);
  stage(v_run, 11, 'E0', NULL, NULL, '23/05/2027', '15:00', v_pl_home, v_pl_home);
  stage(v_run, 12, 'E0', NULL, NULL, '23/05/2027', '25:99', v_pl_home, v_pl_away);
  etl_control_pkg.register_file(v_run, 'TEST/fixtures.csv', c_sha, 1000, 11);
  etl_fixtures_pkg.load_fd_fixtures(v_run);

  SELECT status || ': ' || rows_read || ' = ' || rows_loaded || ' + ' || rows_rejected INTO v_txt
  FROM   etl_runs WHERE run_id = v_run;
  expect_value('run closed and balanced (read = loaded + rejected)', v_txt, 'SUCCESS: 11 = 3 + 8');

  SELECT LISTAGG(source_line || ' ' || reason_code, ', ') WITHIN GROUP (ORDER BY source_line) INTO v_txt
  FROM   rejected_records WHERE run_id = v_run AND target_table = 'MATCHES';
  expect_value('every bad row rejected with its reason', v_txt,
               '3 ALREADY_PLAYED, 4 UNKNOWN_TEAM, 5 UNKNOWN_COMPETITION, 6 INVALID_DATE, 7 DUPLICATE_MATCH, '
               || '10 MISSING_KEY_FIELD, 11 SAME_TEAMS, 12 INVALID_TIME');

  SELECT LISTAGG(source_line || ' ' || reason_code, ', ') WITHIN GROUP (ORDER BY source_line) INTO v_txt
  FROM   rejected_records WHERE run_id = v_run AND target_table = 'MATCH_ODDS';
  expect_value('bad odds: only that bookmaker''s odds rejected', v_txt, '8 INVALID_ODDS');

  v_m1 := fixture(2);
  SELECT m.match_status || ', score ' || NVL(TO_CHAR(m.home_goals), '-') || ', season ' || se.start_year || '/'
         || se.end_year || ', ' || m.kickoff_time || ', ' || r.referee_name INTO v_txt
  FROM   matches m JOIN seasons se ON se.season_id = m.season_id LEFT JOIN referees r ON r.referee_id = m.referee_id
  WHERE  m.match_id = v_m1;
  expect_value('valid fixture -> SCHEDULED match, no score', v_txt,
               'SCHEDULED, score -, season 2026/2027, 15:00, TEST Referee');

  SELECT LISTAGG(bookmaker || ' ' || TO_CHAR(home_odds, 'FM0.00'), ', ') WITHIN GROUP (ORDER BY bookmaker) INTO v_txt
  FROM   match_odds WHERE match_id = v_m1;
  expect_value('its pre-match odds stored (Bet365 and average)', v_txt, 'AVG 2.05, B365 2.10');

  -- a local function cannot be called inside SQL (PLS-00231): call it first
  v_n := fixture(8);
  SELECT LISTAGG(bookmaker, ', ') WITHIN GROUP (ORDER BY bookmaker) INTO v_txt
  FROM   match_odds WHERE match_id = v_n;
  expect_value('bad-odds fixture still loaded, with the good odds', v_txt, 'AVG');

  v_n := fixture(9);
  SELECT se.start_year || '/' || se.end_year INTO v_txt
  FROM   matches m JOIN seasons se ON se.season_id = m.season_id WHERE m.match_id = v_n;
  expect_value('calendar-year league gets season 2026 (not 2026/27)', v_txt, '2026/2026');

  -- ---- where scheduled matches must (not) appear ----------------------------------
  SELECT match_status || ' ' || NVL(result, '-') INTO v_txt FROM v_ml_matches WHERE match_id = v_m1;
  expect_value('V_ML_MATCHES shows it as SCHEDULED, no result', v_txt, 'SCHEDULED -');
  SELECT COUNT(*) INTO v_n FROM v_team_matches WHERE match_id = v_m1;
  expect_value('league tables/form ignore it (not played)', TO_CHAR(v_n), '0');

  -- ---- run 2: the same fixture again, new kick-off time and prices --------------------
  v_run2 := etl_control_pkg.start_run('FD_FIXTURES', 'TEST');
  stage(v_run2, 2, 'E0', NULL, NULL, '15/05/2027', '17:30', v_pl_away, v_pl_home, p_avgh => '1.95');
  etl_control_pkg.register_file(v_run2, 'TEST/fixtures.csv', c_sha, 1000, 1);
  etl_fixtures_pkg.load_fd_fixtures(v_run2);
  SELECT COUNT(*) || ' match, ' || MAX(m.kickoff_time) || ', AVG ' || TO_CHAR(MAX(o.home_odds), 'FM0.00') INTO v_txt
  FROM   matches m JOIN match_odds o ON o.match_id = m.match_id AND o.bookmaker = 'AVG'
  WHERE  m.competition_id = (SELECT competition_id FROM matches WHERE match_id = v_m1)
  AND    m.match_date = DATE '2027-05-15' AND m.home_team_id = (SELECT home_team_id FROM matches WHERE match_id = v_m1);
  expect_value('reloading refreshes the fixture, never duplicates', v_txt, '1 match, 17:30, AVG 1.95');
  SELECT status || ': ' || rows_read || ' = ' || rows_loaded || ' + ' || rows_rejected INTO v_txt
  FROM   etl_runs WHERE run_id = v_run2;
  expect_value('second run balanced on its own rows only', v_txt, 'SUCCESS: 1 = 1 + 0');

  -- ---- a finished run cannot be loaded again ---------------------------------------
  BEGIN
    etl_fixtures_pkg.load_fd_fixtures(v_run);
    expect_value('loading a finished run is refused', 'accepted', 'ORA-20105');
  EXCEPTION WHEN OTHERS THEN
    expect_value('loading a finished run is refused', CASE WHEN SQLCODE = -20105 THEN 'ORA-20105' ELSE SQLERRM END, 'ORA-20105');
  END;

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

SELECT (SELECT COUNT(*) FROM etl_runs WHERE source = 'FD_FIXTURES') AS fixture_runs,
       (SELECT COUNT(*) FROM matches WHERE match_status = 'SCHEDULED') AS scheduled,
       (SELECT COUNT(*) FROM stg_fd_fixtures)                          AS staged
FROM   dual;

SPOOL OFF

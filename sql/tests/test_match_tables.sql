-- =====================================================================
-- Tactical Intelligence System
-- Tests for the match-data tables (sql/phase2/01_create_match_tables.sql)
--
-- Proves that the constraints reject bad data. Test rows are clearly
-- labelled 'TEST' and ROLLED BACK at the end: nothing is kept.
-- Re-runnable at any time (also after real data is loaded).
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_match_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase2/test_match_tables.txt

DECLARE
  v_comp  NUMBER;
  v_ssn   NUMBER;
  v_t1    NUMBER;
  v_t2    NUMBER;
  v_match NUMBER;
  v_pass  PLS_INTEGER := 0;
  v_fail  PLS_INTEGER := 0;

  -- p_expected = the constraint that MUST be the one that blocks the row.
  -- A test only passes if the right rule fired, not just any error.
  PROCEDURE expect_reject(p_test VARCHAR2, p_expected VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 40) || 'bad row was ACCEPTED');
  EXCEPTION
    WHEN OTHERS THEN
      IF INSTR(SQLERRM, '.' || p_expected || ')') > 0 THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 40) || 'blocked by ' || p_expected);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 40) || 'expected ' || p_expected
                             || ' but got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  PROCEDURE expect_accept(p_test VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 40) || 'accepted');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 40) || 'valid row REJECTED: ' || SUBSTR(SQLERRM, 1, 90));
  END;

  FUNCTION match_sql(p_home NUMBER, p_away NUMBER, p_hg VARCHAR2, p_ag VARCHAR2,
                     p_res VARCHAR2, p_status VARCHAR2 DEFAULT 'PLAYED',
                     p_date VARCHAR2 DEFAULT '2099-01-02') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id,'
        || ' home_goals, away_goals, result, match_status) VALUES ('
        || v_comp || ', ' || v_ssn || ', DATE ''' || p_date || ''', ' || p_home || ', ' || p_away || ', '
        || p_hg || ', ' || p_ag || ', ' || p_res || ', ''' || p_status || ''')';
  END;

  FUNCTION map_sql(p_country VARCHAR2, p_name VARCHAR2, p_team NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO team_name_map (source, country, source_name, team_id) VALUES '
        || '(''FOOTBALL_DATA'', ''' || p_country || ''', ''' || p_name || ''', ' || p_team || ')';
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Match-data constraint tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- Test fixtures (labelled TEST, removed by the ROLLBACK below)
  INSERT INTO competitions (fd_code, competition_name, country, tier)
  VALUES ('ZZTEST', 'TEST ONLY - rolled back', 'TEST', 1)
  RETURNING competition_id INTO v_comp;
  INSERT INTO seasons (season_label, start_year, end_year) VALUES ('2099/00', 2099, 2100)
  RETURNING season_id INTO v_ssn;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_t1;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_t2;

  -- Valid data must be ACCEPTED
  expect_accept('valid match 2-1, result H', match_sql(v_t1, v_t2, '2', '1', '''H''', p_date => '2099-01-01'));
  SELECT match_id INTO v_match FROM matches WHERE competition_id = v_comp;
  expect_accept('valid scheduled fixture (no score)', match_sql(v_t2, v_t1, 'NULL', 'NULL', 'NULL', 'SCHEDULED', '2099-01-09'));
  expect_accept('valid calendar season 2099',
    'INSERT INTO seasons (season_label, start_year, end_year) VALUES (''2099'', 2099, 2099)');
  expect_accept('valid team spelling',                   map_sql('TEST', 'Tst', v_t1));
  expect_accept('same spelling in another country',      map_sql('TEST2', 'Tst', v_t2));

  -- Invalid data must be REJECTED by the right constraint
  expect_reject('home team = away team',          'CK_MATCHES_TEAMS_DIFFER', match_sql(v_t1, v_t1, '1', '0', '''H'''));
  expect_reject('negative goals',                 'CK_MATCHES_HOME_GOALS',   match_sql(v_t1, v_t2, '-1', '0', '''A'''));
  expect_reject('result H but score 0-1',         'CK_MATCHES_RESULT_SCORE', match_sql(v_t1, v_t2, '0', '1', '''H'''));
  expect_reject('PLAYED match without a score',   'CK_MATCHES_STATUS_SCORE', match_sql(v_t1, v_t2, 'NULL', 'NULL', 'NULL'));
  expect_reject('SCHEDULED match with a score',   'CK_MATCHES_STATUS_SCORE', match_sql(v_t1, v_t2, '1', '1', '''D''', 'SCHEDULED'));
  expect_reject('duplicate fixture',              'UK_MATCHES_FIXTURE',      match_sql(v_t1, v_t2, '0', '0', '''D''', p_date => '2099-01-01'));
  expect_reject('unknown team (foreign key)',     'FK_MATCHES_AWAY_TEAM',    match_sql(v_t1, -1, '1', '0', '''H'''));
  expect_reject('half-time goals > full-time',    'CK_MATCHES_HT_HOME',
    'UPDATE matches SET ht_home_goals = 3 WHERE match_id = ' || v_match);
  expect_reject('kick-off time 25:00',            'CK_MATCHES_KICKOFF',
    'UPDATE matches SET kickoff_time = ''25:00'' WHERE match_id = ' || v_match);
  expect_reject('season label 2098/05 for 2098-99', 'CK_SEASONS_LABEL',
    'INSERT INTO seasons (season_label, start_year, end_year) VALUES (''2098/05'', 2098, 2099)');
  expect_reject('same team name twice in country', 'UK_TEAMS_NAME_COUNTRY',
    'INSERT INTO teams (team_name, country) VALUES (''TEST TEAM A'', ''TEST'')');
  -- separate statements on purpose: INSERT ALL gives both rows the SAME identity value
  expect_reject('same spelling mapped twice',     'UK_TEAM_NAME_MAP',        map_sql('TEST', 'Tst', v_t2));
  expect_reject('shots on target > shots',        'CK_MTS_SOT_LE_SHOTS',
    'INSERT INTO match_team_stats (match_id, team_id, is_home, shots, shots_on_target) VALUES ('
    || v_match || ', ' || v_t1 || ', ''Y'', 3, 5)');
  expect_accept('valid home stats row',
    'INSERT INTO match_team_stats (match_id, team_id, is_home, shots, shots_on_target) VALUES ('
    || v_match || ', ' || v_t1 || ', ''Y'', 10, 4)');
  expect_reject('second HOME stats row',          'UK_MTS_MATCH_SIDE',
    'INSERT INTO match_team_stats (match_id, team_id, is_home) VALUES (' || v_match || ', ' || v_t2 || ', ''Y'')');
  expect_reject('odds of 1.00',                   'CK_MATCH_ODDS_HOME',
    'INSERT INTO match_odds (match_id, bookmaker, home_odds, draw_odds, away_odds) VALUES ('
    || v_match || ', ''B365'', 1, 3.2, 4.5)');
  expect_reject('lower-case bookmaker code',      'CK_MATCH_ODDS_BOOKMAKER',
    'INSERT INTO match_odds (match_id, bookmaker, home_odds, draw_odds, away_odds) VALUES ('
    || v_match || ', ''b365'', 2, 3.2, 4.5)');

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind
SELECT COUNT(*) AS leftover_test_rows
FROM   (SELECT competition_id FROM competitions WHERE country = 'TEST'
        UNION ALL SELECT team_id FROM teams WHERE country IN ('TEST', 'TEST2')
        UNION ALL SELECT season_id FROM seasons WHERE start_year >= 2098);

SPOOL OFF

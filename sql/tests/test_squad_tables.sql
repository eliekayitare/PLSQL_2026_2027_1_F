-- =====================================================================
-- Tactical Intelligence System
-- Tests for the player and squad tables (sql/phase2/03_create_squad_tables.sql)
--
-- Each bad row breaks exactly ONE rule, and a test only passes if that
-- exact constraint (or unique index) blocks it. Test rows are labelled
-- TEST, use negative source ids, and are ROLLED BACK at the end.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_squad_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase2/test_squad_tables.txt

DECLARE
  c_hash  CONSTANT VARCHAR2(100) := 'pbkdf2_sha256$600000$TESTSALTTESTSALT$TESTHASHTESTHASHTESTHASHTESTHASH';
  v_comp   NUMBER;  v_ssn    NUMBER;
  v_t1     NUMBER;  v_t2     NUMBER;
  v_match  NUMBER;
  v_coach  NUMBER;  v_scout  NUMBER;
  v_p1     NUMBER;  v_p2     NUMBER;  v_p3 NUMBER;  v_p4 NUMBER;
  v_app    NUMBER;
  v_lineup NUMBER;
  v_pass   PLS_INTEGER := 0;
  v_fail   PLS_INTEGER := 0;

  PROCEDURE expect_reject(p_test VARCHAR2, p_expected VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_fail := v_fail + 1;
    DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 44) || 'bad row was ACCEPTED');
  EXCEPTION
    WHEN OTHERS THEN
      IF INSTR(SQLERRM, '.' || p_expected || ')') > 0 THEN
        v_pass := v_pass + 1;
        DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 44) || 'blocked by ' || p_expected);
      ELSE
        v_fail := v_fail + 1;
        DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 44) || 'expected ' || p_expected
                             || ' but got: ' || SUBSTR(SQLERRM, 1, 90));
      END IF;
  END;

  PROCEDURE expect_accept(p_test VARCHAR2, p_sql VARCHAR2) IS
  BEGIN
    EXECUTE IMMEDIATE p_sql;
    v_pass := v_pass + 1;
    DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 44) || 'accepted');
  EXCEPTION
    WHEN OTHERS THEN
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 44) || 'valid row REJECTED: ' || SUBSTR(SQLERRM, 1, 90));
  END;

  PROCEDURE expect_count(p_test VARCHAR2, p_sql VARCHAR2, p_expected NUMBER) IS
    v_n NUMBER;
  BEGIN
    EXECUTE IMMEDIATE p_sql INTO v_n;
    IF v_n = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 44) || 'count = ' || v_n);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 44) || 'expected ' || p_expected || ', got ' || v_n);
    END IF;
  END;

  FUNCTION player_sql(p_tm VARCHAR2, p_position VARCHAR2 DEFAULT 'ATTACK',
                      p_height VARCHAR2 DEFAULT '180') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO players (tm_player_id, full_name, date_of_birth, position, sub_position, height_cm) VALUES ('
        || p_tm || ', ''TEST PLAYER - rolled back'', DATE ''2000-01-01'', ''' || p_position
        || ''', ''Centre-Forward'', ' || p_height || ')';
  END;

  FUNCTION app_sql(p_player NUMBER, p_minutes VARCHAR2 DEFAULT '90', p_yellow VARCHAR2 DEFAULT '0',
                   p_goals VARCHAR2 DEFAULT '0') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO player_appearances (match_id, player_id, team_id, started, minutes_played, goals, yellow_cards) VALUES ('
        || v_match || ', ' || p_player || ', ' || v_t1 || ', ''Y'', ' || p_minutes || ', ' || p_goals || ', ' || p_yellow || ')';
  END;

  FUNCTION event_sql(p_type VARCHAR2, p_card VARCHAR2 DEFAULT 'NULL', p_reason VARCHAR2 DEFAULT 'NULL',
                     p_minute VARCHAR2 DEFAULT '30', p_player_in VARCHAR2 DEFAULT 'NULL') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO match_events (match_id, team_id, player_id, player_in_id, event_minute, event_type,'
        || ' description_raw, card_type, card_reason) VALUES ('
        || v_match || ', ' || v_t1 || ', ' || v_p1 || ', ' || p_player_in || ', ' || p_minute || ', '''
        || p_type || ''', ''TEST event'', ' || p_card || ', ' || p_reason || ')';
  END;

  FUNCTION injury_sql(p_start VARCHAR2, p_end VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO injuries (player_id, injury_type, start_date, end_date, recorded_by) VALUES ('
        || v_p1 || ', ''TEST injury'', DATE ''' || p_start || ''', ' || p_end || ', ' || v_coach || ')';
  END;

  FUNCTION slot_sql(p_player NUMBER, p_starter VARCHAR2, p_slot VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO lineup_players (lineup_id, player_id, is_starter, slot_no) VALUES ('
        || v_lineup || ', ' || p_player || ', ''' || p_starter || ''', ' || p_slot || ')';
  END;

  FUNCTION lineup_sql(p_status VARCHAR2, p_match VARCHAR2, p_formation VARCHAR2 DEFAULT '4-2-3-1') RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO lineups (team_id, match_id, formation_code, status, created_by, confirmed_at) VALUES ('
        || v_t1 || ', ' || p_match || ', ''' || p_formation || ''', ''' || p_status || ''', ' || v_coach || ', '
        || CASE WHEN p_status = 'CONFIRMED' THEN 'SYSTIMESTAMP' ELSE 'NULL' END || ')';
  END;

  FUNCTION suspension_sql(p_reason VARCHAR2, p_banned VARCHAR2, p_served VARCHAR2, p_status VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN 'INSERT INTO suspensions (player_id, appearance_id, season_id, reason, matches_banned, matches_served, status)'
        || ' VALUES (' || v_p1 || ', ' || v_app || ', ' || v_ssn || ', ''' || p_reason || ''', '
        || p_banned || ', ' || p_served || ', ''' || p_status || ''')';
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Squad table tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS')
                       || ', user ' || USER || ') ===');

  -- ---- Test fixtures (labelled TEST, removed by the ROLLBACK) ------
  INSERT INTO competitions (fd_code, competition_name, country, tier)
  VALUES ('ZZTEST', 'TEST ONLY - rolled back', 'TEST', 1) RETURNING competition_id INTO v_comp;
  INSERT INTO seasons (season_label, start_year, end_year) VALUES ('2099/00', 2099, 2100)
  RETURNING season_id INTO v_ssn;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM A', 'TEST') RETURNING team_id INTO v_t1;
  INSERT INTO teams (team_name, country) VALUES ('TEST TEAM B', 'TEST') RETURNING team_id INTO v_t2;
  INSERT INTO matches (competition_id, season_id, match_date, home_team_id, away_team_id, home_goals, away_goals, result)
  VALUES (v_comp, v_ssn, DATE '2099-01-01', v_t1, v_t2, 1, 0, 'H') RETURNING match_id INTO v_match;
  INSERT INTO app_users (username, full_name, role_code, password_hash, team_id)
  VALUES ('test_coach', 'TEST USER - rolled back', 'COACH', c_hash, v_t1) RETURNING user_id INTO v_coach;
  INSERT INTO app_users (username, full_name, role_code, password_hash)
  VALUES ('test_scout', 'TEST USER - rolled back', 'SCOUT', c_hash) RETURNING user_id INTO v_scout;

  -- ---- Seeded formations -------------------------------------------
  expect_count('11 formations seeded', 'SELECT COUNT(*) FROM formations', 11);
  expect_count('formations without exactly 11 slots',
    'SELECT COUNT(*) FROM (SELECT formation_code FROM formation_slots GROUP BY formation_code HAVING COUNT(*) <> 11)', 0);
  expect_count('formations without exactly 1 goalkeeper',
    'SELECT COUNT(*) FROM formations f WHERE (SELECT COUNT(*) FROM formation_slots s WHERE s.formation_code = f.formation_code'
    || ' AND s.sub_position = ''Goalkeeper'') <> 1', 0);

  -- ---- Players -----------------------------------------------------
  expect_accept('valid player', player_sql('-1'));
  SELECT player_id INTO v_p1 FROM players WHERE tm_player_id = -1;
  EXECUTE IMMEDIATE player_sql('-2'); SELECT player_id INTO v_p2 FROM players WHERE tm_player_id = -2;
  EXECUTE IMMEDIATE player_sql('-3'); SELECT player_id INTO v_p3 FROM players WHERE tm_player_id = -3;
  EXECUTE IMMEDIATE player_sql('-4'); SELECT player_id INTO v_p4 FROM players WHERE tm_player_id = -4;
  expect_reject('height 17 cm (real source error)',   'CK_PLAYERS_HEIGHT',   player_sql('-5', p_height => '17'));
  expect_reject('unknown position STRIKER',           'CK_PLAYERS_POSITION', player_sql('-6', p_position => 'STRIKER'));
  expect_reject('same Transfermarkt id twice',        'UK_PLAYERS_TM_ID',    player_sql('-1'));

  -- ---- Appearances -------------------------------------------------
  expect_accept('valid appearance (90 min, 1 yellow)', app_sql(v_p1, '90', '1'));
  SELECT appearance_id INTO v_app FROM player_appearances WHERE player_id = v_p1;
  expect_reject('121 minutes in one match',           'CK_APPEARANCES_MINUTES',  app_sql(v_p2, '121'));
  expect_reject('3 yellow cards in one match',        'CK_APPEARANCES_YELLOW',   app_sql(v_p2, '90', '3'));
  expect_reject('negative goals',                     'CK_APPEARANCES_GOALS',    app_sql(v_p2, '90', '0', '-1'));
  expect_reject('same player twice in one match',     'UK_APPEARANCES_MATCH_PLAYER', app_sql(v_p1));

  -- ---- Match events (parsed unstructured text) ---------------------
  expect_accept('valid yellow card, reason Foul',     event_sql('CARD', '''YELLOW''', '''Foul'''));
  expect_accept('valid substitution',                 event_sql('SUBSTITUTION', p_player_in => TO_CHAR(v_p2)));
  expect_reject('CARD event without card type',       'CK_MATCH_EVENTS_CARD_FIELDS', event_sql('CARD'));
  expect_reject('GOAL event with a card reason',      'CK_MATCH_EVENTS_CARD_FIELDS', event_sql('GOAL', p_reason => '''Foul'''));
  expect_reject('card type BLUE',                     'CK_MATCH_EVENTS_CARD_TYPE',   event_sql('CARD', '''BLUE'''));
  expect_reject('player coming on during a GOAL',     'CK_MATCH_EVENTS_PLAYER_IN',
                event_sql('GOAL', p_player_in => TO_CHAR(v_p2)));
  expect_reject('event in minute 150',                'CK_MATCH_EVENTS_MINUTE',      event_sql('GOAL', p_minute => '150'));

  -- ---- Suspensions -------------------------------------------------
  expect_accept('valid active suspension (1 match)',  suspension_sql('YELLOW_LIMIT', '1', '0', 'ACTIVE'));
  expect_reject('SERVED although 0 of 1 served',      'CK_SUSPENSIONS_STATUS_SERVED', suspension_sql('RED_CARD', '1', '0', 'SERVED'));
  expect_reject('unknown reason FIGHT',               'CK_SUSPENSIONS_REASON',        suspension_sql('FIGHT', '1', '0', 'ACTIVE'));

  -- ---- Injuries and fitness ----------------------------------------
  expect_accept('closed injury (history)',            injury_sql('2099-01-01', 'DATE ''2099-01-10'''));
  expect_accept('open injury',                        injury_sql('2099-02-01', 'NULL'));
  expect_reject('second open injury, same player',    'UX_INJURIES_ONE_OPEN',  injury_sql('2099-03-01', 'NULL'));
  expect_reject('injury ending before it starts',     'CK_INJURIES_END_DATE',  injury_sql('2099-04-10', 'DATE ''2099-04-01'''));
  expect_accept('valid fitness score 85',
    'INSERT INTO fitness_assessments (player_id, assessment_date, fitness_score, recorded_by) VALUES ('
    || v_p1 || ', DATE ''2099-01-05'', 85, ' || v_coach || ')');
  expect_reject('fitness 72.5 (not silently rounded)', 'CK_FITNESS_SCORE',
    'INSERT INTO fitness_assessments (player_id, assessment_date, fitness_score, recorded_by) VALUES ('
    || v_p1 || ', DATE ''2099-01-06'', 72.5, ' || v_coach || ')');
  expect_reject('fitness 101',                        'CK_FITNESS_SCORE',
    'INSERT INTO fitness_assessments (player_id, assessment_date, fitness_score, recorded_by) VALUES ('
    || v_p1 || ', DATE ''2099-01-07'', 101, ' || v_coach || ')');

  -- ---- Scout reports -----------------------------------------------
  expect_accept('valid scout grade 7',
    'INSERT INTO scout_reports (player_id, match_id, scout_id, grade) VALUES ('
    || v_p1 || ', ' || v_match || ', ' || v_scout || ', 7)');
  expect_reject('scout grade 11',                     'CK_SCOUT_REPORTS_GRADE',
    'INSERT INTO scout_reports (player_id, match_id, scout_id, grade) VALUES ('
    || v_p2 || ', ' || v_match || ', ' || v_scout || ', 11)');

  -- ---- Lineups -----------------------------------------------------
  expect_accept('valid draft lineup (no match yet)',  lineup_sql('DRAFT', 'NULL'));
  SELECT lineup_id INTO v_lineup FROM lineups WHERE team_id = v_t1 AND status = 'DRAFT';
  expect_accept('starter in slot 1',                  slot_sql(v_p1, 'Y', '1'));
  expect_accept('substitute without slot',            slot_sql(v_p2, 'N', 'NULL'));
  expect_accept('second substitute without slot',     slot_sql(v_p3, 'N', 'NULL'));
  expect_reject('second starter in slot 1',           'UX_LINEUP_PLAYERS_SLOT', slot_sql(v_p4, 'Y', '1'));
  expect_reject('starter without a slot',             'CK_LINEUP_PLAYERS_SLOT', slot_sql(v_p4, 'Y', 'NULL'));
  expect_reject('substitute given a slot',            'CK_LINEUP_PLAYERS_SLOT', slot_sql(v_p4, 'N', '2'));
  expect_reject('slot 12',                            'CK_LINEUP_PLAYERS_SLOT', slot_sql(v_p4, 'Y', '12'));
  expect_accept('valid confirmed lineup for a match', lineup_sql('CONFIRMED', TO_CHAR(v_match)));
  expect_reject('second confirmed lineup, same match', 'UX_LINEUPS_ONE_CONFIRMED', lineup_sql('CONFIRMED', TO_CHAR(v_match)));
  expect_reject('confirmed lineup without a match',   'CK_LINEUPS_CONFIRMED',     lineup_sql('CONFIRMED', 'NULL'));
  expect_reject('unknown formation 2-2-6',            'FK_LINEUPS_FORMATION',     lineup_sql('DRAFT', 'NULL', '2-2-6'));

  ROLLBACK;
  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. All test rows rolled back. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

-- Proof that nothing was left behind
SELECT (SELECT COUNT(*) FROM players)            AS players,
       (SELECT COUNT(*) FROM player_appearances) AS appearances,
       (SELECT COUNT(*) FROM injuries)           AS injuries,
       (SELECT COUNT(*) FROM lineups)            AS lineups,
       (SELECT COUNT(*) FROM app_users)          AS app_users,
       (SELECT COUNT(*) FROM teams WHERE country = 'TEST') AS test_teams
FROM   dual;

SPOOL OFF

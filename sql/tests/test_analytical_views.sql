-- =====================================================================
-- Tactical Intelligence System
-- Tests for the Phase 8 analytical views (read-only: changes nothing)
--
-- The views are checked against well-documented football facts and
-- against internal consistency rules. If computed standings reproduce
-- history exactly, the data AND the view logic are right.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/tests/test_analytical_views.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 TRIMSPOOL ON

SPOOL docs/evidence/phase8/test_analytical_views.txt

DECLARE
  v_txt  VARCHAR2(400);
  v_n    NUMBER;
  v_pass PLS_INTEGER := 0;
  v_fail PLS_INTEGER := 0;

  PROCEDURE expect_value(p_test VARCHAR2, p_actual VARCHAR2, p_expected VARCHAR2) IS
  BEGIN
    IF p_actual = p_expected THEN
      v_pass := v_pass + 1;
      DBMS_OUTPUT.PUT_LINE('PASS  ' || RPAD(p_test, 60) || p_actual);
    ELSE
      v_fail := v_fail + 1;
      DBMS_OUTPUT.PUT_LINE('FAIL  ' || RPAD(p_test, 60) || 'expected ' || p_expected || ', got ' || NVL(p_actual, 'NULL'));
    END IF;
  END;

  FUNCTION pl_row(p_season VARCHAR2, p_team VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(200);
  BEGIN
    SELECT 'pos ' || position || ', P' || played || ' W' || won || ' D' || drawn || ' L' || lost || ', ' || points || ' pts'
    INTO   v FROM v_league_table
    WHERE  country = 'England' AND competition_name = 'Premier League'
    AND    season_label = p_season AND team_name = p_team;
    RETURN v;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'not found';
  END;

  FUNCTION goals(p_season VARCHAR2, p_player VARCHAR2) RETURN VARCHAR2 IS
    v NUMBER;
  BEGIN
    SELECT SUM(goals) INTO v FROM v_player_season_stats WHERE season_label = p_season AND full_name = p_player;
    RETURN TO_CHAR(v);
  END;
BEGIN
  DBMS_OUTPUT.PUT_LINE('=== Analytical view tests (' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ') ===');

  -- ---- Famous seasons, computed from 264,996 raw results -----------------------
  expect_value('Leicester 2015/16: champions with 81 points',   pl_row('2015/16', 'Leicester'), 'pos 1, P38 W23 D12 L3, 81 pts');
  expect_value('Man City 2017/18: the 100-point record',        pl_row('2017/18', 'Man City'),  'pos 1, P38 W32 D4 L2, 100 pts');
  expect_value('Arsenal 2003/04: the unbeaten "Invincibles"',    pl_row('2003/04', 'Arsenal'),   'pos 1, P38 W26 D12 L0, 90 pts');

  -- ---- Player records (Transfermarkt appearances) ------------------------------
  expect_value('Mohamed Salah 2017/18: 32 league goals',         goals('2017/18', 'Mohamed Salah'), '32');
  expect_value('Erling Haaland 2022/23: 36 league goals',        goals('2022/23', 'Erling Haaland'), '36');

  -- ---- A famous effect: no crowds in 2020/21 -> away wins beat home wins ------
  SELECT CASE WHEN away_win_pct > home_win_pct THEN 'away ' || away_win_pct || '% > home ' || home_win_pct || '%'
              ELSE 'home ' || home_win_pct || '% >= away ' || away_win_pct || '%' END
  INTO   v_txt FROM v_home_advantage
  WHERE  country = 'England' AND competition_name = 'Premier League' AND season_label = '2020/21';
  expect_value('PL 2020/21 (empty stadiums): away wins > home wins',
               CASE WHEN v_txt LIKE 'away%' THEN 'yes' ELSE v_txt END, 'yes');

  -- ---- Consistency of every league table ---------------------------------------
  SELECT COUNT(*) INTO v_n FROM (
    SELECT competition_id, season_id FROM v_league_table
    GROUP  BY competition_id, season_id HAVING SUM(won) <> SUM(lost) OR SUM(goals_for) <> SUM(goals_against));
  expect_value('every table: total wins = losses, goals for = against', TO_CHAR(v_n), '0');

  SELECT COUNT(*) INTO v_n FROM (
    SELECT season_label FROM v_league_table
    WHERE  country = 'England' AND competition_name = 'Premier League' AND start_year BETWEEN 2000 AND 2025
    GROUP  BY season_label HAVING COUNT(*) <> 20 OR MIN(played) <> 38 OR MAX(played) <> 38);
  expect_value('PL 2000/01-2025/26: 20 clubs x 38 matches, every season', TO_CHAR(v_n), '0');

  SELECT COUNT(*) INTO v_n FROM v_team_form
  WHERE  LENGTH(last5) > 5 OR TRANSLATE(last5, 'WDL', '   ') <> RPAD(' ', LENGTH(last5));
  expect_value('form strings: at most 5 letters, only W/D/L',   TO_CHAR(v_n), '0');

  SELECT last5 INTO v_txt FROM v_team_form WHERE team_name = 'Crystal Palace' AND country = 'England';
  expect_value('Crystal Palace form ends with 5 losses (Phase 6 alert)', v_txt, 'LLLLL');

  -- ---- Referees ---------------------------------------------------------------------
  SELECT CASE WHEN matches > 200 AND yellows_per_match BETWEEN 1 AND 8 THEN 'yes'
              ELSE matches || ' matches, ' || yellows_per_match || ' yellows' END
  INTO   v_txt FROM v_referee_stats WHERE referee_name = 'M Oliver';
  expect_value('M Oliver: 200+ matches, plausible card rate',  v_txt, 'yes');

  -- ---- AI views expose no sensitive columns ------------------------------------------
  SELECT COUNT(*) INTO v_n FROM user_tab_columns
  WHERE  table_name LIKE 'V\_AI\_%' ESCAPE '\'
  AND    (column_name LIKE '%PASSWORD%' OR column_name LIKE '%USERNAME%' OR column_name LIKE '%INJUR%'
          OR column_name LIKE '%FITNESS%' OR column_name LIKE '%_ID');
  expect_value('V_AI_* views: no passwords, users, medical data or ids', TO_CHAR(v_n), '0');

  DBMS_OUTPUT.PUT_LINE('=== Result: ' || v_pass || ' passed, ' || v_fail || ' failed. ===');
  IF v_fail > 0 THEN
    RAISE_APPLICATION_ERROR(-20903, v_fail || ' test(s) failed - see output above.');
  END IF;
END;
/

PROMPT --- Premier League 2025/26, top 5 (computed from results)
SELECT position, team_name, played, won, drawn, lost, goal_difference, points
FROM   v_league_table
WHERE  country = 'England' AND competition_name = 'Premier League' AND season_label = '2025/26' AND position <= 5
ORDER  BY position;

PROMPT --- the strictest Premier League-era referees (100+ matches with statistics)
SELECT * FROM (SELECT referee_name, matches, yellows_per_match, reds_per_match, fouls_per_match
               FROM v_referee_stats WHERE matches >= 100 ORDER BY yellows_per_match DESC)
WHERE ROWNUM <= 5;

SPOOL OFF

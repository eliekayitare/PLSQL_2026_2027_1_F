-- =====================================================================
-- Tactical Intelligence System
-- Phase 6 / Task 6.3 : Rule 6 alerts + a nightly scheduled job
--
--   TIS_ALERTS_PKG
--     check_losing_streak(team)    LOSING_STREAK alert when the team's last
--                                  LOSING_STREAK_ALERT played matches are all
--                                  losses (CRITICAL when 2+ beyond the limit)
--     check_workload(player, date) WORKLOAD alert when the player's minutes in
--                                  the WORKLOAD_WINDOW_DAYS up to that date
--                                  exceed WORKLOAD_MAX_MINUTES
--     evaluate_all                 both checks for every team / player that
--                                  is CURRENTLY active (the nightly job)
--     acknowledge_alert(alert)     COACH: own club's alerts (Rule 2 + scope)
--   TRG_MATCHES_STREAK      (compound) a played match -> check both teams
--   TRG_APPEARANCES_WORKLOAD(compound) a recent appearance -> check the player
--   TIS_NIGHTLY_ALERTS      DBMS_SCHEDULER job, every night at 02:00
--
-- Alerts describe the CURRENT situation: only teams with a match in the last
-- c_recent_days days, and appearances inside the current workload window,
-- are checked - re-loading old history never raises stale warnings.
-- At most one OPEN alert per type and subject (UX_ALERTS_ONE_OPEN).
-- All thresholds are read live from BUSINESS_RULES.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase6/03_create_alert_rules.sql
--     SQL> @sql/tests/test_alert_rules.sql
--     SQL> @sql/phase6/04_evaluate_current_alerts.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name     FORMAT A26
COLUMN object_type     FORMAT A13
COLUMN job_name        FORMAT A20
COLUMN repeat_interval FORMAT A36
COLUMN state           FORMAT A10
COLUMN next_run        FORMAT A20

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase6/phase6_step03_alert_rules.txt

CREATE OR REPLACE PACKAGE tis_alerts_pkg AUTHID DEFINER AS

  c_recent_days CONSTANT PLS_INTEGER := 60;   -- a team is "current" if it played within this many days

  PROCEDURE check_losing_streak(p_team_id IN NUMBER);
  PROCEDURE check_workload(p_player_id IN NUMBER, p_as_of IN DATE);
  PROCEDURE evaluate_all;
  PROCEDURE acknowledge_alert(p_alert_id IN NUMBER);

END tis_alerts_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_alerts_pkg AS

  FUNCTION rule(p_code IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT rule_value INTO v FROM business_rules WHERE rule_code = p_code;
    RETURN v;
  END rule;

  FUNCTION has_open(p_type IN VARCHAR2, p_team IN NUMBER, p_player IN NUMBER) RETURN BOOLEAN IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM alerts
    WHERE  alert_type = p_type AND status = 'OPEN'
    AND    (team_id = p_team OR (team_id IS NULL AND p_team IS NULL))
    AND    (player_id = p_player OR (player_id IS NULL AND p_player IS NULL));
    RETURN v > 0;
  END has_open;

  PROCEDURE check_losing_streak(p_team_id IN NUMBER) IS
    v_limit    NUMBER := rule('LOSING_STREAK_ALERT');
    v_streak   NUMBER := 0;
    v_last_id  matches.match_id%TYPE;
    v_last_dt  DATE;
    v_name     teams.team_name%TYPE;
  BEGIN
    -- walk back from the latest played match while the team kept losing
    FOR r IN (SELECT match_id, match_date,
                     CASE WHEN (home_team_id = p_team_id AND result = 'A')
                            OR (away_team_id = p_team_id AND result = 'H') THEN 'L' ELSE 'X' END AS outcome
              FROM   matches
              WHERE  match_status = 'PLAYED'
              AND    p_team_id IN (home_team_id, away_team_id)
              ORDER  BY match_date DESC, match_id DESC) LOOP
      IF v_last_id IS NULL THEN
        v_last_id := r.match_id;
        v_last_dt := r.match_date;
        EXIT WHEN r.match_date < TRUNC(SYSDATE) - c_recent_days;   -- not a current team
      END IF;
      EXIT WHEN r.outcome <> 'L';
      v_streak := v_streak + 1;
    END LOOP;

    IF v_streak >= v_limit AND v_last_dt >= TRUNC(SYSDATE) - c_recent_days
       AND NOT has_open('LOSING_STREAK', p_team_id, NULL) THEN
      SELECT team_name INTO v_name FROM teams WHERE team_id = p_team_id;
      INSERT INTO alerts (alert_type, severity, team_id, match_id, message)
      VALUES ('LOSING_STREAK',
              CASE WHEN v_streak >= v_limit + 2 THEN 'CRITICAL' ELSE 'WARNING' END,
              p_team_id, v_last_id,
              v_name || ' has lost its last ' || v_streak || ' matches (latest on '
              || TO_CHAR(v_last_dt, 'DD Mon YYYY') || '; alert limit ' || v_limit || ').');
    END IF;
  END check_losing_streak;

  PROCEDURE check_workload(p_player_id IN NUMBER, p_as_of IN DATE) IS
    v_max     NUMBER := rule('WORKLOAD_MAX_MINUTES');
    v_days    NUMBER := rule('WORKLOAD_WINDOW_DAYS');
    v_minutes NUMBER;
    v_games   NUMBER;
    v_team    NUMBER;
    v_name    players.full_name%TYPE;
  BEGIN
    IF p_as_of < TRUNC(SYSDATE) - v_days THEN
      RETURN;                                       -- outside the current window: history, no warning
    END IF;
    SELECT NVL(SUM(a.minutes_played), 0), COUNT(*)
    INTO   v_minutes, v_games
    FROM   player_appearances a JOIN matches m ON m.match_id = a.match_id
    WHERE  a.player_id = p_player_id
    AND    m.match_date BETWEEN TRUNC(p_as_of) - (v_days - 1) AND TRUNC(p_as_of);

    IF v_minutes > v_max AND NOT has_open('WORKLOAD', NULL, p_player_id) THEN
      SELECT full_name, current_team_id INTO v_name, v_team FROM players WHERE player_id = p_player_id;
      INSERT INTO alerts (alert_type, severity, team_id, player_id, message)
      VALUES ('WORKLOAD', CASE WHEN v_minutes > v_max * 1.2 THEN 'CRITICAL' ELSE 'WARNING' END,
              NULL, p_player_id,
              v_name || ' played ' || v_minutes || ' minutes in ' || v_games || ' matches in the '
              || v_days || ' days up to ' || TO_CHAR(p_as_of, 'DD Mon YYYY')
              || ' (limit ' || v_max || '): risk of fatigue injury.');
    END IF;
  END check_workload;

  PROCEDURE evaluate_all IS
    v_days NUMBER := rule('WORKLOAD_WINDOW_DAYS');
  BEGIN
    FOR t IN (SELECT DISTINCT team_id FROM (
                SELECT home_team_id AS team_id FROM matches
                WHERE  match_status = 'PLAYED' AND match_date >= TRUNC(SYSDATE) - c_recent_days
                UNION
                SELECT away_team_id FROM matches
                WHERE  match_status = 'PLAYED' AND match_date >= TRUNC(SYSDATE) - c_recent_days)) LOOP
      check_losing_streak(t.team_id);
    END LOOP;
    FOR p IN (SELECT DISTINCT a.player_id
              FROM   player_appearances a JOIN matches m ON m.match_id = a.match_id
              WHERE  m.match_date >= TRUNC(SYSDATE) - v_days) LOOP
      check_workload(p.player_id, TRUNC(SYSDATE));
    END LOOP;
  END evaluate_all;

  PROCEDURE acknowledge_alert(p_alert_id IN NUMBER) IS
    v_user_id   NUMBER := tis_security_pkg.authorize('ACKNOWLEDGE_ALERT');
    v_user_team app_users.team_id%TYPE;
    v_team      alerts.team_id%TYPE;
    v_player    alerts.player_id%TYPE;
    v_status    alerts.status%TYPE;
    v_ptm       players.current_team_id%TYPE;
  BEGIN
    BEGIN
      SELECT team_id, player_id, status INTO v_team, v_player, v_status
      FROM   alerts WHERE alert_id = p_alert_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        tis_security_pkg.raise_error(20003, 'alert ' || NVL(TO_CHAR(p_alert_id), 'NULL') || ' does not exist');
    END;
    SELECT team_id INTO v_user_team FROM app_users WHERE user_id = v_user_id;
    IF v_player IS NOT NULL THEN
      SELECT current_team_id INTO v_ptm FROM players WHERE player_id = v_player;
    END IF;
    -- Allowed ONLY when a comparison is TRUE. (The first version used
    -- IF NOT (v_team = v_user_team OR v_ptm = v_user_team): for a team alert
    -- v_ptm is NULL, the condition became UNKNOWN, the IF did not fire, and a
    -- coach of ANOTHER club could acknowledge it - caught by the tests.)
    IF NOT ((v_team IS NOT NULL AND v_team = v_user_team)
            OR (v_ptm IS NOT NULL AND v_ptm = v_user_team)) THEN
      tis_security_pkg.raise_error(20002, 'alert ' || p_alert_id || ' is not about your club');
    END IF;
    IF v_status <> 'OPEN' THEN
      tis_security_pkg.raise_error(20003, 'alert ' || p_alert_id || ' is already acknowledged');
    END IF;
    UPDATE alerts SET status = 'ACKNOWLEDGED', acknowledged_by = v_user_id, acknowledged_at = SYSTIMESTAMP
    WHERE  alert_id = p_alert_id;
  END acknowledge_alert;

END tis_alerts_pkg;
/

SHOW ERRORS PACKAGE tis_alerts_pkg
SHOW ERRORS PACKAGE BODY tis_alerts_pkg

-- ---------------------------------------------------------------------
-- A played match -> check the losing streak of both teams
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_matches_streak
FOR INSERT OR UPDATE OF match_status, home_goals, away_goals, result ON matches
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF BOOLEAN INDEX BY PLS_INTEGER;
  g_teams t_ids;

  AFTER EACH ROW IS
  BEGIN
    IF :NEW.match_status = 'PLAYED' THEN
      g_teams(:NEW.home_team_id) := TRUE;          -- a set: each team once per statement
      g_teams(:NEW.away_team_id) := TRUE;
    END IF;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_team PLS_INTEGER := g_teams.FIRST;
  BEGIN
    WHILE v_team IS NOT NULL LOOP
      tis_alerts_pkg.check_losing_streak(v_team);
      v_team := g_teams.NEXT(v_team);
    END LOOP;
    g_teams.DELETE;
  END AFTER STATEMENT;
END trg_matches_streak;
/

-- ---------------------------------------------------------------------
-- A recent appearance -> check the player's workload
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_appearances_workload
FOR INSERT OR UPDATE OF minutes_played ON player_appearances
COMPOUND TRIGGER
  TYPE t_ids IS TABLE OF NUMBER;
  g_ids t_ids := t_ids();

  AFTER EACH ROW IS
  BEGIN
    g_ids.EXTEND;
    g_ids(g_ids.LAST) := :NEW.appearance_id;
  END AFTER EACH ROW;

  AFTER STATEMENT IS
    v_player player_appearances.player_id%TYPE;
    v_date   matches.match_date%TYPE;
  BEGIN
    FOR i IN 1 .. g_ids.COUNT LOOP
      SELECT a.player_id, m.match_date INTO v_player, v_date
      FROM   player_appearances a JOIN matches m ON m.match_id = a.match_id
      WHERE  a.appearance_id = g_ids(i);
      tis_alerts_pkg.check_workload(v_player, v_date);   -- returns at once for old matches
    END LOOP;
    g_ids.DELETE;
  END AFTER STATEMENT;
END trg_appearances_workload;
/

SHOW ERRORS TRIGGER trg_matches_streak
SHOW ERRORS TRIGGER trg_appearances_workload

GRANT EXECUTE ON tis_alerts_pkg TO tis_app_role;

-- ---------------------------------------------------------------------
-- Nightly job: keep alerts current even when no new data arrives
-- (dropped first if it exists, so this script can be run again)
-- ---------------------------------------------------------------------
BEGIN
  DBMS_SCHEDULER.DROP_JOB('TIS_NIGHTLY_ALERTS', force => TRUE);
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE <> -27475 THEN RAISE; END IF;      -- ORA-27475: job does not exist yet
END;
/

BEGIN
  DBMS_SCHEDULER.CREATE_JOB(
    job_name        => 'TIS_NIGHTLY_ALERTS',
    job_type        => 'PLSQL_BLOCK',
    job_action      => 'BEGIN tis_alerts_pkg.evaluate_all; COMMIT; END;',
    start_date      => SYSTIMESTAMP,
    repeat_interval => 'FREQ=DAILY;BYHOUR=2;BYMINUTE=0;BYSECOND=0',
    enabled         => TRUE,
    comments        => 'Rule 6: re-evaluate losing-streak and workload alerts every night');
END;
/

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('TIS_ALERTS_PKG', 'TRG_MATCHES_STREAK', 'TRG_APPEARANCES_WORKLOAD')
ORDER  BY object_type, object_name;

SELECT job_name, enabled, state, repeat_interval,
       TO_CHAR(next_run_date, 'YYYY-MM-DD HH24:MI') AS next_run
FROM   user_scheduler_jobs;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_alert_rules.sql ===

-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4b (part 1) : Validation layer for football-data rows
--
--   ETL_UTIL_PKG        small deterministic helpers (safe number conversion,
--                       value checks, reason texts)
--   V_FD_MAIN_CHECKED   staged main-league rows, typed + ONE reject reason
--   V_FD_EXTRA_CHECKED  staged extra-league rows, typed + ONE reject reason
--   V_FD_ALL_CHECKED    both, in one shape, with DUPLICATE_MATCH detection
--   ETL_FD_WORK         global temporary table: the checked rows are
--                       computed ONCE per load and reused by every insert
--
-- A row is loaded only if EVERY value in it is valid. Otherwise it gets
-- exactly one reason: the FIRST rule it breaks, in this order:
--   EMPTY_ROW / MALFORMED_LINE / VALUE_TOO_LONG   (found by the loader)
--   MISSING_KEY_FIELD   UNKNOWN_COMPETITION   INVALID_DATE   UNKNOWN_SEASON
--   UNKNOWN_TEAM   SAME_TEAMS   NO_FINAL_SCORE   INVALID_SCORE
--   RESULT_MISMATCH   INVALID_STATISTIC   STATS_INCONSISTENT   INVALID_ODDS
--   INVALID_TIME   DUPLICATE_MATCH   ALREADY_LOADED
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/06_create_fd_validation.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A22
COLUMN object_type FORMAT A13
COLUMN check_name  FORMAT A40
COLUMN result      FORMAT A20

SPOOL docs/evidence/phase3/phase3_step04b1_fd_validation.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- Decimal point is '.', whatever the client's language settings are
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

-- ---------------------------------------------------------------------
-- 1. ETL_UTIL_PKG
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE etl_util_pkg AUTHID DEFINER AS
  -- text -> number, or NULL when the text is not a number (never raises)
  FUNCTION to_num(p_text IN VARCHAR2) RETURN NUMBER DETERMINISTIC;
  -- 1 if empty or a whole number >= 0 (goals, shots, cards ...), else 0
  FUNCTION is_count(p_text IN VARCHAR2) RETURN NUMBER DETERMINISTIC;
  -- 1 if empty or a number >= 0 (expected goals), else 0
  FUNCTION is_non_negative(p_text IN VARCHAR2) RETURN NUMBER DETERMINISTIC;
  -- 1 if empty or decimal odds > 1, else 0
  FUNCTION is_odds(p_text IN VARCHAR2) RETURN NUMBER DETERMINISTIC;
  -- 'H', 'D' or 'A' from the full-time goals
  FUNCTION result_of(p_home IN NUMBER, p_away IN NUMBER) RETURN VARCHAR2 DETERMINISTIC;
  -- human-readable explanation of a reject reason code
  FUNCTION reason_text(p_code IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC;
END etl_util_pkg;
/

CREATE OR REPLACE PACKAGE BODY etl_util_pkg AS

  FUNCTION to_num(p_text IN VARCHAR2) RETURN NUMBER DETERMINISTIC IS
  BEGIN
    RETURN TO_NUMBER(TRIM(p_text) DEFAULT NULL ON CONVERSION ERROR);
  END to_num;

  FUNCTION is_count(p_text IN VARCHAR2) RETURN NUMBER DETERMINISTIC IS
    v NUMBER := to_num(p_text);
  BEGIN
    RETURN CASE WHEN TRIM(p_text) IS NULL THEN 1
                WHEN v IS NOT NULL AND v >= 0 AND v = TRUNC(v) THEN 1
                ELSE 0 END;
  END is_count;

  FUNCTION is_non_negative(p_text IN VARCHAR2) RETURN NUMBER DETERMINISTIC IS
    v NUMBER := to_num(p_text);
  BEGIN
    RETURN CASE WHEN TRIM(p_text) IS NULL THEN 1
                WHEN v IS NOT NULL AND v >= 0 THEN 1
                ELSE 0 END;
  END is_non_negative;

  FUNCTION is_odds(p_text IN VARCHAR2) RETURN NUMBER DETERMINISTIC IS
    v NUMBER := to_num(p_text);
  BEGIN
    RETURN CASE WHEN TRIM(p_text) IS NULL THEN 1
                WHEN v IS NOT NULL AND v > 1 THEN 1
                ELSE 0 END;
  END is_odds;

  FUNCTION result_of(p_home IN NUMBER, p_away IN NUMBER) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN CASE WHEN p_home > p_away THEN 'H' WHEN p_home < p_away THEN 'A'
                WHEN p_home = p_away THEN 'D' END;
  END result_of;

  FUNCTION reason_text(p_code IN VARCHAR2) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN CASE p_code
      WHEN 'EMPTY_ROW'           THEN 'Line has no values (empty spreadsheet row)'
      WHEN 'MALFORMED_LINE'      THEN 'Line has more values than the header: values cannot be assigned to columns'
      WHEN 'VALUE_TOO_LONG'      THEN 'A value is longer than any valid value for its column'
      WHEN 'MISSING_KEY_FIELD'   THEN 'Competition, date, home team or away team is missing'
      WHEN 'UNKNOWN_COMPETITION' THEN 'Competition code or league name is not in COMPETITIONS'
      WHEN 'INVALID_DATE'        THEN 'Match date is not a valid DD/MM/YY or DD/MM/YYYY date'
      WHEN 'UNKNOWN_SEASON'      THEN 'Season could not be determined'
      WHEN 'UNKNOWN_TEAM'        THEN 'Team spelling is not in TEAM_NAME_MAP'
      WHEN 'SAME_TEAMS'          THEN 'Home team and away team are the same club'
      WHEN 'NO_FINAL_SCORE'      THEN 'Full-time score is missing (match abandoned, awarded or not played)'
      WHEN 'INVALID_SCORE'       THEN 'Goals are not whole numbers >= 0, or half-time goals exceed full-time goals'
      WHEN 'RESULT_MISMATCH'     THEN 'Result letter (H/D/A) is missing or contradicts the score'
      WHEN 'INVALID_STATISTIC'   THEN 'A shot, foul, corner, card, xG or attendance value is negative or not a number'
      WHEN 'STATS_INCONSISTENT'  THEN 'Shots on target exceed total shots'
      WHEN 'INVALID_ODDS'        THEN 'Decimal odds must be numbers greater than 1'
      WHEN 'INVALID_TIME'        THEN 'Kick-off time is not a valid HH:MM time'
      WHEN 'DUPLICATE_MATCH'     THEN 'Same competition, date and teams as an earlier row (the earliest file/line is kept)'
      WHEN 'ALREADY_LOADED'      THEN 'This match is already in MATCHES from an earlier run'
      ELSE 'Unknown reason'
    END;
  END reason_text;

END etl_util_pkg;
/

SHOW ERRORS PACKAGE etl_util_pkg
SHOW ERRORS PACKAGE BODY etl_util_pkg

-- ---------------------------------------------------------------------
-- 2. Main leagues: typed values + first broken rule
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_fd_main_checked AS
SELECT t.*,
       CASE
         WHEN t.parse_error IS NOT NULL                    THEN t.parse_error
         WHEN t.comp_txt IS NULL OR t.match_date_txt IS NULL
           OR t.home_txt IS NULL OR t.away_txt IS NULL     THEN 'MISSING_KEY_FIELD'
         WHEN t.competition_id IS NULL                     THEN 'UNKNOWN_COMPETITION'
         WHEN t.match_date IS NULL                         THEN 'INVALID_DATE'
         WHEN t.season_id IS NULL                          THEN 'UNKNOWN_SEASON'
         WHEN t.home_team_id IS NULL OR t.away_team_id IS NULL THEN 'UNKNOWN_TEAM'
         WHEN t.home_team_id = t.away_team_id              THEN 'SAME_TEAMS'
         WHEN t.home_goals_txt IS NULL OR t.away_goals_txt IS NULL THEN 'NO_FINAL_SCORE'
         WHEN t.goals_ok = 0                               THEN 'INVALID_SCORE'
         WHEN t.result IS NULL
           OR t.result <> etl_util_pkg.result_of(t.home_goals, t.away_goals) THEN 'RESULT_MISMATCH'
         WHEN t.ht_home_goals > t.home_goals
           OR t.ht_away_goals > t.away_goals               THEN 'INVALID_SCORE'
         WHEN t.stats_ok = 0                               THEN 'INVALID_STATISTIC'
         WHEN t.home_sot > t.home_shots
           OR t.away_sot > t.away_shots                    THEN 'STATS_INCONSISTENT'
         WHEN t.odds_ok = 0                                THEN 'INVALID_ODDS'
         WHEN t.kickoff_time IS NOT NULL
           AND NOT REGEXP_LIKE(t.kickoff_time, '^([01][0-9]|2[0-3]):[0-5][0-9]$') THEN 'INVALID_TIME'
       END AS reject_reason
FROM (
  SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
         CAST('STG_FD_MATCHES' AS VARCHAR2(30))       AS source_table,
         TRIM(s.div)                                        AS comp_txt,
         TRIM(s.match_date)                                 AS match_date_txt,
         TRIM(s.home_team)                                  AS home_txt,
         TRIM(s.away_team)                                  AS away_txt,
         TRIM(s.fthg)                                       AS home_goals_txt,
         TRIM(s.ftag)                                       AS away_goals_txt,
         TRIM(s.ftr)                                        AS result,
         TRIM(s.kickoff_time)                               AS kickoff_time,
         TRIM(s.referee)                                    AS referee_name,
         c.competition_id,
         se.season_id,
         TO_DATE(TRIM(s.match_date) DEFAULT NULL ON CONVERSION ERROR, 'DD/MM/RR') AS match_date,
         hm.team_id                                         AS home_team_id,
         am.team_id                                         AS away_team_id,
         etl_util_pkg.to_num(s.fthg) AS home_goals,     etl_util_pkg.to_num(s.ftag) AS away_goals,
         etl_util_pkg.to_num(s.hthg) AS ht_home_goals,  etl_util_pkg.to_num(s.htag) AS ht_away_goals,
         etl_util_pkg.to_num(s.hs)   AS home_shots,     etl_util_pkg.to_num(s.as_)  AS away_shots,
         etl_util_pkg.to_num(s.hst)  AS home_sot,       etl_util_pkg.to_num(s.ast)  AS away_sot,
         etl_util_pkg.to_num(s.hf)   AS home_fouls,     etl_util_pkg.to_num(s.af)   AS away_fouls,
         etl_util_pkg.to_num(s.hc)   AS home_corners,   etl_util_pkg.to_num(s.ac)   AS away_corners,
         etl_util_pkg.to_num(s.hy)   AS home_yellows,   etl_util_pkg.to_num(s.ay)   AS away_yellows,
         etl_util_pkg.to_num(s.hr)   AS home_reds,      etl_util_pkg.to_num(s.ar)   AS away_reds,
         etl_util_pkg.to_num(s.hxg)  AS home_xg,        etl_util_pkg.to_num(s.axg)  AS away_xg,
         etl_util_pkg.to_num(s.attendance) AS attendance,
         CAST('B365' AS VARCHAR2(10)) AS odds1_bookmaker,
         etl_util_pkg.to_num(s.b365h) AS odds1_home, etl_util_pkg.to_num(s.b365d) AS odds1_draw,
         etl_util_pkg.to_num(s.b365a) AS odds1_away,
         -- market average: newer files AvgH/D/A, older files BbAvH/D/A
         CAST('AVG' AS VARCHAR2(10)) AS odds2_bookmaker,
         etl_util_pkg.to_num(COALESCE(TRIM(s.avgh), TRIM(s.bbavh))) AS odds2_home,
         etl_util_pkg.to_num(COALESCE(TRIM(s.avgd), TRIM(s.bbavd))) AS odds2_draw,
         etl_util_pkg.to_num(COALESCE(TRIM(s.avga), TRIM(s.bbava))) AS odds2_away,
         etl_util_pkg.is_count(s.fthg) * etl_util_pkg.is_count(s.ftag)
           * etl_util_pkg.is_count(s.hthg) * etl_util_pkg.is_count(s.htag) AS goals_ok,
         etl_util_pkg.is_count(s.hs) * etl_util_pkg.is_count(s.as_) * etl_util_pkg.is_count(s.hst)
           * etl_util_pkg.is_count(s.ast) * etl_util_pkg.is_count(s.hf) * etl_util_pkg.is_count(s.af)
           * etl_util_pkg.is_count(s.hc) * etl_util_pkg.is_count(s.ac) * etl_util_pkg.is_count(s.hy)
           * etl_util_pkg.is_count(s.ay) * etl_util_pkg.is_count(s.hr) * etl_util_pkg.is_count(s.ar)
           * etl_util_pkg.is_count(s.attendance)
           * etl_util_pkg.is_non_negative(s.hxg) * etl_util_pkg.is_non_negative(s.axg) AS stats_ok,
         etl_util_pkg.is_odds(s.b365h) * etl_util_pkg.is_odds(s.b365d) * etl_util_pkg.is_odds(s.b365a)
           * etl_util_pkg.is_odds(s.avgh) * etl_util_pkg.is_odds(s.avgd) * etl_util_pkg.is_odds(s.avga)
           * etl_util_pkg.is_odds(s.bbavh) * etl_util_pkg.is_odds(s.bbavd) * etl_util_pkg.is_odds(s.bbava) AS odds_ok
  FROM   stg_fd_matches s
  LEFT   JOIN competitions c  ON c.fd_code = TRIM(s.div)
  LEFT   JOIN seasons se      ON se.start_year = 2000 + TO_NUMBER(SUBSTR(s.source_file, 15, 2) DEFAULT NULL ON CONVERSION ERROR)
                             AND se.end_year   = se.start_year + 1
  LEFT   JOIN team_name_map hm ON hm.source = 'FOOTBALL_DATA' AND hm.country = c.country
                              AND hm.source_name = TRIM(s.home_team)
  LEFT   JOIN team_name_map am ON am.source = 'FOOTBALL_DATA' AND am.country = c.country
                              AND am.source_name = TRIM(s.away_team)
) t;

-- ---------------------------------------------------------------------
-- 3. Extra leagues: results and closing odds only (no statistics)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_fd_extra_checked AS
SELECT t.*,
       CASE
         WHEN t.parse_error IS NOT NULL                    THEN t.parse_error
         WHEN t.comp_txt IS NULL OR t.match_date_txt IS NULL
           OR t.home_txt IS NULL OR t.away_txt IS NULL     THEN 'MISSING_KEY_FIELD'
         WHEN t.competition_id IS NULL                     THEN 'UNKNOWN_COMPETITION'
         WHEN t.match_date IS NULL                         THEN 'INVALID_DATE'
         WHEN t.season_id IS NULL                          THEN 'UNKNOWN_SEASON'
         WHEN t.home_team_id IS NULL OR t.away_team_id IS NULL THEN 'UNKNOWN_TEAM'
         WHEN t.home_team_id = t.away_team_id              THEN 'SAME_TEAMS'
         WHEN t.home_goals_txt IS NULL OR t.away_goals_txt IS NULL THEN 'NO_FINAL_SCORE'
         WHEN t.goals_ok = 0                               THEN 'INVALID_SCORE'
         WHEN t.result IS NULL
           OR t.result <> etl_util_pkg.result_of(t.home_goals, t.away_goals) THEN 'RESULT_MISMATCH'
         WHEN t.odds_ok = 0                                THEN 'INVALID_ODDS'
         WHEN t.kickoff_time IS NOT NULL
           AND NOT REGEXP_LIKE(t.kickoff_time, '^([01][0-9]|2[0-3]):[0-5][0-9]$') THEN 'INVALID_TIME'
       END AS reject_reason
FROM (
  SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
         CAST('STG_FD_EXTRA_MATCHES' AS VARCHAR2(30)) AS source_table,
         TRIM(s.league)                                     AS comp_txt,
         TRIM(s.match_date)                                 AS match_date_txt,
         TRIM(s.home_team)                                  AS home_txt,
         TRIM(s.away_team)                                  AS away_txt,
         TRIM(s.hg)                                         AS home_goals_txt,
         TRIM(s.ag)                                         AS away_goals_txt,
         TRIM(s.res)                                        AS result,
         TRIM(s.kickoff_time)                               AS kickoff_time,
         CAST(NULL AS VARCHAR2(100))                        AS referee_name,
         c.competition_id,
         se.season_id,
         TO_DATE(TRIM(s.match_date) DEFAULT NULL ON CONVERSION ERROR, 'DD/MM/RR') AS match_date,
         hm.team_id                                         AS home_team_id,
         am.team_id                                         AS away_team_id,
         etl_util_pkg.to_num(s.hg) AS home_goals,  etl_util_pkg.to_num(s.ag) AS away_goals,
         CAST(NULL AS NUMBER) AS ht_home_goals,   CAST(NULL AS NUMBER) AS ht_away_goals,
         CAST(NULL AS NUMBER) AS home_shots,      CAST(NULL AS NUMBER) AS away_shots,
         CAST(NULL AS NUMBER) AS home_sot,        CAST(NULL AS NUMBER) AS away_sot,
         CAST(NULL AS NUMBER) AS home_fouls,      CAST(NULL AS NUMBER) AS away_fouls,
         CAST(NULL AS NUMBER) AS home_corners,    CAST(NULL AS NUMBER) AS away_corners,
         CAST(NULL AS NUMBER) AS home_yellows,    CAST(NULL AS NUMBER) AS away_yellows,
         CAST(NULL AS NUMBER) AS home_reds,       CAST(NULL AS NUMBER) AS away_reds,
         CAST(NULL AS NUMBER) AS home_xg,         CAST(NULL AS NUMBER) AS away_xg,
         CAST(NULL AS NUMBER) AS attendance,
         -- closing odds (the last prices before kick-off)
         CAST('B365C' AS VARCHAR2(10)) AS odds1_bookmaker,
         etl_util_pkg.to_num(s.b365ch) AS odds1_home, etl_util_pkg.to_num(s.b365cd) AS odds1_draw,
         etl_util_pkg.to_num(s.b365ca) AS odds1_away,
         CAST('AVGC' AS VARCHAR2(10)) AS odds2_bookmaker,
         etl_util_pkg.to_num(s.avgch) AS odds2_home, etl_util_pkg.to_num(s.avgcd) AS odds2_draw,
         etl_util_pkg.to_num(s.avgca) AS odds2_away,
         etl_util_pkg.is_count(s.hg) * etl_util_pkg.is_count(s.ag) AS goals_ok,
         CAST(1 AS NUMBER) AS stats_ok,
         etl_util_pkg.is_odds(s.b365ch) * etl_util_pkg.is_odds(s.b365cd) * etl_util_pkg.is_odds(s.b365ca)
           * etl_util_pkg.is_odds(s.avgch) * etl_util_pkg.is_odds(s.avgcd) * etl_util_pkg.is_odds(s.avgca) AS odds_ok
  FROM   stg_fd_extra_matches s
  LEFT   JOIN competitions c   ON c.country = TRIM(s.country) AND c.competition_name = TRIM(s.league)
  LEFT   JOIN seasons se       ON se.start_year = TO_NUMBER(SUBSTR(TRIM(s.season), 1, 4) DEFAULT NULL ON CONVERSION ERROR)
                              AND se.end_year   = se.start_year + CASE WHEN INSTR(s.season, '/') > 0 THEN 1 ELSE 0 END
  LEFT   JOIN team_name_map hm ON hm.source = 'FOOTBALL_DATA' AND hm.country = TRIM(s.country)
                              AND hm.source_name = TRIM(s.home_team)
  LEFT   JOIN team_name_map am ON am.source = 'FOOTBALL_DATA' AND am.country = TRIM(s.country)
                              AND am.source_name = TRIM(s.away_team)
) t;

-- ---------------------------------------------------------------------
-- (text literals are CAST to VARCHAR2: a CHAR literal in a UNION would be
--  blank-padded, storing 'B365 ' instead of 'B365')
-- ---------------------------------------------------------------------
-- 4. Both sources in one shape + duplicate detection
--    Among VALID rows with the same competition, date and teams, the
--    earliest (file, line) is kept; later copies are DUPLICATE_MATCH.
--    A match already in MATCHES (from an earlier run) is ALREADY_LOADED.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_fd_all_checked AS
SELECT u.*,
       CASE
         WHEN u.reject_reason IS NOT NULL THEN u.reject_reason
         -- ranked WITHIN one run: rows of other (e.g. failed) runs never compete
         WHEN ROW_NUMBER() OVER (
                PARTITION BY u.run_id,
                             CASE WHEN u.reject_reason IS NULL THEN u.competition_id END,
                             CASE WHEN u.reject_reason IS NULL THEN u.match_date END,
                             CASE WHEN u.reject_reason IS NULL THEN u.home_team_id END,
                             CASE WHEN u.reject_reason IS NULL THEN u.away_team_id END
                ORDER BY u.source_file, u.source_line) > 1 THEN 'DUPLICATE_MATCH'
         WHEN EXISTS (SELECT 1 FROM matches m
                      WHERE  m.competition_id = u.competition_id AND m.match_date = u.match_date
                      AND    m.home_team_id = u.home_team_id     AND m.away_team_id = u.away_team_id)
                                          THEN 'ALREADY_LOADED'
       END AS final_reason
FROM (SELECT * FROM v_fd_main_checked
      UNION ALL
      SELECT * FROM v_fd_extra_checked) u;

-- ---------------------------------------------------------------------
-- 5. Work table: the checked rows of ONE load, computed once.
--    ON COMMIT DELETE ROWS: emptied automatically when the load commits.
-- ---------------------------------------------------------------------
CREATE GLOBAL TEMPORARY TABLE etl_fd_work
ON COMMIT DELETE ROWS
AS SELECT * FROM v_fd_all_checked WHERE 1 = 0;

COMMENT ON TABLE etl_fd_work IS 'Session work area for ETL_LOAD_PKG.load_fd_matches (rows vanish at commit)';

-- ---------------------------------------------------------------------
-- 6. Verification: objects valid, helper functions behave
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('ETL_UTIL_PKG', 'V_FD_MAIN_CHECKED', 'V_FD_EXTRA_CHECKED',
                       'V_FD_ALL_CHECKED', 'ETL_FD_WORK')
ORDER  BY object_name, object_type;

SELECT 'to_num(''3.576470588'')'  AS check_name, TO_CHAR(etl_util_pkg.to_num('3.576470588')) AS result FROM dual UNION ALL
SELECT 'to_num(''#REF!'')',         NVL(TO_CHAR(etl_util_pkg.to_num('#REF!')), 'NULL')     FROM dual UNION ALL
SELECT 'is_count(''12'')',          TO_CHAR(etl_util_pkg.is_count('12'))                   FROM dual UNION ALL
SELECT 'is_count(''-1'')',          TO_CHAR(etl_util_pkg.is_count('-1'))                   FROM dual UNION ALL
SELECT 'is_count(''2.5'')',         TO_CHAR(etl_util_pkg.is_count('2.5'))                  FROM dual UNION ALL
SELECT 'is_odds(''1'')',            TO_CHAR(etl_util_pkg.is_odds('1'))                     FROM dual UNION ALL
SELECT 'is_odds(''1.01'')',         TO_CHAR(etl_util_pkg.is_odds('1.01'))                  FROM dual UNION ALL
SELECT 'result_of(2, 1)',           etl_util_pkg.result_of(2, 1)                           FROM dual;

SPOOL OFF
PROMPT === Script finished ===

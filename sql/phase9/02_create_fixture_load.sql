-- =====================================================================
-- Tactical Intelligence System
-- Phase 9 / Task 9.3a : ETL path for UPCOMING fixtures
--
-- football-data.co.uk publishes the coming round of matches (with
-- pre-match odds) in two files:
--     fixtures.csv             main leagues   (Div, HomeTeam, AwayTeam ...)
--     new_league_fixtures.csv  extra leagues  (Country, League, Home, Away ...)
-- They are loaded exactly like the results: raw file -> staging -> checked
-- view -> core tables, with a run, a balance check and rejected records.
--
--   ETL_RUNS.source      new value FD_FIXTURES (constraint + ETL_CONTROL_PKG)
--   STG_FD_FIXTURES      staging, all text, both file layouts
--   V_FD_FIXTURES_CHECKED typed values + one reject reason per row:
--       parse errors, MISSING_KEY_FIELD, UNKNOWN_COMPETITION, INVALID_DATE,
--       UNKNOWN_SEASON, UNKNOWN_TEAM, SAME_TEAMS, INVALID_TIME,
--       DUPLICATE_MATCH, ALREADY_PLAYED;  odds problems reject only the odds
--   ETL_FIXTURES_PKG     load_fd_fixtures: valid rows -> SCHEDULED matches
--                        (or refresh one already scheduled) + odds
--
-- The season of a fixture: competitions that play over two years
-- (2026/27) start a new season in July; calendar-year leagues (Brazil,
-- Japan, USA, Scandinavia ...) use the year itself. Which kind a
-- competition is comes from its most recent season in MATCHES.
--
-- Re-runnable. Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase9/02_create_fixture_load.sql
--     SQL> @sql/tests/test_fixture_load.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A24
COLUMN object_type FORMAT A13
COLUMN table_name  FORMAT A20
COLUMN grantee     FORMAT A14
COLUMN privilege   FORMAT A10
COLUMN search_condition FORMAT A90

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase9/phase9_step02_fixture_load.txt

PROMPT === 1. New ETL source FD_FIXTURES ===
ALTER TABLE etl_runs DROP CONSTRAINT ck_etl_runs_source;
ALTER TABLE etl_runs ADD CONSTRAINT ck_etl_runs_source
  CHECK (source IN ('FOOTBALL_DATA', 'TRANSFERMARKT', 'FD_FIXTURES'));
@sql/phase3/etl_control_pkg.sql

PROMPT === 2. Staging table (created once; kept on re-runs) ===
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'STG_FD_FIXTURES';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE q'[
      CREATE TABLE stg_fd_fixtures (
        run_id       NUMBER(8)      CONSTRAINT nn_stg_fdf_run NOT NULL
                                    CONSTRAINT fk_stg_fdf_run REFERENCES etl_runs (run_id),
        source_file  VARCHAR2(100)  CONSTRAINT nn_stg_fdf_file NOT NULL,
        source_line  NUMBER(9)      CONSTRAINT nn_stg_fdf_line NOT NULL,
        raw_record   VARCHAR2(4000) CONSTRAINT nn_stg_fdf_raw NOT NULL,
        parse_error  VARCHAR2(30),
        div          VARCHAR2(30),   country      VARCHAR2(60),   league       VARCHAR2(100),
        match_date   VARCHAR2(30),   kickoff_time VARCHAR2(30),
        home_team    VARCHAR2(100),  away_team    VARCHAR2(100),  referee      VARCHAR2(100),
        b365h        VARCHAR2(30),   b365d        VARCHAR2(30),   b365a        VARCHAR2(30),
        avgh         VARCHAR2(30),   avgd         VARCHAR2(30),   avga         VARCHAR2(30),
        CONSTRAINT pk_stg_fd_fixtures PRIMARY KEY (run_id, source_file, source_line)
      )]';
    EXECUTE IMMEDIATE q'[COMMENT ON TABLE stg_fd_fixtures IS
      'Staging: football-data.co.uk upcoming fixtures (main and extra leagues) with pre-match odds, all values as text']';
    DBMS_OUTPUT.PUT_LINE('STG_FD_FIXTURES created');
  ELSE
    DBMS_OUTPUT.PUT_LINE('STG_FD_FIXTURES already exists - kept');
  END IF;
END;
/
GRANT SELECT, INSERT ON stg_fd_fixtures TO tis_app_role;

PROMPT === 3. Reject reason ALREADY_PLAYED (ETL_UTIL_PKG.reason_text) ===
@sql/phase3/fd_validation_objects.sql

PROMPT === 4. Validation view ===
CREATE OR REPLACE VIEW v_fd_fixtures_checked AS
SELECT x.*,
       CASE
         WHEN x.reject_reason IS NOT NULL THEN x.reject_reason
         WHEN ROW_NUMBER() OVER (
                PARTITION BY x.run_id,
                             CASE WHEN x.reject_reason IS NULL THEN x.competition_id END,
                             CASE WHEN x.reject_reason IS NULL THEN x.match_date END,
                             CASE WHEN x.reject_reason IS NULL THEN x.home_team_id END,
                             CASE WHEN x.reject_reason IS NULL THEN x.away_team_id END
                ORDER BY x.source_file, x.source_line) > 1 THEN 'DUPLICATE_MATCH'
         WHEN EXISTS (SELECT 1 FROM matches m
                      WHERE  m.competition_id = x.competition_id AND m.match_date = x.match_date
                      AND    m.home_team_id = x.home_team_id     AND m.away_team_id = x.away_team_id
                      AND    m.match_status = 'PLAYED')  THEN 'ALREADY_PLAYED'
       END AS final_reason
FROM (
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
           WHEN t.kickoff_time IS NOT NULL
             AND NOT REGEXP_LIKE(t.kickoff_time, '^([01][0-9]|2[0-3]):[0-5][0-9]$') THEN 'INVALID_TIME'
         END AS reject_reason,
         CASE WHEN t.odds1_ok = 0 THEN 'INVALID_ODDS' END AS odds1_issue,
         CASE WHEN t.odds2_ok = 0 THEN 'INVALID_ODDS' END AS odds2_issue
  FROM (
    SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
           COALESCE(TRIM(s.div), TRIM(s.league))             AS comp_txt,
           TRIM(s.match_date)                                AS match_date_txt,
           TRIM(s.home_team)                                 AS home_txt,
           TRIM(s.away_team)                                 AS away_txt,
           TRIM(s.kickoff_time)                              AS kickoff_time,
           TRIM(s.referee)                                   AS referee_name,
           c.competition_id,
           d.match_date,
           se.season_id,
           hm.team_id                                        AS home_team_id,
           am.team_id                                        AS away_team_id,
           CAST('B365' AS VARCHAR2(10))                      AS odds1_bookmaker,
           etl_util_pkg.to_num(s.b365h) AS odds1_home, etl_util_pkg.to_num(s.b365d) AS odds1_draw,
           etl_util_pkg.to_num(s.b365a) AS odds1_away,
           CAST('AVG' AS VARCHAR2(10))                       AS odds2_bookmaker,
           etl_util_pkg.to_num(s.avgh)  AS odds2_home,  etl_util_pkg.to_num(s.avgd)  AS odds2_draw,
           etl_util_pkg.to_num(s.avga)  AS odds2_away,
           etl_util_pkg.is_odds(s.b365h) * etl_util_pkg.is_odds(s.b365d) * etl_util_pkg.is_odds(s.b365a) AS odds1_ok,
           etl_util_pkg.is_odds(s.avgh)  * etl_util_pkg.is_odds(s.avgd)  * etl_util_pkg.is_odds(s.avga)  AS odds2_ok
    FROM   stg_fd_fixtures s
    -- main leagues are named by their code (Div), extra leagues by country + league name
    LEFT   JOIN competitions c
           ON (TRIM(s.div) IS NOT NULL AND c.fd_code = TRIM(s.div))
           OR (TRIM(s.div) IS NULL AND c.country = TRIM(s.country) AND c.competition_name = TRIM(s.league))
    CROSS  APPLY (SELECT TO_DATE(TRIM(s.match_date) DEFAULT NULL ON CONVERSION ERROR, 'DD/MM/RR') AS match_date
                  FROM dual) d
    -- 1 = the competition plays over two years (2026/27), 0 = calendar year (2026)
    OUTER  APPLY (SELECT MAX(se2.end_year - se2.start_year) KEEP (DENSE_RANK LAST ORDER BY m.match_date) AS span
                  FROM   matches m JOIN seasons se2 ON se2.season_id = m.season_id
                  WHERE  m.competition_id = c.competition_id) k
    LEFT   JOIN seasons se
           ON se.start_year = EXTRACT(YEAR FROM d.match_date)
                              - CASE WHEN k.span = 1 AND EXTRACT(MONTH FROM d.match_date) < 7 THEN 1 ELSE 0 END
          AND se.end_year   = se.start_year + k.span
    LEFT   JOIN team_name_map hm ON hm.source = 'FOOTBALL_DATA' AND hm.country = c.country
                                AND hm.source_name = TRIM(s.home_team)
    LEFT   JOIN team_name_map am ON am.source = 'FOOTBALL_DATA' AND am.country = c.country
                                AND am.source_name = TRIM(s.away_team)
  ) t
) x;

COMMENT ON TABLE v_fd_fixtures_checked IS 'Staged fixtures with typed values and the reason (if any) each row is rejected';

PROMPT === 5. Work table (session-private, emptied at commit) ===
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tables WHERE table_name = 'ETL_FX_WORK';
  IF v_n > 0 THEN
    EXECUTE IMMEDIATE 'DROP TABLE etl_fx_work';
  END IF;
END;
/
CREATE GLOBAL TEMPORARY TABLE etl_fx_work
ON COMMIT DELETE ROWS
AS SELECT * FROM v_fd_fixtures_checked WHERE 1 = 0;
COMMENT ON TABLE etl_fx_work IS 'Session work area for ETL_FIXTURES_PKG.load_fd_fixtures (rows vanish at commit)';

PROMPT === 6. ETL_FIXTURES_PKG ===
CREATE OR REPLACE PACKAGE etl_fixtures_pkg AUTHID DEFINER AS

  -- Every staged row of a RUNNING FD_FIXTURES run is either loaded (a new
  -- SCHEDULED match, or a refresh of one already scheduled) or written to
  -- REJECTED_RECORDS with its reason; the run is then closed as SUCCESS.
  -- ORA-20105 unless the run is a RUNNING FD_FIXTURES run.
  -- ORA-20107 if the staged and registered row counts disagree.
  -- Never COMMITs: the run script decides.
  PROCEDURE load_fd_fixtures(p_run_id IN NUMBER);

  -- Delete the fixture staging rows of every FAILED run.
  PROCEDURE purge_failed_staging;

END etl_fixtures_pkg;
/

CREATE OR REPLACE PACKAGE BODY etl_fixtures_pkg AS

  PROCEDURE say(p_label IN VARCHAR2, p_rows IN NUMBER, p_what IN VARCHAR2 DEFAULT 'rows') IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_label, 45, '.') || LPAD(p_rows, 8) || ' ' || p_what);
  END say;

  PROCEDURE load_fd_fixtures(p_run_id IN NUMBER) IS
    v_status    etl_runs.status%TYPE;
    v_source    etl_runs.source%TYPE;
    v_work      NUMBER;
    v_rejected  NUMBER;
    v_parts     NUMBER;
    v_refreshed NUMBER;
    v_merged    NUMBER;
    v_odds      NUMBER;
    v_read      NUMBER;
    v_in_files  NUMBER;
  BEGIN
    BEGIN
      SELECT status, source INTO v_status, v_source FROM etl_runs WHERE run_id = p_run_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20105, 'Run ' || p_run_id || ' does not exist.');
    END;
    IF v_status <> 'RUNNING' OR v_source <> 'FD_FIXTURES' THEN
      RAISE_APPLICATION_ERROR(-20105, 'Run ' || p_run_id || ' is a ' || v_status || ' ' || v_source
                                      || ' run; this step needs a RUNNING FD_FIXTURES run.');
    END IF;

    -- 1. Check every staged row once (the work table is emptied first: two
    --    loads in one transaction must not see each other's rows)
    DELETE FROM etl_fx_work;
    INSERT INTO etl_fx_work SELECT * FROM v_fd_fixtures_checked WHERE run_id = p_run_id;
    v_work := SQL%ROWCOUNT;
    say('rows checked', v_work);

    -- 2. Invalid rows -> REJECTED_RECORDS, raw line unchanged
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table,
                                  raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'MATCHES', raw_record, final_reason,
           etl_util_pkg.reason_text(final_reason)
    FROM   etl_fx_work WHERE final_reason IS NOT NULL;
    v_rejected := SQL%ROWCOUNT;
    say('rejected_records (whole row)', v_rejected);

    -- 2b. Valid fixtures with invalid odds: the fixture is loaded, those odds are not
    INSERT INTO rejected_records (run_id, source_file, source_line, target_table,
                                  raw_record, reason_code, reason_text)
    SELECT run_id, source_file, source_line, 'MATCH_ODDS', raw_record, issue, etl_util_pkg.reason_text(issue)
    FROM  (SELECT w.run_id, w.source_file, w.source_line, w.raw_record, w.odds1_issue AS issue
           FROM   etl_fx_work w WHERE w.final_reason IS NULL AND w.odds1_issue IS NOT NULL
           UNION ALL
           SELECT w.run_id, w.source_file, w.source_line, w.raw_record, w.odds2_issue
           FROM   etl_fx_work w WHERE w.final_reason IS NULL AND w.odds2_issue IS NOT NULL);
    v_parts := SQL%ROWCOUNT;
    say('rejected_records (odds part)', v_parts);

    -- 3. Referees appointed to fixtures who are not known yet
    MERGE INTO referees r
    USING (SELECT DISTINCT referee_name FROM etl_fx_work
           WHERE  final_reason IS NULL AND referee_name IS NOT NULL) s
    ON    (r.referee_name = s.referee_name)
    WHEN NOT MATCHED THEN INSERT (referee_name) VALUES (s.referee_name);
    say('referees', SQL%ROWCOUNT, 'new rows');

    -- 4. Fixtures -> MATCHES (SCHEDULED). A fixture already scheduled by an
    --    earlier run is refreshed (kick-off time, referee), never duplicated.
    SELECT COUNT(*) INTO v_refreshed
    FROM   etl_fx_work w
    WHERE  w.final_reason IS NULL
    AND    EXISTS (SELECT 1 FROM matches m
                   WHERE  m.competition_id = w.competition_id AND m.match_date = w.match_date
                   AND    m.home_team_id = w.home_team_id     AND m.away_team_id = w.away_team_id);

    MERGE INTO matches m
    USING (SELECT w.competition_id, w.season_id, w.match_date, w.kickoff_time,
                  w.home_team_id, w.away_team_id, w.source_file,
                  (SELECT r.referee_id FROM referees r WHERE r.referee_name = w.referee_name) AS referee_id
           FROM   etl_fx_work w WHERE w.final_reason IS NULL) f
    ON    (m.competition_id = f.competition_id AND m.match_date = f.match_date
       AND m.home_team_id = f.home_team_id     AND m.away_team_id = f.away_team_id)
    WHEN MATCHED THEN UPDATE
      SET m.kickoff_time = f.kickoff_time, m.referee_id = NVL(f.referee_id, m.referee_id),
          m.source_file = f.source_file,   m.etl_run_id = p_run_id
      WHERE m.match_status = 'SCHEDULED'
    WHEN NOT MATCHED THEN INSERT
      (competition_id, season_id, match_date, kickoff_time, home_team_id, away_team_id,
       referee_id, match_status, source_file, etl_run_id)
      VALUES (f.competition_id, f.season_id, f.match_date, f.kickoff_time, f.home_team_id, f.away_team_id,
              f.referee_id, 'SCHEDULED', f.source_file, p_run_id);
    v_merged := SQL%ROWCOUNT;
    say('matches (new SCHEDULED)', v_merged - v_refreshed, 'new rows');
    say('matches (already scheduled, refreshed)', v_refreshed, 'updated rows');

    -- 5. Pre-match odds (latest prices replace earlier ones)
    MERGE INTO match_odds o
    USING (SELECT m.match_id, x.bookmaker, x.h, x.d, x.a
           FROM  (SELECT w.competition_id, w.match_date, w.home_team_id, w.away_team_id,
                         w.odds1_bookmaker AS bookmaker, w.odds1_home AS h, w.odds1_draw AS d, w.odds1_away AS a
                  FROM   etl_fx_work w WHERE w.final_reason IS NULL AND w.odds1_issue IS NULL
                  UNION ALL
                  SELECT w.competition_id, w.match_date, w.home_team_id, w.away_team_id,
                         w.odds2_bookmaker, w.odds2_home, w.odds2_draw, w.odds2_away
                  FROM   etl_fx_work w WHERE w.final_reason IS NULL AND w.odds2_issue IS NULL) x
           JOIN   matches m
             ON   m.competition_id = x.competition_id AND m.match_date = x.match_date
            AND   m.home_team_id = x.home_team_id     AND m.away_team_id = x.away_team_id
           WHERE  x.h IS NOT NULL AND x.d IS NOT NULL AND x.a IS NOT NULL) s
    ON    (o.match_id = s.match_id AND o.bookmaker = s.bookmaker)
    WHEN MATCHED THEN UPDATE SET o.home_odds = s.h, o.draw_odds = s.d, o.away_odds = s.a
    WHEN NOT MATCHED THEN INSERT (match_id, bookmaker, home_odds, draw_odds, away_odds)
                          VALUES (s.match_id, s.bookmaker, s.h, s.d, s.a);
    v_odds := SQL%ROWCOUNT;
    say('match_odds (new or updated)', v_odds);

    -- 6. Close the run: staged = registered by the loader = checked = loaded + rejected
    SELECT COUNT(*) INTO v_read FROM stg_fd_fixtures WHERE run_id = p_run_id;
    SELECT NVL(SUM(rows_read), 0) INTO v_in_files FROM etl_run_files WHERE run_id = p_run_id;
    IF v_read <> v_in_files OR v_read <> v_work THEN
      RAISE_APPLICATION_ERROR(-20107, 'Row counts disagree: staged ' || v_read
        || ', registered by the loader ' || v_in_files || ', checked ' || v_work || '.');
    END IF;

    UPDATE etl_runs
    SET    status = 'SUCCESS', finished_at = SYSTIMESTAMP,
           rows_read = v_read, rows_loaded = v_work - v_rejected, rows_rejected = v_rejected
    WHERE  run_id = p_run_id;       -- CK_ETL_RUNS_BALANCE: read = loaded + rejected

    DBMS_OUTPUT.PUT_LINE('Run ' || p_run_id || ' SUCCESS: ' || v_read || ' read = '
                         || (v_work - v_rejected) || ' loaded + ' || v_rejected || ' rejected  ('
                         || v_parts || ' odds parts of loaded fixtures rejected)');
  END load_fd_fixtures;

  PROCEDURE purge_failed_staging IS
  BEGIN
    DELETE FROM stg_fd_fixtures WHERE run_id IN (SELECT run_id FROM etl_runs WHERE status = 'FAILED');
    say('purged stg_fd_fixtures', SQL%ROWCOUNT, 'deleted rows');
  END purge_failed_staging;

END etl_fixtures_pkg;
/

SHOW ERRORS PACKAGE etl_fixtures_pkg
SHOW ERRORS PACKAGE BODY etl_fixtures_pkg

PROMPT === 7. Verification ===
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('ETL_CONTROL_PKG', 'ETL_UTIL_PKG', 'ETL_FIXTURES_PKG', 'STG_FD_FIXTURES',
                       'V_FD_FIXTURES_CHECKED', 'ETL_FX_WORK')
ORDER  BY object_name, object_type;

SELECT search_condition FROM user_constraints WHERE constraint_name = 'CK_ETL_RUNS_SOURCE';

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  table_name = 'STG_FD_FIXTURES' ORDER BY privilege;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_fixture_load.sql ===

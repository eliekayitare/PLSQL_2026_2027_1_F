-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4a (part 2) : Load seasons, teams, team names, referees
--
-- Compiles ETL_LOAD_PKG, then runs load_reference_data on the RUNNING
-- FOOTBALL_DATA run - TWICE: the second call must add 0 rows, proving
-- the step is idempotent (safe to repeat).
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/03_seed_competitions.sql      (once, before this)
--     SQL> @sql/phase3/04_load_reference_data.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN team_name    FORMAT A28
COLUMN other_name   FORMAT A28
COLUMN country      FORMAT A12
COLUMN season_label FORMAT A8

SPOOL docs/evidence/phase3/phase3_step04a_load_reference_data.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

PROMPT === 1. Compile ETL_LOAD_PKG ===
@@etl_load_pkg.sql

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'ETL_LOAD_PKG' ORDER BY object_type;

PROMPT === 2. Load reference data (first call) ===
DECLARE
  v_run NUMBER;
BEGIN
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'FOOTBALL_DATA' AND status = 'RUNNING';
  DBMS_OUTPUT.PUT_LINE('FOOTBALL_DATA run ' || v_run);
  etl_load_pkg.load_reference_data(v_run);
END;
/
COMMIT;

PROMPT === 3. Second call: must add 0 rows everywhere (idempotent) ===
DECLARE
  v_run NUMBER;
BEGIN
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'FOOTBALL_DATA' AND status = 'RUNNING';
  etl_load_pkg.load_reference_data(v_run);
END;
/
COMMIT;

PROMPT === 4. Verification ===
SELECT 'competitions' AS table_name, COUNT(*) AS row_count FROM competitions UNION ALL
SELECT 'seasons',       COUNT(*) FROM seasons       UNION ALL
SELECT 'teams',         COUNT(*) FROM teams         UNION ALL
SELECT 'team_name_map', COUNT(*) FROM team_name_map UNION ALL
SELECT 'referees',      COUNT(*) FROM referees;

PROMPT --- seasons (split = Europe, calendar = e.g. Brazil, USA)
SELECT season_label, start_year, end_year,
       CASE WHEN end_year = start_year THEN 'calendar' ELSE 'split' END AS kind
FROM   seasons ORDER BY start_year, end_year;

PROMPT --- teams per country
SELECT country, COUNT(*) AS teams FROM teams GROUP BY country ORDER BY teams DESC, country;

PROMPT --- the 20 Premier League clubs of 2025/26, as football-data.co.uk spells them
SELECT t.team_name, t.team_id
FROM   teams t
WHERE  t.country = 'England'
AND    t.team_name IN (SELECT TRIM(home_team) FROM stg_fd_matches
                       WHERE  source_file = 'football_data/2526/E0.csv' AND parse_error IS NULL)
ORDER  BY t.team_name;

PROMPT --- quality check: possible duplicate spellings of one club (same country,
PROMPT --- same letters ignoring case, spaces and punctuation). Expected: no rows.
SELECT a.country, a.team_name, b.team_name AS other_name
FROM   teams a JOIN teams b
  ON   a.country = b.country AND a.team_id < b.team_id
 AND   UPPER(REGEXP_REPLACE(a.team_name, '[^[:alnum:]]', ''))
     = UPPER(REGEXP_REPLACE(b.team_name, '[^[:alnum:]]', ''))
ORDER  BY a.country, a.team_name;

PROMPT --- every team has exactly one FOOTBALL_DATA spelling (expected: 0)
SELECT COUNT(*) AS teams_without_spelling
FROM   teams t
WHERE  NOT EXISTS (SELECT 1 FROM team_name_map m
                   WHERE m.team_id = t.team_id AND m.source = 'FOOTBALL_DATA');

SPOOL OFF
PROMPT === Script finished ===

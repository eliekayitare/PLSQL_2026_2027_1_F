-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4a (part 3) : One club, two spellings in the source
--
-- The quality check in 04 found two clubs that football-data.co.uk spells
-- in two ways. Evidence that each pair is ONE club (staging, run 22):
--   Argentina  'Colon Santa FE' 2012/13 .. part of 2022, then
--              'Colon Santa Fe' rest of 2022 and 2023  (both in 2022)
--   Norway     'Ham-Kam'        2022 .. part of 2023, then
--              'HamKam'         rest of 2023 .. 2026   (both in 2023)
-- The newer spelling is kept as the team; the other becomes a second
-- spelling of it in TEAM_NAME_MAP, so matches from either spelling load
-- onto the same club.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/05_merge_team_spellings.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN team_name   FORMAT A20
COLUMN source_name FORMAT A20
COLUMN other_name  FORMAT A20
COLUMN country     FORMAT A10

SPOOL docs/evidence/phase3/phase3_step04a3_merge_team_spellings.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

PROMPT === 1. Recompile ETL_LOAD_PKG (adds merge_team_spelling) ===
@@etl_load_pkg.sql
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'ETL_LOAD_PKG' ORDER BY object_type;

PROMPT === 2. Evidence: when each spelling is used (home matches per season) ===
SELECT TRIM(home_team) AS team_name, TRIM(season) AS season, COUNT(*) AS home_matches
FROM   stg_fd_extra_matches
WHERE  run_id = (SELECT run_id FROM etl_runs WHERE source = 'FOOTBALL_DATA' AND status = 'RUNNING')
AND    TRIM(home_team) IN ('Colon Santa FE', 'Colon Santa Fe', 'HamKam', 'Ham-Kam')
GROUP  BY TRIM(home_team), TRIM(season)
ORDER  BY 1, 2;

PROMPT === 3. Merge ===
BEGIN
  etl_load_pkg.merge_team_spelling('Argentina', p_keep_name => 'Colon Santa Fe', p_variant_name => 'Colon Santa FE');
  etl_load_pkg.merge_team_spelling('Norway',    p_keep_name => 'HamKam',         p_variant_name => 'Ham-Kam');
END;
/
COMMIT;

PROMPT === 4. Merge again: must report "already merged" (idempotent) ===
BEGIN
  etl_load_pkg.merge_team_spelling('Argentina', p_keep_name => 'Colon Santa Fe', p_variant_name => 'Colon Santa FE');
  etl_load_pkg.merge_team_spelling('Norway',    p_keep_name => 'HamKam',         p_variant_name => 'Ham-Kam');
END;
/

PROMPT === 5. Reload reference data: must add 0 rows (duplicates do not come back) ===
DECLARE
  v_run NUMBER;
BEGIN
  SELECT run_id INTO v_run FROM etl_runs WHERE source = 'FOOTBALL_DATA' AND status = 'RUNNING';
  etl_load_pkg.load_reference_data(v_run);
END;
/
COMMIT;

PROMPT === 6. Verification ===
PROMPT --- both spellings now point to ONE team
SELECT m.country, m.source_name, m.team_id, t.team_name
FROM   team_name_map m JOIN teams t ON t.team_id = m.team_id
WHERE  m.source_name IN ('Colon Santa FE', 'Colon Santa Fe', 'HamKam', 'Ham-Kam')
ORDER  BY m.country, m.source_name;

PROMPT --- duplicate-spelling check again (expected: no rows)
SELECT a.country, a.team_name, b.team_name AS other_name
FROM   teams a JOIN teams b
  ON   a.country = b.country AND a.team_id < b.team_id
 AND   UPPER(REGEXP_REPLACE(a.team_name, '[^[:alnum:]]', ''))
     = UPPER(REGEXP_REPLACE(b.team_name, '[^[:alnum:]]', ''));

SELECT (SELECT COUNT(*) FROM teams)         AS teams,
       (SELECT COUNT(*) FROM team_name_map) AS spellings
FROM   dual;

SPOOL OFF
PROMPT === Script finished ===

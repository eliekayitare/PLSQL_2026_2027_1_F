-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4c (part 1) : Objects for linking Transfermarkt data
--
--   V_TM_GAMES_TYPED  staged Transfermarkt games with typed values
--   ETL_TM_CLUB_MAP   global temporary table: the club -> team decision of
--                     one link run, with its votes (evidence before commit)
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/09_create_tm_link_objects.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO ON
SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A12

SPOOL docs/evidence/phase3/phase3_step04c1_tm_link_objects.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

CREATE OR REPLACE VIEW v_tm_games_typed AS
SELECT s.run_id, s.source_file, s.source_line, s.raw_record, s.parse_error,
       TO_NUMBER(TRIM(s.game_id)      DEFAULT NULL ON CONVERSION ERROR) AS game_id,
       TRIM(s.competition_id)                                            AS competition_code,
       TO_NUMBER(TRIM(s.season)       DEFAULT NULL ON CONVERSION ERROR) AS season_start,
       TO_DATE(TRIM(s.game_date)      DEFAULT NULL ON CONVERSION ERROR, 'YYYY-MM-DD') AS game_date,
       TO_NUMBER(TRIM(s.home_club_id) DEFAULT NULL ON CONVERSION ERROR) AS home_club_id,
       TO_NUMBER(TRIM(s.away_club_id) DEFAULT NULL ON CONVERSION ERROR) AS away_club_id,
       etl_util_pkg.to_num(s.home_club_goals)                           AS home_goals,
       etl_util_pkg.to_num(s.away_club_goals)                           AS away_goals,
       TRIM(s.home_club_name)                                            AS home_club_name,
       TRIM(s.away_club_name)                                            AS away_club_name,
       TRIM(s.referee)                                                   AS referee_name,
       TRIM(s.home_club_formation)                                       AS home_formation,
       TRIM(s.away_club_formation)                                       AS away_formation
FROM   stg_tm_games s;

COMMENT ON TABLE v_tm_games_typed IS 'Staged Transfermarkt games with typed values (NULL where a value is not valid)';

CREATE GLOBAL TEMPORARY TABLE etl_tm_club_map (
  club_id          NUMBER(10),
  club_name        VARCHAR2(200),
  team_id          NUMBER(6),
  votes            NUMBER,
  runner_up_votes  NUMBER
) ON COMMIT DELETE ROWS;

COMMENT ON TABLE etl_tm_club_map IS 'Session work area: Transfermarkt club -> team decision with its votes';

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('V_TM_GAMES_TYPED', 'ETL_TM_CLUB_MAP') ORDER BY object_name;

SPOOL OFF

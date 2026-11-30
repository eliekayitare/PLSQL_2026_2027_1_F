-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.1 : Staging tables (the landing zone for raw data)
--
--   STG_FD_MATCHES        football-data.co.uk main leagues (all 22 divisions)
--   STG_FD_EXTRA_MATCHES  football-data.co.uk extra leagues (16 countries)
--   STG_TM_CLUBS          Transfermarkt clubs
--   STG_TM_GAMES          Transfermarkt games          (scope: Premier League)
--   STG_TM_PLAYERS        Transfermarkt players        (scope: Premier League)
--   STG_TM_APPEARANCES    Transfermarkt appearances    (scope: Premier League)
--   STG_TM_LINEUPS        Transfermarkt lineups        (scope: Premier League)
--   STG_TM_EVENTS         Transfermarkt match events   (scope: Premier League)
--
-- Why staging? Every data column is TEXT (VARCHAR2): a row with a bad date,
-- a letter in a number column or a missing field still lands here, so the
-- PL/SQL validation can see it and send it to REJECTED_RECORDS with a
-- reason. With typed columns, bad rows would just fail and vanish.
--
-- Every staging row also records where it came from (run, file, line) and
-- the raw line exactly as read. Column names follow the source files.
--
-- The Python loader connects as TACTICAL_APP, which receives INSERT and
-- SELECT on these tables only (through TIS_APP_ROLE) - nothing else.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/01_create_staging_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN table_name FORMAT A22
COLUMN grantee    FORMAT A14
COLUMN privilege  FORMAT A10
COLUMN comments   FORMAT A100 WORD_WRAPPED

SPOOL docs/evidence/phase3/phase3_step01_staging_tables.txt

-- ---------------------------------------------------------------------
-- 1. Safety check: right account, right container.
-- ---------------------------------------------------------------------
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 2. football-data.co.uk, main leagues (one row per CSV line)
--    Older files name the average odds BbAvH/D/A, newer ones AvgH/D/A:
--    both are kept as-is; the load step decides which to use.
-- ---------------------------------------------------------------------
CREATE TABLE stg_fd_matches (
  run_id       NUMBER(8)      CONSTRAINT nn_stg_fd_run NOT NULL
                              CONSTRAINT fk_stg_fd_run REFERENCES etl_runs (run_id),
  source_file  VARCHAR2(100)  CONSTRAINT nn_stg_fd_file NOT NULL,
  source_line  NUMBER(9)      CONSTRAINT nn_stg_fd_line NOT NULL,
  raw_record   VARCHAR2(4000) CONSTRAINT nn_stg_fd_raw NOT NULL,
  parse_error  VARCHAR2(30),
  div          VARCHAR2(10),   match_date   VARCHAR2(20),   kickoff_time VARCHAR2(10),
  home_team    VARCHAR2(100),  away_team    VARCHAR2(100),
  fthg         VARCHAR2(10),   ftag         VARCHAR2(10),   ftr          VARCHAR2(5),
  hthg         VARCHAR2(10),   htag         VARCHAR2(10),   htr          VARCHAR2(5),
  referee      VARCHAR2(100),  attendance   VARCHAR2(20),
  hs           VARCHAR2(10),   as_          VARCHAR2(10),
  hst          VARCHAR2(10),   ast          VARCHAR2(10),
  hf           VARCHAR2(10),   af           VARCHAR2(10),
  hc           VARCHAR2(10),   ac           VARCHAR2(10),
  hy           VARCHAR2(10),   ay           VARCHAR2(10),
  hr           VARCHAR2(10),   ar           VARCHAR2(10),
  hxg          VARCHAR2(10),   axg          VARCHAR2(10),
  b365h        VARCHAR2(10),   b365d        VARCHAR2(10),   b365a        VARCHAR2(10),
  avgh         VARCHAR2(10),   avgd         VARCHAR2(10),   avga         VARCHAR2(10),
  bbavh        VARCHAR2(10),   bbavd        VARCHAR2(10),   bbava        VARCHAR2(10),
  CONSTRAINT pk_stg_fd_matches PRIMARY KEY (run_id, source_file, source_line)
);

COMMENT ON TABLE  stg_fd_matches             IS 'Staging: football-data.co.uk main-league rows, all values as text';
COMMENT ON COLUMN stg_fd_matches.parse_error IS 'Set by the loader when a line could not be split into columns (e.g. MALFORMED_LINE, EMPTY_ROW)';
COMMENT ON COLUMN stg_fd_matches.as_         IS 'Source column AS (away shots); AS is an SQL keyword';

-- ---------------------------------------------------------------------
-- 3. football-data.co.uk, extra leagues (different file layout)
-- ---------------------------------------------------------------------
CREATE TABLE stg_fd_extra_matches (
  run_id       NUMBER(8)      CONSTRAINT nn_stg_fdx_run NOT NULL
                              CONSTRAINT fk_stg_fdx_run REFERENCES etl_runs (run_id),
  source_file  VARCHAR2(100)  CONSTRAINT nn_stg_fdx_file NOT NULL,
  source_line  NUMBER(9)      CONSTRAINT nn_stg_fdx_line NOT NULL,
  raw_record   VARCHAR2(4000) CONSTRAINT nn_stg_fdx_raw NOT NULL,
  parse_error  VARCHAR2(30),
  country      VARCHAR2(60),   league       VARCHAR2(100),  season       VARCHAR2(20),
  match_date   VARCHAR2(20),   kickoff_time VARCHAR2(10),
  home_team    VARCHAR2(100),  away_team    VARCHAR2(100),
  hg           VARCHAR2(10),   ag           VARCHAR2(10),   res          VARCHAR2(5),
  avgch        VARCHAR2(10),   avgcd        VARCHAR2(10),   avgca        VARCHAR2(10),
  b365ch       VARCHAR2(10),   b365cd       VARCHAR2(10),   b365ca       VARCHAR2(10),
  CONSTRAINT pk_stg_fd_extra_matches PRIMARY KEY (run_id, source_file, source_line)
);

COMMENT ON TABLE stg_fd_extra_matches IS 'Staging: football-data.co.uk extra-league rows (results and closing odds only), all values as text';

-- ---------------------------------------------------------------------
-- 4. Transfermarkt (gzip CSV files)
-- ---------------------------------------------------------------------
CREATE TABLE stg_tm_clubs (
  run_id                   NUMBER(8)      CONSTRAINT nn_stg_tmc_run NOT NULL
                                          CONSTRAINT fk_stg_tmc_run REFERENCES etl_runs (run_id),
  source_file              VARCHAR2(100)  CONSTRAINT nn_stg_tmc_file NOT NULL,
  source_line              NUMBER(9)      CONSTRAINT nn_stg_tmc_line NOT NULL,
  raw_record               VARCHAR2(4000) CONSTRAINT nn_stg_tmc_raw NOT NULL,
  parse_error              VARCHAR2(30),
  club_id                  VARCHAR2(20),
  club_name                VARCHAR2(200),
  domestic_competition_id  VARCHAR2(20),
  CONSTRAINT pk_stg_tm_clubs PRIMARY KEY (run_id, source_file, source_line)
);

CREATE TABLE stg_tm_games (
  run_id               NUMBER(8)      CONSTRAINT nn_stg_tmg_run NOT NULL
                                      CONSTRAINT fk_stg_tmg_run REFERENCES etl_runs (run_id),
  source_file          VARCHAR2(100)  CONSTRAINT nn_stg_tmg_file NOT NULL,
  source_line          NUMBER(9)      CONSTRAINT nn_stg_tmg_line NOT NULL,
  raw_record           VARCHAR2(4000) CONSTRAINT nn_stg_tmg_raw NOT NULL,
  parse_error          VARCHAR2(30),
  game_id              VARCHAR2(20),   competition_id   VARCHAR2(20),  season        VARCHAR2(10),
  round                VARCHAR2(50),   game_date        VARCHAR2(20),
  home_club_id         VARCHAR2(20),   away_club_id     VARCHAR2(20),
  home_club_goals      VARCHAR2(10),   away_club_goals  VARCHAR2(10),
  home_club_name       VARCHAR2(200),  away_club_name   VARCHAR2(200),
  referee              VARCHAR2(100),  attendance       VARCHAR2(20),
  home_club_formation  VARCHAR2(40),   away_club_formation VARCHAR2(40),
  CONSTRAINT pk_stg_tm_games PRIMARY KEY (run_id, source_file, source_line)
);

CREATE TABLE stg_tm_players (
  run_id                  NUMBER(8)      CONSTRAINT nn_stg_tmp_run NOT NULL
                                         CONSTRAINT fk_stg_tmp_run REFERENCES etl_runs (run_id),
  source_file             VARCHAR2(100)  CONSTRAINT nn_stg_tmp_file NOT NULL,
  source_line             NUMBER(9)      CONSTRAINT nn_stg_tmp_line NOT NULL,
  raw_record              VARCHAR2(4000) CONSTRAINT nn_stg_tmp_raw NOT NULL,
  parse_error             VARCHAR2(30),
  player_id               VARCHAR2(20),   player_name   VARCHAR2(200),
  date_of_birth           VARCHAR2(30),   position      VARCHAR2(30),   sub_position VARCHAR2(40),
  foot                    VARCHAR2(10),   height_in_cm  VARCHAR2(10),
  country_of_citizenship  VARCHAR2(100),  current_club_id VARCHAR2(20),
  CONSTRAINT pk_stg_tm_players PRIMARY KEY (run_id, source_file, source_line)
);

CREATE TABLE stg_tm_appearances (
  run_id          NUMBER(8)      CONSTRAINT nn_stg_tma_run NOT NULL
                                 CONSTRAINT fk_stg_tma_run REFERENCES etl_runs (run_id),
  source_file     VARCHAR2(100)  CONSTRAINT nn_stg_tma_file NOT NULL,
  source_line     NUMBER(9)      CONSTRAINT nn_stg_tma_line NOT NULL,
  raw_record      VARCHAR2(4000) CONSTRAINT nn_stg_tma_raw NOT NULL,
  parse_error     VARCHAR2(30),
  appearance_id   VARCHAR2(40),   game_id        VARCHAR2(20),   player_id     VARCHAR2(20),
  player_club_id  VARCHAR2(20),   game_date      VARCHAR2(20),   competition_id VARCHAR2(20),
  yellow_cards    VARCHAR2(10),   red_cards      VARCHAR2(10),
  goals           VARCHAR2(10),   assists        VARCHAR2(10),   minutes_played VARCHAR2(10),
  CONSTRAINT pk_stg_tm_appearances PRIMARY KEY (run_id, source_file, source_line)
);

CREATE TABLE stg_tm_lineups (
  run_id          NUMBER(8)      CONSTRAINT nn_stg_tml_run NOT NULL
                                 CONSTRAINT fk_stg_tml_run REFERENCES etl_runs (run_id),
  source_file     VARCHAR2(100)  CONSTRAINT nn_stg_tml_file NOT NULL,
  source_line     NUMBER(9)      CONSTRAINT nn_stg_tml_line NOT NULL,
  raw_record      VARCHAR2(4000) CONSTRAINT nn_stg_tml_raw NOT NULL,
  parse_error     VARCHAR2(30),
  game_id         VARCHAR2(20),   player_id     VARCHAR2(20),   club_id      VARCHAR2(20),
  lineup_type     VARCHAR2(30),   position      VARCHAR2(40),   shirt_number VARCHAR2(10),
  team_captain    VARCHAR2(5),
  CONSTRAINT pk_stg_tm_lineups PRIMARY KEY (run_id, source_file, source_line)
);

CREATE TABLE stg_tm_events (
  run_id            NUMBER(8)      CONSTRAINT nn_stg_tme_run NOT NULL
                                   CONSTRAINT fk_stg_tme_run REFERENCES etl_runs (run_id),
  source_file       VARCHAR2(100)  CONSTRAINT nn_stg_tme_file NOT NULL,
  source_line       NUMBER(9)      CONSTRAINT nn_stg_tme_line NOT NULL,
  raw_record        VARCHAR2(4000) CONSTRAINT nn_stg_tme_raw NOT NULL,
  parse_error       VARCHAR2(30),
  game_event_id     VARCHAR2(60),   game_id       VARCHAR2(20),   event_minute VARCHAR2(10),
  event_type        VARCHAR2(30),   club_id       VARCHAR2(20),   player_id    VARCHAR2(20),
  description       VARCHAR2(400),  player_in_id  VARCHAR2(20),   player_assist_id VARCHAR2(20),
  CONSTRAINT pk_stg_tm_events PRIMARY KEY (run_id, source_file, source_line)
);

COMMENT ON TABLE stg_tm_clubs       IS 'Staging: Transfermarkt clubs, all values as text';
COMMENT ON TABLE stg_tm_games       IS 'Staging: Transfermarkt games (Premier League scope), all values as text';
COMMENT ON TABLE stg_tm_players     IS 'Staging: Transfermarkt players who appeared in scope, all values as text';
COMMENT ON TABLE stg_tm_appearances IS 'Staging: Transfermarkt appearances (Premier League scope), all values as text';
COMMENT ON TABLE stg_tm_lineups     IS 'Staging: Transfermarkt lineups (Premier League scope), all values as text';
COMMENT ON TABLE stg_tm_events      IS 'Staging: Transfermarkt match events incl. free-text descriptions (Premier League scope)';

-- ---------------------------------------------------------------------
-- 5. Least privilege: the loader (TACTICAL_APP via TIS_APP_ROLE) may
--    INSERT and SELECT staging rows - nothing more. Moving data into the
--    core tables is done by PL/SQL owned by TACTICAL_ADMIN (Task 3.3).
-- ---------------------------------------------------------------------
GRANT SELECT, INSERT ON stg_fd_matches       TO tis_app_role;
GRANT SELECT, INSERT ON stg_fd_extra_matches TO tis_app_role;
GRANT SELECT, INSERT ON stg_tm_clubs         TO tis_app_role;
GRANT SELECT, INSERT ON stg_tm_games         TO tis_app_role;
GRANT SELECT, INSERT ON stg_tm_players       TO tis_app_role;
GRANT SELECT, INSERT ON stg_tm_appearances   TO tis_app_role;
GRANT SELECT, INSERT ON stg_tm_lineups       TO tis_app_role;
GRANT SELECT, INSERT ON stg_tm_events        TO tis_app_role;

-- ---------------------------------------------------------------------
-- 6. Verification
-- ---------------------------------------------------------------------
SELECT t.table_name,
       (SELECT COUNT(*) FROM user_tab_columns c WHERE c.table_name = t.table_name) AS column_count,
       (SELECT COUNT(*) FROM user_tab_columns c WHERE c.table_name = t.table_name
                                                AND c.data_type <> 'VARCHAR2') AS non_text_columns
FROM   user_tables t
WHERE  t.table_name LIKE 'STG\_%' ESCAPE '\'
ORDER  BY t.table_name;

-- Every grant this schema has given so far (should be staging only)
SELECT table_name, grantee, privilege
FROM   user_tab_privs_made
ORDER  BY table_name, privilege;

SELECT COUNT(*) AS tables_in_schema FROM user_tables;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_staging_privileges.sql ===

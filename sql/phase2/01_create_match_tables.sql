-- =====================================================================
-- Tactical Intelligence System
-- Phase 2 / Task 2.6 : Match-data tables (subject area 1 of the data model)
--
--   COMPETITIONS, SEASONS, TEAMS, TEAM_NAME_MAP, REFEREES,
--   MATCHES, MATCH_TEAM_STATS, MATCH_ODDS
--   (MATCH_EVENTS is created with the player tables: it references PLAYERS.)
--
-- Run AS TACTICAL_ADMIN (the schema owner), from the project folder:
--     sqlplus tactical_admin@DESKTOP-6K26L23:1521/tactical_intelligence_system
--     SQL> @sql/phase2/01_create_match_tables.sql
--
-- Not re-runnable on purpose: if a table already exists the script stops
-- (ORA-00955) instead of silently dropping data.
-- Design: docs/design/data_model.md
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN table_name      FORMAT A18
COLUMN constraint_name FORMAT A30
COLUMN con_type        FORMAT A11
COLUMN col_list        FORMAT A42
COLUMN ref_table       FORMAT A18
COLUMN rule_text       FORMAT A70 WORD_WRAPPED
COLUMN index_name      FORMAT A30
COLUMN comments        FORMAT A80 WORD_WRAPPED

SPOOL docs/evidence/phase2/phase2_step06_match_tables.txt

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
-- 2. COMPETITIONS : one row per league, with the code each source uses.
-- ---------------------------------------------------------------------
CREATE TABLE competitions (
  competition_id    NUMBER(6)     GENERATED ALWAYS AS IDENTITY
                                  CONSTRAINT pk_competitions PRIMARY KEY,
  fd_code           VARCHAR2(10)  CONSTRAINT uk_competitions_fd_code UNIQUE,
  tm_code           VARCHAR2(10)  CONSTRAINT uk_competitions_tm_code UNIQUE,
  competition_name  VARCHAR2(100) CONSTRAINT nn_competitions_name NOT NULL,
  country           VARCHAR2(60)  CONSTRAINT nn_competitions_country NOT NULL,
  tier              NUMBER(2)     CONSTRAINT ck_competitions_tier CHECK (tier BETWEEN 1 AND 10),
  created_at        TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT ck_competitions_has_code CHECK (fd_code IS NOT NULL OR tm_code IS NOT NULL)
);

COMMENT ON TABLE  competitions         IS 'Football leagues, with the code used by each data source';
COMMENT ON COLUMN competitions.fd_code IS 'football-data.co.uk division code, e.g. E0 = English Premier League';
COMMENT ON COLUMN competitions.tm_code IS 'Transfermarkt competition id, e.g. GB1 = English Premier League';
COMMENT ON COLUMN competitions.tier    IS '1 = top division of the country';

-- ---------------------------------------------------------------------
-- 3. SEASONS : split seasons (2025/26) and calendar seasons (2026).
-- ---------------------------------------------------------------------
CREATE TABLE seasons (
  season_id     NUMBER(4)    GENERATED ALWAYS AS IDENTITY
                             CONSTRAINT pk_seasons PRIMARY KEY,
  season_label  VARCHAR2(7)  CONSTRAINT nn_seasons_label NOT NULL
                             CONSTRAINT uk_seasons_label UNIQUE,
  start_year    NUMBER(4)    CONSTRAINT nn_seasons_start NOT NULL,
  end_year      NUMBER(4)    CONSTRAINT nn_seasons_end NOT NULL,
  CONSTRAINT uk_seasons_years      UNIQUE (start_year, end_year),
  CONSTRAINT ck_seasons_start_year CHECK (start_year BETWEEN 1990 AND 2100),
  CONSTRAINT ck_seasons_end_year   CHECK (end_year IN (start_year, start_year + 1)),
  CONSTRAINT ck_seasons_label      CHECK (
       (end_year = start_year     AND season_label = TO_CHAR(start_year))
    OR (end_year = start_year + 1 AND season_label = TO_CHAR(start_year) || '/'
                                                   || SUBSTR(TO_CHAR(end_year), 3, 2)))
);

COMMENT ON TABLE  seasons              IS 'Football seasons: split (2025/26, Europe) or calendar (2026, e.g. Brazil, USA)';
COMMENT ON COLUMN seasons.season_label IS 'Display label, consistent with the years (checked by ck_seasons_label)';

-- ---------------------------------------------------------------------
-- 4. TEAMS and TEAM_NAME_MAP : one canonical club + every source spelling.
-- ---------------------------------------------------------------------
CREATE TABLE teams (
  team_id     NUMBER(6)     GENERATED ALWAYS AS IDENTITY
                            CONSTRAINT pk_teams PRIMARY KEY,
  team_name   VARCHAR2(100) CONSTRAINT nn_teams_name NOT NULL,
  country     VARCHAR2(60)  CONSTRAINT nn_teams_country NOT NULL,
  tm_club_id  NUMBER(10)    CONSTRAINT uk_teams_tm_club_id UNIQUE,
  created_at  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uk_teams_name_country UNIQUE (team_name, country)
);

COMMENT ON TABLE  teams            IS 'Football clubs, one row per real club with one canonical name';
COMMENT ON COLUMN teams.tm_club_id IS 'Transfermarkt club id (NULL for clubs not covered by Transfermarkt)';

CREATE TABLE team_name_map (
  map_id       NUMBER(8)     GENERATED ALWAYS AS IDENTITY
                             CONSTRAINT pk_team_name_map PRIMARY KEY,
  source       VARCHAR2(20)  CONSTRAINT nn_team_name_map_source NOT NULL
                             CONSTRAINT ck_team_name_map_source
                               CHECK (source IN ('FOOTBALL_DATA', 'TRANSFERMARKT')),
  country      VARCHAR2(60)  CONSTRAINT nn_team_name_map_country NOT NULL,
  source_name  VARCHAR2(100) CONSTRAINT nn_team_name_map_name NOT NULL,
  team_id      NUMBER(6)     CONSTRAINT nn_team_name_map_team NOT NULL
                             CONSTRAINT fk_team_name_map_team REFERENCES teams (team_id),
  CONSTRAINT uk_team_name_map UNIQUE (source, country, source_name)
);

CREATE INDEX ix_team_name_map_team ON team_name_map (team_id);

COMMENT ON TABLE  team_name_map             IS 'How each source spells each club, e.g. Man United -> Manchester United';
COMMENT ON COLUMN team_name_map.source_name IS 'Exact spelling found in the source file';

-- ---------------------------------------------------------------------
-- 5. REFEREES
-- ---------------------------------------------------------------------
CREATE TABLE referees (
  referee_id    NUMBER(6)     GENERATED ALWAYS AS IDENTITY
                              CONSTRAINT pk_referees PRIMARY KEY,
  referee_name  VARCHAR2(100) CONSTRAINT nn_referees_name NOT NULL
                              CONSTRAINT uk_referees_name UNIQUE
);

COMMENT ON TABLE referees IS 'Match officials (football-data.co.uk spelling first, Transfermarkt otherwise)';

-- ---------------------------------------------------------------------
-- 6. MATCHES : the centre of the schema.
-- ---------------------------------------------------------------------
CREATE TABLE matches (
  match_id        NUMBER(10)   GENERATED ALWAYS AS IDENTITY
                               CONSTRAINT pk_matches PRIMARY KEY,
  competition_id  NUMBER(6)    CONSTRAINT nn_matches_competition NOT NULL
                               CONSTRAINT fk_matches_competition REFERENCES competitions (competition_id),
  season_id       NUMBER(4)    CONSTRAINT nn_matches_season NOT NULL
                               CONSTRAINT fk_matches_season REFERENCES seasons (season_id),
  match_date      DATE         CONSTRAINT nn_matches_date NOT NULL,
  kickoff_time    VARCHAR2(5)  CONSTRAINT ck_matches_kickoff
                                 CHECK (REGEXP_LIKE(kickoff_time, '^([01][0-9]|2[0-3]):[0-5][0-9]$')),
  home_team_id    NUMBER(6)    CONSTRAINT nn_matches_home NOT NULL
                               CONSTRAINT fk_matches_home_team REFERENCES teams (team_id),
  away_team_id    NUMBER(6)    CONSTRAINT nn_matches_away NOT NULL
                               CONSTRAINT fk_matches_away_team REFERENCES teams (team_id),
  referee_id      NUMBER(6)    CONSTRAINT fk_matches_referee REFERENCES referees (referee_id),
  home_goals      NUMBER(2)    CONSTRAINT ck_matches_home_goals CHECK (home_goals >= 0),
  away_goals      NUMBER(2)    CONSTRAINT ck_matches_away_goals CHECK (away_goals >= 0),
  ht_home_goals   NUMBER(2),
  ht_away_goals   NUMBER(2),
  result          CHAR(1)      CONSTRAINT ck_matches_result CHECK (result IN ('H', 'D', 'A')),
  match_status    VARCHAR2(10) DEFAULT 'PLAYED'
                               CONSTRAINT nn_matches_status NOT NULL
                               CONSTRAINT ck_matches_status_value CHECK (match_status IN ('PLAYED', 'SCHEDULED')),
  attendance      NUMBER(7)    CONSTRAINT ck_matches_attendance CHECK (attendance >= 0),
  tm_game_id      NUMBER(10)   CONSTRAINT uk_matches_tm_game_id UNIQUE,
  source_file     VARCHAR2(60),
  created_at      TIMESTAMP    DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT uk_matches_fixture       UNIQUE (competition_id, match_date, home_team_id, away_team_id),
  CONSTRAINT ck_matches_teams_differ  CHECK (home_team_id <> away_team_id),
  -- half-time goals cannot exceed full-time goals (multi-column rule = table-level constraint)
  CONSTRAINT ck_matches_ht_home       CHECK (ht_home_goals BETWEEN 0 AND home_goals),
  CONSTRAINT ck_matches_ht_away       CHECK (ht_away_goals BETWEEN 0 AND away_goals),
  -- a played match has a score and a result; a scheduled one has neither
  CONSTRAINT ck_matches_status_score  CHECK (
       (match_status = 'PLAYED'    AND home_goals IS NOT NULL AND away_goals IS NOT NULL AND result IS NOT NULL)
    OR (match_status = 'SCHEDULED' AND home_goals IS NULL     AND away_goals IS NULL     AND result IS NULL)),
  -- the result letter must agree with the score
  CONSTRAINT ck_matches_result_score  CHECK (
       result IS NULL
    OR (result = 'H' AND home_goals > away_goals)
    OR (result = 'D' AND home_goals = away_goals)
    OR (result = 'A' AND home_goals < away_goals))
);

-- Oracle does not index foreign keys automatically: index the ones we join/filter on.
CREATE INDEX ix_matches_home_team ON matches (home_team_id, match_date);
CREATE INDEX ix_matches_away_team ON matches (away_team_id, match_date);
CREATE INDEX ix_matches_season    ON matches (season_id);
CREATE INDEX ix_matches_referee   ON matches (referee_id);
CREATE INDEX ix_matches_date      ON matches (match_date);

COMMENT ON TABLE  matches              IS 'One row per match (played or scheduled)';
COMMENT ON COLUMN matches.result       IS 'Full-time result: H = home win, D = draw, A = away win';
COMMENT ON COLUMN matches.match_status IS 'PLAYED (has a score) or SCHEDULED (upcoming fixture, can be predicted)';
COMMENT ON COLUMN matches.tm_game_id   IS 'Transfermarkt game id, links player appearances to this match';
COMMENT ON COLUMN matches.source_file  IS 'Raw file the row was loaded from (traceability to manifest.csv)';

-- ---------------------------------------------------------------------
-- 7. MATCH_TEAM_STATS : one row per team per match (home and away).
-- ---------------------------------------------------------------------
CREATE TABLE match_team_stats (
  match_id         NUMBER(10)   CONSTRAINT fk_mts_match REFERENCES matches (match_id),
  team_id          NUMBER(6)    CONSTRAINT fk_mts_team  REFERENCES teams (team_id),
  is_home          CHAR(1)      CONSTRAINT nn_mts_is_home NOT NULL
                                CONSTRAINT ck_mts_is_home CHECK (is_home IN ('Y', 'N')),
  shots            NUMBER(3)    CONSTRAINT ck_mts_shots   CHECK (shots >= 0),
  shots_on_target  NUMBER(3)    CONSTRAINT ck_mts_sot     CHECK (shots_on_target >= 0),
  fouls            NUMBER(3)    CONSTRAINT ck_mts_fouls   CHECK (fouls >= 0),
  corners          NUMBER(3)    CONSTRAINT ck_mts_corners CHECK (corners >= 0),
  yellow_cards     NUMBER(2)    CONSTRAINT ck_mts_yellow  CHECK (yellow_cards >= 0),
  red_cards        NUMBER(2)    CONSTRAINT ck_mts_red     CHECK (red_cards >= 0),
  expected_goals   NUMBER(4,2)  CONSTRAINT ck_mts_xg      CHECK (expected_goals >= 0),
  CONSTRAINT pk_match_team_stats PRIMARY KEY (match_id, team_id),
  CONSTRAINT uk_mts_match_side   UNIQUE (match_id, is_home),
  CONSTRAINT ck_mts_sot_le_shots CHECK (shots_on_target <= shots)
);

CREATE INDEX ix_mts_team ON match_team_stats (team_id);

COMMENT ON TABLE  match_team_stats                IS 'Shots, fouls, corners, cards and xG for each team in each match';
COMMENT ON COLUMN match_team_stats.expected_goals IS 'xG, only published for recent English matches (NULL otherwise)';

-- ---------------------------------------------------------------------
-- 8. MATCH_ODDS : bookmaker decimal odds (the market baseline).
-- ---------------------------------------------------------------------
CREATE TABLE match_odds (
  match_id    NUMBER(10)   CONSTRAINT fk_match_odds_match REFERENCES matches (match_id),
  bookmaker   VARCHAR2(10) CONSTRAINT ck_match_odds_bookmaker CHECK (bookmaker = UPPER(bookmaker)),
  home_odds   NUMBER(7,2)  CONSTRAINT nn_match_odds_home NOT NULL CONSTRAINT ck_match_odds_home CHECK (home_odds > 1),
  draw_odds   NUMBER(7,2)  CONSTRAINT nn_match_odds_draw NOT NULL CONSTRAINT ck_match_odds_draw CHECK (draw_odds > 1),
  away_odds   NUMBER(7,2)  CONSTRAINT nn_match_odds_away NOT NULL CONSTRAINT ck_match_odds_away CHECK (away_odds > 1),
  CONSTRAINT pk_match_odds PRIMARY KEY (match_id, bookmaker)
);

COMMENT ON TABLE  match_odds           IS 'Pre-match decimal odds per bookmaker (B365 = Bet365, AVG = market average)';
COMMENT ON COLUMN match_odds.home_odds IS 'Decimal odds; implied probability = 1 / odds';

-- ---------------------------------------------------------------------
-- 9. Tests: the constraint tests live in a separate, re-runnable script
--    (sql/tests/test_match_tables.sql). Run it after this script.
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- 10. Verification
-- ---------------------------------------------------------------------
-- 10a. The 8 tables exist, live in TIS_DATA and are empty (no fake data).
SELECT t.table_name, t.tablespace_name,
       (SELECT COUNT(*) FROM user_tab_columns c WHERE c.table_name = t.table_name) AS column_count
FROM   user_tables t
ORDER  BY t.table_name;

SELECT 'competitions' AS table_name, COUNT(*) AS row_count FROM competitions UNION ALL
SELECT 'seasons',          COUNT(*) FROM seasons          UNION ALL
SELECT 'teams',            COUNT(*) FROM teams            UNION ALL
SELECT 'team_name_map',    COUNT(*) FROM team_name_map    UNION ALL
SELECT 'referees',         COUNT(*) FROM referees         UNION ALL
SELECT 'matches',          COUNT(*) FROM matches          UNION ALL
SELECT 'match_team_stats', COUNT(*) FROM match_team_stats UNION ALL
SELECT 'match_odds',       COUNT(*) FROM match_odds;

-- 10b. Constraint inspection (lecturer requirement 3):
--      every constraint with its type, columns, referenced table and rule.
SELECT c.table_name,
       c.constraint_name,
       DECODE(c.constraint_type, 'P', 'PRIMARY KEY', 'R', 'FOREIGN KEY',
                                 'U', 'UNIQUE',      'C', 'CHECK', c.constraint_type) AS con_type,
       (SELECT LISTAGG(cc.column_name, ', ') WITHIN GROUP (ORDER BY cc.position)
        FROM   user_cons_columns cc
        WHERE  cc.constraint_name = c.constraint_name) AS col_list,
       (SELECT r.table_name FROM user_constraints r
        WHERE  r.constraint_name = c.r_constraint_name) AS ref_table,
       c.search_condition_vc AS rule_text
FROM   user_constraints c
WHERE  c.constraint_name NOT LIKE 'SYS%'
ORDER  BY c.table_name, DECODE(c.constraint_type, 'P', 1, 'U', 2, 'R', 3, 4), c.constraint_name;

SELECT constraint_type, COUNT(*) AS how_many
FROM   user_constraints
GROUP  BY constraint_type
ORDER  BY constraint_type;

-- 10c. Indexes (primary/unique keys get one automatically; FK indexes are ours).
SELECT table_name, index_name, uniqueness
FROM   user_indexes
ORDER  BY table_name, index_name;

-- 10d. Table documentation stored in the data dictionary.
SELECT table_name, comments FROM user_tab_comments ORDER BY table_name;

SPOOL OFF
PROMPT === Script finished. Output saved to docs/evidence/phase2/phase2_step06_match_tables.txt ===

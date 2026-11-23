-- =====================================================================
--  02_staging.sql   (run as FOOTREF - Day 2)
--  Raw landing tables for the filtered Transfermarkt CSVs.
--  Every column is text on purpose: nothing is rejected at import,
--  pkg_etl converts and validates later and logs every problem.
--  Column order = column order written by filter_transfermarkt.py
-- =====================================================================

BEGIN
    FOR t IN (SELECT table_name FROM user_tables WHERE table_name LIKE 'STG\_%' ESCAPE '\') LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' PURGE';
    END LOOP;
END;
/

CREATE TABLE stg_games (
    game_id VARCHAR2(20), competition_id VARCHAR2(10), season VARCHAR2(10),
    round VARCHAR2(60), game_date VARCHAR2(20),
    home_club_id VARCHAR2(20), away_club_id VARCHAR2(20),
    home_club_goals VARCHAR2(5), away_club_goals VARCHAR2(5),
    home_club_name VARCHAR2(120), away_club_name VARCHAR2(120),
    stadium VARCHAR2(120), attendance VARCHAR2(15), referee VARCHAR2(120),
    url VARCHAR2(300)
);

CREATE TABLE stg_game_events (
    game_event_id VARCHAR2(40), game_id VARCHAR2(20), minute VARCHAR2(10),
    type VARCHAR2(20), club_id VARCHAR2(20), player_id VARCHAR2(20),
    description VARCHAR2(400), player_in_id VARCHAR2(20), player_assist_id VARCHAR2(20)
);

CREATE TABLE stg_game_lineups (
    game_lineups_id VARCHAR2(60), game_id VARCHAR2(20), club_id VARCHAR2(20),
    player_id VARCHAR2(20), player_name VARCHAR2(120), type VARCHAR2(20),
    position VARCHAR2(40), shirt_number VARCHAR2(10), team_captain VARCHAR2(5)
);

CREATE TABLE stg_appearances (
    appearance_id VARCHAR2(40), game_id VARCHAR2(20), player_id VARCHAR2(20),
    player_club_id VARCHAR2(20), yellow_cards VARCHAR2(5), red_cards VARCHAR2(5),
    goals VARCHAR2(5), assists VARCHAR2(5), minutes_played VARCHAR2(5)
);

CREATE TABLE stg_clubs (
    club_id VARCHAR2(20), name VARCHAR2(120), domestic_competition_id VARCHAR2(10),
    stadium_name VARCHAR2(120), stadium_seats VARCHAR2(10)
);

CREATE TABLE stg_players (
    player_id VARCHAR2(20), name VARCHAR2(120), position VARCHAR2(40),
    country_of_citizenship VARCHAR2(60), date_of_birth VARCHAR2(30)
);

CREATE TABLE stg_competitions (
    competition_id VARCHAR2(10), name VARCHAR2(120), country_name VARCHAR2(60)
);

-- our manual enrichment files (Day 3)
CREATE TABLE stg_referee_country (
    referee_name VARCHAR2(120), matches VARCHAR2(5),
    country_name VARCHAR2(60), source_url VARCHAR2(300)
);

CREATE TABLE stg_club_country (
    club_id VARCHAR2(20), club_name VARCHAR2(120),
    country_name VARCHAR2(60), source_url VARCHAR2(300)
);

CREATE TABLE stg_stadium_capacity (
    stadium_name VARCHAR2(120), matches VARCHAR2(5), capacity_from_clubs VARCHAR2(10),
    capacity VARCHAR2(10), source_url VARCHAR2(300)
);

-- After importing (SQL Developer: right-click table > Import Data),
-- these counts must equal the CSV line counts minus the header line:
SELECT 'stg_games' AS tbl, COUNT(*) AS n FROM stg_games
UNION ALL SELECT 'stg_game_events',  COUNT(*) FROM stg_game_events
UNION ALL SELECT 'stg_game_lineups', COUNT(*) FROM stg_game_lineups
UNION ALL SELECT 'stg_appearances',  COUNT(*) FROM stg_appearances
UNION ALL SELECT 'stg_clubs',        COUNT(*) FROM stg_clubs
UNION ALL SELECT 'stg_players',      COUNT(*) FROM stg_players
UNION ALL SELECT 'stg_competitions', COUNT(*) FROM stg_competitions;


-- ---------------------------------------------------------------------
-- Day 2 PROFILING QUERIES (save the results in your notes)
-- ---------------------------------------------------------------------

-- every round label (we build round_map from this)
SELECT season, round, COUNT(*) AS games FROM stg_games GROUP BY season, round ORDER BY season, round;

-- event types
SELECT type, COUNT(*) FROM stg_game_events GROUP BY type ORDER BY 2 DESC;

-- card description patterns (we confirm the parsing rules from this)
SELECT REGEXP_REPLACE(description, '[0-9]+\.', '#.') AS pattern, COUNT(*) AS n
FROM   stg_game_events WHERE type = 'Cards'
GROUP  BY REGEXP_REPLACE(description, '[0-9]+\.', '#.')
ORDER  BY n DESC FETCH FIRST 40 ROWS ONLY;

-- missing values in the fields we depend on
SELECT COUNT(*) AS games,
       SUM(CASE WHEN referee    IS NULL THEN 1 ELSE 0 END) AS no_referee,
       SUM(CASE WHEN stadium    IS NULL THEN 1 ELSE 0 END) AS no_stadium,
       SUM(CASE WHEN attendance IS NULL OR attendance = '0' THEN 1 ELSE 0 END) AS no_attendance
FROM   stg_games;

-- clubs that appear in games but not in clubs.csv (become stubs)
SELECT DISTINCT g.home_club_id AS club_id, g.home_club_name AS club_name
FROM   stg_games g
WHERE  NOT EXISTS (SELECT 1 FROM stg_clubs c WHERE c.club_id = g.home_club_id)
UNION
SELECT DISTINCT g.away_club_id, g.away_club_name
FROM   stg_games g
WHERE  NOT EXISTS (SELECT 1 FROM stg_clubs c WHERE c.club_id = g.away_club_id);

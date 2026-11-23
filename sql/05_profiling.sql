-- =====================================================================
--  05_profiling.sql   (run as FOOTREF - Day 2)
--  Looks at the real data BEFORE we write the loading package.
--  Run with F5, then copy ALL of the Script Output and send it.
-- =====================================================================

SET SQLFORMAT ansiconsole
SET PAGESIZE 200

PROMPT ===== P1. Round labels per season (builds round_map) =====
SELECT season, round, COUNT(*) AS games
FROM   stg_games
GROUP  BY season, round
ORDER  BY season, MIN(game_date);

PROMPT ===== P2. Event types =====
SELECT type, COUNT(*) AS n
FROM   stg_game_events
GROUP  BY type
ORDER  BY n DESC;

PROMPT ===== P3. Card description patterns (numbers replaced by #) =====
SELECT REGEXP_REPLACE(description, '[0-9]+', '#') AS pattern, COUNT(*) AS n
FROM   stg_game_events
WHERE  type = 'Cards'
GROUP  BY REGEXP_REPLACE(description, '[0-9]+', '#')
ORDER  BY n DESC
FETCH  FIRST 40 ROWS ONLY;

PROMPT ===== P4. Missing values in games =====
SELECT COUNT(*)                                                         AS games,
       SUM(CASE WHEN referee IS NULL THEN 1 ELSE 0 END)                 AS no_referee,
       SUM(CASE WHEN stadium IS NULL THEN 1 ELSE 0 END)                 AS no_stadium,
       SUM(CASE WHEN attendance IS NULL OR attendance IN ('0', '0.0') THEN 1 ELSE 0 END) AS no_attendance,
       SUM(CASE WHEN home_club_goals IS NULL THEN 1 ELSE 0 END)         AS no_score,
       MIN(game_date) AS first_date,
       MAX(game_date) AS last_date
FROM   stg_games;

PROMPT ===== P5. Sample raw values (date, attendance, goals format) =====
SELECT game_id, game_date, attendance, home_club_goals, away_club_goals, referee
FROM   stg_games
FETCH  FIRST 5 ROWS ONLY;

PROMPT ===== P6. Clubs missing from clubs.csv (become stubs) =====
SELECT club_id, MAX(club_name) AS club_name, COUNT(*) AS games
FROM  (SELECT home_club_id AS club_id, home_club_name AS club_name FROM stg_games
       UNION ALL
       SELECT away_club_id, away_club_name FROM stg_games) g
WHERE  NOT EXISTS (SELECT 1 FROM stg_clubs c WHERE c.club_id = g.club_id)
GROUP  BY club_id
ORDER  BY games DESC;

PROMPT ===== P7. Event minutes and missing ids =====
SELECT type,
       MIN(TO_NUMBER(minute))                            AS min_minute,
       MAX(TO_NUMBER(minute))                            AS max_minute,
       SUM(CASE WHEN minute IS NULL THEN 1 ELSE 0 END)   AS no_minute,
       SUM(CASE WHEN player_id IS NULL THEN 1 ELSE 0 END) AS no_player,
       SUM(CASE WHEN club_id IS NULL THEN 1 ELSE 0 END)  AS no_club
FROM   stg_game_events
GROUP  BY type;

PROMPT ===== P8. Goal descriptions that mention own goals =====
SELECT REGEXP_REPLACE(description, '[0-9]+', '#') AS pattern, COUNT(*) AS n
FROM   stg_game_events
WHERE  type = 'Goals' AND LOWER(description) LIKE '%own%'
GROUP  BY REGEXP_REPLACE(description, '[0-9]+', '#')
ORDER  BY n DESC;

PROMPT ===== P9. Lineup types and captain flag values =====
SELECT type, team_captain, COUNT(*) AS n
FROM   stg_game_lineups
GROUP  BY type, team_captain
ORDER  BY n DESC;

PROMPT ===== P10. Duplicate event ids (should be 0 rows) =====
SELECT game_event_id, COUNT(*) AS n
FROM   stg_game_events
GROUP  BY game_event_id
HAVING COUNT(*) > 1;

PROMPT ===== P11. Busiest referees (top 15) =====
SELECT referee, COUNT(*) AS games
FROM   stg_games
GROUP  BY referee
ORDER  BY games DESC
FETCH  FIRST 15 ROWS ONLY;

PROMPT ===== DONE =====

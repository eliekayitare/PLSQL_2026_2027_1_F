
INSERT INTO games (
    game_id,
    game_date,
    season,
    home_team_id,
    away_team_id,
    home_score,
    away_score
)
SELECT
    TO_NUMBER(g.game_id),
    TO_DATE(g.game_date, 'YYYY-MM-DD'),
    '2025-26',
    h.team_id,
    a.team_id,
    NULL,
    NULL
FROM (
    SELECT
        s.game_id,
        MIN(s.game_date) AS game_date,
        MAX(CASE
            WHEN s.home_away = 'home'
            THEN s.team
        END) AS home_code,
        MAX(CASE
            WHEN s.home_away = 'away'
            THEN s.team
        END) AS away_code
    FROM stg_nba_box_scores s
    WHERE s.game_id IN (
        SELECT TO_CHAR(game_id)
        FROM clean_nba_stats
    )
    GROUP BY s.game_id
    HAVING COUNT(DISTINCT s.game_date) = 1
       AND COUNT(DISTINCT CASE
           WHEN s.home_away = 'home'
           THEN s.team
       END) = 1
       AND COUNT(DISTINCT CASE
           WHEN s.home_away = 'away'
           THEN s.team
       END) = 1
) g
JOIN teams h
    ON h.abbreviation = g.home_code
JOIN teams a
    ON a.abbreviation = g.away_code
WHERE h.team_id <> a.team_id
AND NOT EXISTS (
    SELECT 1
    FROM games existing_game
    WHERE existing_game.game_id = TO_NUMBER(g.game_id)
);

COMMIT;

SELECT COUNT(*) AS total_games
FROM games;

SELECT
    g.game_id,
    g.game_date,
    h.team_name AS home_team,
    a.team_name AS away_team
FROM games g
JOIN teams h
    ON g.home_team_id = h.team_id
JOIN teams a
    ON g.away_team_id = a.team_id
ORDER BY g.game_date
FETCH FIRST 10 ROWS ONLY;

SELECT COUNT(DISTINCT game_id) AS expected_games
FROM clean_nba_stats;

SELECT COUNT(*) AS loaded_games
FROM games;
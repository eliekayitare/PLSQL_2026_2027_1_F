
INSERT INTO players (player_id, player_name)
SELECT
    c.player_id,
    MAX(c.player_name) KEEP (
        DENSE_RANK LAST ORDER BY c.game_date_text
    )
FROM clean_nba_stats c
WHERE NOT EXISTS (
    SELECT 1
    FROM players p
    WHERE p.player_id = c.player_id
)
GROUP BY c.player_id;

COMMIT;

SELECT COUNT(*) AS total_players
FROM players;

SELECT player_id, player_name
FROM players
ORDER BY player_id
FETCH FIRST 20 ROWS ONLY;

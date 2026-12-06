SELECT
    COUNT(DISTINCT game_id) AS total_games,
    COUNT(DISTINCT player_id) AS total_players,
    COUNT(*) AS total_statistics
FROM clean_nba_stats;
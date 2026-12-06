
SET SERVEROUTPUT ON;

DECLARE
    v_missing_teams NUMBER;
    v_bad_games NUMBER;
    v_missing_players NUMBER;
    v_clean_count NUMBER;
    v_loaded_count NUMBER;
    v_players_added NUMBER;
    v_games_added NUMBER;
    v_rosters_added NUMBER;
    v_stats_added NUMBER;

BEGIN
    IF USER <> 'COURTIQ' THEN
        RAISE_APPLICATION_ERROR(
            -20001, 'Connect to COURTIQ first.'
        );
    END IF;

    UPDATE teams
    SET abbreviation = 'UTAH'
    WHERE team_name = 'Utah Jazz'
      AND abbreviation <> 'UTAH'
      AND NOT EXISTS (
          SELECT 1 FROM teams
          WHERE abbreviation = 'UTAH'
      );

    UPDATE teams
    SET abbreviation = 'WSH'
    WHERE team_name = 'Washington Wizards'
      AND abbreviation <> 'WSH'
      AND NOT EXISTS (
          SELECT 1 FROM teams
          WHERE abbreviation = 'WSH'
      );

    INSERT INTO teams (team_id, team_name, abbreviation)
    SELECT
        (SELECT NVL(MAX(team_id), 0) + 1 FROM teams),
        'Utah Jazz',
        'UTAH'
    FROM dual
    WHERE NOT EXISTS (
        SELECT 1 FROM teams
        WHERE team_name = 'Utah Jazz'
           OR abbreviation = 'UTAH'
    );

    INSERT INTO teams (team_id, team_name, abbreviation)
    SELECT
        (SELECT NVL(MAX(team_id), 0) + 1 FROM teams),
        'Washington Wizards',
        'WSH'
    FROM dual
    WHERE NOT EXISTS (
        SELECT 1 FROM teams
        WHERE team_name = 'Washington Wizards'
           OR abbreviation = 'WSH'
    );

    SELECT COUNT(*)
    INTO v_missing_teams
    FROM (
        SELECT DISTINCT c.team_code
        FROM clean_nba_stats c
        WHERE NOT EXISTS (
            SELECT 1 FROM teams t
            WHERE t.abbreviation = c.team_code
        )
    );

    IF v_missing_teams > 0 THEN
        RAISE_APPLICATION_ERROR(
            -20002,
            'Some NBA team codes are not matched.'
        );
    END IF;

    INSERT INTO players (player_id, player_name)
    SELECT
        c.player_id,
        MAX(c.player_name) KEEP (
            DENSE_RANK LAST ORDER BY c.game_date_text
        )
    FROM clean_nba_stats c
    WHERE NOT EXISTS (
        SELECT 1 FROM players p
        WHERE p.player_id = c.player_id
    )
    GROUP BY c.player_id;

    v_players_added := SQL%ROWCOUNT;

    SELECT COUNT(*)
    INTO v_missing_players
    FROM clean_nba_stats c
    WHERE NOT EXISTS (
        SELECT 1 FROM players p
        WHERE p.player_id = c.player_id
    );

    IF v_missing_players > 0 THEN
        RAISE_APPLICATION_ERROR(
            -20003, 'Some player IDs are missing.'
        );
    END IF;

    SELECT COUNT(*)
    INTO v_bad_games
    FROM (
        SELECT s.game_id
        FROM stg_nba_box_scores s
        WHERE EXISTS (
            SELECT 1
            FROM clean_nba_stats c
            WHERE TO_CHAR(c.game_id) = s.game_id
        )
        GROUP BY s.game_id
        HAVING COUNT(DISTINCT s.game_date) <> 1
            OR COUNT(DISTINCT CASE
                WHEN LOWER(TRIM(s.home_away)) = 'home'
                THEN s.team END) <> 1
            OR COUNT(DISTINCT CASE
                WHEN LOWER(TRIM(s.home_away)) = 'away'
                THEN s.team END) <> 1
    );

    IF v_bad_games > 0 THEN
        RAISE_APPLICATION_ERROR(
            -20004,
            'Some games have invalid home, away or date data.'
        );
    END IF;

    INSERT INTO games (
        game_id, game_date, season,
        home_team_id, away_team_id,
        home_score, away_score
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
                WHEN LOWER(TRIM(s.home_away)) = 'home'
                THEN s.team END) AS home_code,
            MAX(CASE
                WHEN LOWER(TRIM(s.home_away)) = 'away'
                THEN s.team END) AS away_code
        FROM stg_nba_box_scores s
        WHERE EXISTS (
            SELECT 1
            FROM clean_nba_stats c
            WHERE TO_CHAR(c.game_id) = s.game_id
        )
        GROUP BY s.game_id
    ) g
    JOIN teams h ON h.abbreviation = g.home_code
    JOIN teams a ON a.abbreviation = g.away_code
    WHERE h.team_id <> a.team_id
      AND NOT EXISTS (
          SELECT 1 FROM games old_g
          WHERE old_g.game_id = TO_NUMBER(g.game_id)
      );

    v_games_added := SQL%ROWCOUNT;

    INSERT INTO team_rosters (
        roster_id, team_id, player_id,
        season, roster_status
    )
    SELECT
        (SELECT NVL(MAX(roster_id), 0)
         FROM team_rosters)
        + ROW_NUMBER() OVER (
            ORDER BY t.team_id, c.player_id
        ),
        t.team_id,
        c.player_id,
        '2025-26',
        'ACTIVE'
    FROM (
        SELECT DISTINCT player_id, team_code
        FROM clean_nba_stats
    ) c
    JOIN teams t ON t.abbreviation = c.team_code
    WHERE NOT EXISTS (
        SELECT 1 FROM team_rosters r
        WHERE r.team_id = t.team_id
          AND r.player_id = c.player_id
          AND r.season = '2025-26'
    );

    v_rosters_added := SQL%ROWCOUNT;

    INSERT INTO player_game_stats (
        stat_id, game_id, player_id, team_id,
        minutes_played, points, rebounds,
        assists, turnovers,
        field_goals_made, field_goals_attempted,
        threes_made, threes_attempted
    )
    SELECT
        (SELECT NVL(MAX(stat_id), 0)
         FROM player_game_stats)
        + ROW_NUMBER() OVER (
            ORDER BY c.game_id, c.player_id
        ),
        c.game_id,
        c.player_id,
        t.team_id,
        c.minutes_played,
        c.points,
        c.rebounds,
        c.assists,
        c.turnovers,
        c.fgm,
        c.fga,
        c.fg3m,
        c.fg3a
   FROM clean_nba_stats c
JOIN players p ON p.player_id = c.player_id
JOIN teams t ON t.abbreviation = c.team_code
JOIN games g ON g.game_id = c.game_id
WHERE c.minutes_played IS NOT NULL
AND NOT EXISTS (
    SELECT 1
    FROM player_game_stats old_s
    WHERE old_s.game_id = c.game_id
      AND old_s.player_id = c.player_id
);
    v_stats_added := SQL%ROWCOUNT;

   SELECT COUNT(*) INTO v_clean_count
FROM clean_nba_stats
WHERE minutes_played IS NOT NULL;

    SELECT COUNT(*) INTO v_loaded_count
    FROM player_game_stats s
    JOIN clean_nba_stats c
      ON c.game_id = s.game_id
     AND c.player_id = s.player_id;

    IF v_clean_count <> v_loaded_count THEN
        RAISE_APPLICATION_ERROR(
            -20005,
            'Statistics count does not match cleaned data.'
        );
    END IF;

    COMMIT;

    DBMS_OUTPUT.PUT_LINE('COURTIQ DATA LOADING COMPLETE');
    DBMS_OUTPUT.PUT_LINE('---------------------------');
    DBMS_OUTPUT.PUT_LINE('Players added: ' || v_players_added);
    DBMS_OUTPUT.PUT_LINE('Games added: ' || v_games_added);
    DBMS_OUTPUT.PUT_LINE('Rosters added: ' || v_rosters_added);
    DBMS_OUTPUT.PUT_LINE('Statistics added: ' || v_stats_added);
    DBMS_OUTPUT.PUT_LINE('Total statistics: ' || v_loaded_count);

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('Loading failed: ' || SQLERRM);
        RAISE;
END;
/

SELECT 'TEAMS' AS table_name, COUNT(*) AS total FROM teams
UNION ALL
SELECT 'PLAYERS', COUNT(*) FROM players
UNION ALL
SELECT 'GAMES', COUNT(*) FROM games
UNION ALL
SELECT 'TEAM_ROSTERS', COUNT(*) FROM team_rosters
UNION ALL
SELECT 'PLAYER_GAME_STATS', COUNT(*) FROM player_game_stats;


SELECT COUNT(*) AS missing_minutes
FROM clean_nba_stats
WHERE minutes_played IS NULL;
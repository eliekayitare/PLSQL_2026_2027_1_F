
SELECT DISTINCT team_code
FROM clean_nba_stats
ORDER BY team_code;

UPDATE teams
SET abbreviation = 'GS'
WHERE abbreviation = 'GSW'
AND team_name = 'Golden State Warriors';

INSERT INTO teams (team_id, team_name, abbreviation)
SELECT
    (SELECT NVL(MAX(team_id), 0) FROM teams)
        + ROW_NUMBER() OVER (ORDER BY team_code),
    team_name,
    team_code
FROM (
    SELECT DISTINCT
        team_code,
        CASE team_code
            WHEN 'ATL' THEN 'Atlanta Hawks'
            WHEN 'BOS' THEN 'Boston Celtics'
            WHEN 'BKN' THEN 'Brooklyn Nets'
            WHEN 'CHA' THEN 'Charlotte Hornets'
            WHEN 'CHI' THEN 'Chicago Bulls'
            WHEN 'CLE' THEN 'Cleveland Cavaliers'
            WHEN 'DAL' THEN 'Dallas Mavericks'
            WHEN 'DEN' THEN 'Denver Nuggets'
            WHEN 'DET' THEN 'Detroit Pistons'
            WHEN 'GS' THEN 'Golden State Warriors'
            WHEN 'HOU' THEN 'Houston Rockets'
            WHEN 'IND' THEN 'Indiana Pacers'
            WHEN 'LAC' THEN 'Los Angeles Clippers'
            WHEN 'LAL' THEN 'Los Angeles Lakers'
            WHEN 'MEM' THEN 'Memphis Grizzlies'
            WHEN 'MIA' THEN 'Miami Heat'
            WHEN 'MIL' THEN 'Milwaukee Bucks'
            WHEN 'MIN' THEN 'Minnesota Timberwolves'
            WHEN 'NO' THEN 'New Orleans Pelicans'
            WHEN 'NY' THEN 'New York Knicks'
            WHEN 'OKC' THEN 'Oklahoma City Thunder'
            WHEN 'ORL' THEN 'Orlando Magic'
            WHEN 'PHI' THEN 'Philadelphia 76ers'
            WHEN 'PHX' THEN 'Phoenix Suns'
            WHEN 'POR' THEN 'Portland Trail Blazers'
            WHEN 'SAC' THEN 'Sacramento Kings'
            WHEN 'SA' THEN 'San Antonio Spurs'
            WHEN 'TOR' THEN 'Toronto Raptors'
            WHEN 'UT' THEN 'Utah Jazz'
            WHEN 'WAS' THEN 'Washington Wizards'
            ELSE NULL
        END AS team_name
    FROM clean_nba_stats
) source_teams
WHERE team_name IS NOT NULL
AND NOT EXISTS (
    SELECT 1
    FROM teams t
    WHERE t.abbreviation = source_teams.team_code
);

COMMIT;

SELECT team_id, team_name, abbreviation
FROM teams
ORDER BY team_name;

SELECT COUNT(*) AS total_teams
FROM teams;

SELECT DISTINCT c.team_code
FROM clean_nba_stats c
WHERE NOT EXISTS (
    SELECT 1
    FROM teams t
    WHERE t.abbreviation = c.team_code
);


UPDATE teams
SET abbreviation = 'UTAH'
WHERE team_name = 'Utah Jazz';

UPDATE teams
SET abbreviation = 'WSH'
WHERE team_name = 'Washington Wizards';

COMMIT;

SELECT DISTINCT c.team_code
FROM clean_nba_stats c
WHERE NOT EXISTS (
    SELECT 1
    FROM teams t
    WHERE t.abbreviation = c.team_code
);

INSERT INTO teams (team_id, team_name, abbreviation)
SELECT (SELECT NVL(MAX(team_id), 0) + 1 FROM teams),
       'Utah Jazz',
       'UTAH'
FROM dual
WHERE NOT EXISTS (
    SELECT 1 FROM teams
    WHERE team_name = 'Utah Jazz'
       OR abbreviation = 'UTAH'
);

INSERT INTO teams (team_id, team_name, abbreviation)
SELECT (SELECT NVL(MAX(team_id), 0) + 1 FROM teams),
       'Washington Wizards',
       'WSH'
FROM dual
WHERE NOT EXISTS (
    SELECT 1 FROM teams
    WHERE team_name = 'Washington Wizards'
       OR abbreviation = 'WSH'
);

COMMIT;

SELECT COUNT(*) AS total_teams
FROM teams;

SELECT DISTINCT c.team_code
FROM clean_nba_stats c
WHERE NOT EXISTS (
    SELECT 1
    FROM teams t
    WHERE t.abbreviation = c.team_code
);



SELECT DISTINCT c.team_code
FROM clean_nba_stats c
WHERE NOT EXISTS (
    SELECT 1
    FROM teams t
    WHERE t.abbreviation = c.team_code
);
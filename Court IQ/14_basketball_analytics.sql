
SET SERVEROUTPUT ON;

-- 1. Player performance

CREATE OR REPLACE VIEW v_player_performance AS
SELECT
    p.player_id,
    p.player_name,
    COUNT(*) AS games_played,
    ROUND(AVG(s.points), 2) AS avg_points,
    ROUND(AVG(s.rebounds), 2) AS avg_rebounds,
    ROUND(AVG(s.assists), 2) AS avg_assists,
    ROUND(AVG(s.turnovers), 2) AS avg_turnovers,
    ROUND(
        100 * SUM(s.field_goals_made)
        / NULLIF(SUM(s.field_goals_attempted), 0), 2
    ) AS fg_percentage
FROM player_game_stats s
JOIN players p ON p.player_id = s.player_id
GROUP BY p.player_id, p.player_name;


-- 2. Team performance in each game

CREATE OR REPLACE VIEW v_team_game_performance AS
SELECT
    s.team_id,
    s.game_id,
    SUM(s.points) AS total_points,
    SUM(s.rebounds) AS total_rebounds,
    SUM(s.assists) AS total_assists,
    SUM(s.turnovers) AS total_turnovers,
    SUM(s.field_goals_made) AS total_fgm,
    SUM(s.field_goals_attempted) AS total_fga
FROM player_game_stats s
GROUP BY s.team_id, s.game_id;


-- 3. Overall team performance

CREATE OR REPLACE VIEW v_team_performance AS
SELECT
    t.team_id,
    t.team_name,
    t.abbreviation,
    COUNT(*) AS games_played,
    ROUND(AVG(g.total_points), 2) AS avg_points,
    ROUND(AVG(g.total_rebounds), 2) AS avg_rebounds,
    ROUND(AVG(g.total_assists), 2) AS avg_assists,
    ROUND(AVG(g.total_turnovers), 2) AS avg_turnovers,
    ROUND(
        100 * SUM(g.total_fgm)
        / NULLIF(SUM(g.total_fga), 0), 2
    ) AS fg_percentage
FROM v_team_game_performance g
JOIN teams t ON t.team_id = g.team_id
GROUP BY t.team_id, t.team_name, t.abbreviation;


-- 4. Tactical recommendations

CREATE OR REPLACE VIEW v_tactical_recommendations AS
SELECT
    team_id,
    team_name,
    avg_points,
    avg_assists,
    avg_turnovers,
    fg_percentage,
    CASE
        WHEN avg_turnovers > 15 THEN
            'High turnovers'
        WHEN fg_percentage < 45 THEN
            'Low shooting percentage'
        WHEN avg_assists < 20 THEN
            'Low team assists'
        ELSE
            'No weakness detected by current rules'
    END AS weakness,
    CASE
        WHEN avg_turnovers > 15 THEN
            'Improve ball handling and passing decisions'
        WHEN fg_percentage < 45 THEN
            'Improve shot selection and shooting practice'
        WHEN avg_assists < 20 THEN
            'Improve ball movement and teamwork'
        ELSE
            'Continue monitoring team performance'
    END AS recommendation
FROM v_team_performance;


-- 5. PL/SQL package

CREATE OR REPLACE PACKAGE courtiq_analytics AS
    PROCEDURE show_team_report(p_team_id IN NUMBER);
    PROCEDURE show_top_scorers;
END courtiq_analytics;
/

CREATE OR REPLACE PACKAGE BODY courtiq_analytics AS

    PROCEDURE show_team_report(p_team_id IN NUMBER) IS
        v_found BOOLEAN := FALSE;
    BEGIN
        FOR r IN (
            SELECT *
            FROM v_tactical_recommendations
            WHERE team_id = p_team_id
        ) LOOP
            v_found := TRUE;

            DBMS_OUTPUT.PUT_LINE('COURTIQ TEAM REPORT');
            DBMS_OUTPUT.PUT_LINE('-------------------------');
            DBMS_OUTPUT.PUT_LINE('Team: ' || r.team_name);
            DBMS_OUTPUT.PUT_LINE('Average points: ' || r.avg_points);
            DBMS_OUTPUT.PUT_LINE('Average assists: ' || r.avg_assists);
            DBMS_OUTPUT.PUT_LINE('Average turnovers: ' || r.avg_turnovers);
            DBMS_OUTPUT.PUT_LINE('Shooting percentage: '
                || r.fg_percentage || '%');
            DBMS_OUTPUT.PUT_LINE('Weakness: ' || r.weakness);
            DBMS_OUTPUT.PUT_LINE('Recommendation: '
                || r.recommendation);
        END LOOP;

        IF NOT v_found THEN
            RAISE_APPLICATION_ERROR(
                -20201,
                'No statistics found for this team.'
            );
        END IF;
    END show_team_report;


    PROCEDURE show_top_scorers IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('TOP 10 NBA SCORERS');
        DBMS_OUTPUT.PUT_LINE('-------------------------');

        FOR r IN (
            SELECT player_name, avg_points
            FROM v_player_performance
            WHERE games_played >= 10
            ORDER BY avg_points DESC, player_name
            FETCH FIRST 10 ROWS ONLY
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                r.player_name || ': ' ||
                r.avg_points || ' points per game'
            );
        END LOOP;
    END show_top_scorers;

END courtiq_analytics;
/


-- ANALYTICAL QUESTION 1:
-- Which players average the most points?

SELECT player_name, games_played, avg_points
FROM v_player_performance
WHERE games_played >= 10
ORDER BY avg_points DESC
FETCH FIRST 10 ROWS ONLY;


-- ANALYTICAL QUESTION 2:
-- Which teams average the most points?

SELECT team_name, games_played, avg_points
FROM v_team_performance
ORDER BY avg_points DESC;


-- ANALYTICAL QUESTION 3:
-- Which players average the most assists?

SELECT player_name, avg_assists
FROM v_player_performance
WHERE games_played >= 10
ORDER BY avg_assists DESC
FETCH FIRST 10 ROWS ONLY;


-- ANALYTICAL QUESTION 4:
-- Which teams have the highest turnover averages?

SELECT team_name, avg_turnovers
FROM v_team_performance
ORDER BY avg_turnovers DESC;


-- ANALYTICAL QUESTION 5:
-- Which teams have the lowest shooting percentage?

SELECT team_name, fg_percentage
FROM v_team_performance
WHERE fg_percentage IS NOT NULL
ORDER BY fg_percentage ASC;


-- TACTICAL RECOMMENDATIONS

SELECT
    team_name,
    weakness,
    recommendation
FROM v_tactical_recommendations
ORDER BY team_name;


-- TEST THE PL/SQL PACKAGE

BEGIN
    courtiq_analytics.show_team_report(1);
    courtiq_analytics.show_top_scorers;
END;
/

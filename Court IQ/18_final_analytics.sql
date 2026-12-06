
SET SERVEROUTPUT ON;

-- CHART 1: Top 10 NBA scorers

CREATE OR REPLACE VIEW v_chart_top_scorers AS
SELECT player_name, avg_points
FROM (
    SELECT player_name, avg_points
    FROM v_player_performance
    WHERE games_played >= 10
    ORDER BY avg_points DESC, player_name
)
WHERE ROWNUM <= 10;


-- CHART 2: Teams with the most turnovers

CREATE OR REPLACE VIEW v_chart_team_turnovers AS
SELECT team_name, avg_turnovers
FROM (
    SELECT team_name, avg_turnovers
    FROM v_team_performance
    ORDER BY avg_turnovers DESC, team_name
)
WHERE ROWNUM <= 10;


-- CHART 3: Team shooting percentages

CREATE OR REPLACE VIEW v_chart_team_shooting AS
SELECT team_name, fg_percentage
FROM v_team_performance
WHERE fg_percentage IS NOT NULL;


-- CHART 4: Predicted points by team

CREATE OR REPLACE VIEW v_chart_predictions AS
SELECT
    team_name,
    predicted_points,
    selected_method
FROM v_next_game_predictions;


-- RESULTS FOR CHART 1

SELECT player_name, avg_points
FROM v_chart_top_scorers
ORDER BY avg_points DESC;


-- RESULTS FOR CHART 2

SELECT team_name, avg_turnovers
FROM v_chart_team_turnovers
ORDER BY avg_turnovers DESC;


-- RESULTS FOR CHART 3

SELECT team_name, fg_percentage
FROM v_chart_team_shooting
ORDER BY fg_percentage DESC;


-- RESULTS FOR CHART 4

SELECT team_name, predicted_points
FROM v_chart_predictions
ORDER BY predicted_points DESC;


-- FINDING 1: Leading scorer

SELECT player_name, avg_points, games_played
FROM v_player_performance
WHERE games_played >= 10
ORDER BY avg_points DESC
FETCH FIRST 1 ROW ONLY;


-- FINDING 2: Team with highest turnovers

SELECT team_name, avg_turnovers
FROM v_team_performance
ORDER BY avg_turnovers DESC
FETCH FIRST 1 ROW ONLY;


-- FINDING 3: Most accurate prediction method

SELECT method_name, mean_absolute_error, games_tested
FROM v_prediction_comparison
ORDER BY mean_absolute_error
FETCH FIRST 1 ROW ONLY;


-- VERIFY ALL FOUR CHART VIEWS

SELECT object_name AS view_name, status
FROM user_objects
WHERE object_type = 'VIEW'
AND object_name IN (
    'V_CHART_TOP_SCORERS',
    'V_CHART_TEAM_TURNOVERS',
    'V_CHART_TEAM_SHOOTING',
    'V_CHART_PREDICTIONS'
)
ORDER BY object_name;
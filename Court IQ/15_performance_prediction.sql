
SET SERVEROUTPUT ON;

-- 1. Historical predictions using previous games

CREATE OR REPLACE VIEW v_prediction_history AS
WITH previous_games AS (
    SELECT
        t.team_id,
        t.team_name,
        g.game_id,
        gm.game_date,
        g.total_points AS actual_points,
        LAG(g.total_points, 1) OVER (
            PARTITION BY g.team_id
            ORDER BY gm.game_date, g.game_id
        ) AS points_1,
        LAG(g.total_points, 2) OVER (
            PARTITION BY g.team_id
            ORDER BY gm.game_date, g.game_id
        ) AS points_2,
        LAG(g.total_points, 3) OVER (
            PARTITION BY g.team_id
            ORDER BY gm.game_date, g.game_id
        ) AS points_3
    FROM v_team_game_performance g
    JOIN teams t ON t.team_id = g.team_id
    JOIN games gm ON gm.game_id = g.game_id
)
SELECT
    team_id,
    team_name,
    game_id,
    game_date,
    actual_points,
    ROUND((points_1 + points_2 + points_3) / 3, 2)
        AS moving_average,
    ROUND((3 * points_1 + 2 * points_2 + points_3) / 6, 2)
        AS weighted_average
FROM previous_games
WHERE points_3 IS NOT NULL;


-- 2. Compare both prediction methods

CREATE OR REPLACE VIEW v_prediction_comparison AS
SELECT
    'Moving Average' AS method_name,
    ROUND(AVG(ABS(actual_points - moving_average)), 2)
        AS mean_absolute_error,
    COUNT(*) AS games_tested
FROM v_prediction_history
UNION ALL
SELECT
    'Weighted Moving Average',
    ROUND(AVG(ABS(actual_points - weighted_average)), 2),
    COUNT(*)
FROM v_prediction_history;


-- 3. Predict each team's next game points

CREATE OR REPLACE VIEW v_next_game_predictions AS
WITH recent_games AS (
    SELECT
        t.team_id,
        t.team_name,
        g.total_points,
        gm.game_date,
        g.game_id,
        LAG(g.total_points, 1) OVER (
            PARTITION BY g.team_id
            ORDER BY gm.game_date, g.game_id
        ) AS previous_1,
        LAG(g.total_points, 2) OVER (
            PARTITION BY g.team_id
            ORDER BY gm.game_date, g.game_id
        ) AS previous_2,
        ROW_NUMBER() OVER (
            PARTITION BY g.team_id
            ORDER BY gm.game_date DESC, g.game_id DESC
        ) AS recent_rank
    FROM v_team_game_performance g
    JOIN teams t ON t.team_id = g.team_id
    JOIN games gm ON gm.game_id = g.game_id
),
method_scores AS (
    SELECT
        method_name,
        mean_absolute_error,
        ROW_NUMBER() OVER (
            ORDER BY mean_absolute_error,
                     method_name
        ) AS method_rank
    FROM v_prediction_comparison
    WHERE mean_absolute_error IS NOT NULL
)
SELECT
    r.team_id,
    r.team_name,
    m.method_name AS selected_method,
    ROUND(
        CASE
            WHEN m.method_name = 'Moving Average'
            THEN
                (r.total_points
                 + r.previous_1
                 + r.previous_2) / 3
            ELSE
                (3 * r.total_points
                 + 2 * r.previous_1
                 + r.previous_2) / 6
        END, 2
    ) AS predicted_points
FROM recent_games r
CROSS JOIN method_scores m
WHERE r.recent_rank = 1
  AND r.previous_2 IS NOT NULL
  AND m.method_rank = 1;


-- 4. PL/SQL package for prediction

CREATE OR REPLACE PACKAGE courtiq_prediction AS
    PROCEDURE compare_methods;
    PROCEDURE predict_team(p_team_id IN NUMBER);
END courtiq_prediction;
/

CREATE OR REPLACE PACKAGE BODY courtiq_prediction AS

    PROCEDURE compare_methods IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('PREDICTION METHOD COMPARISON');
        DBMS_OUTPUT.PUT_LINE('----------------------------');

        FOR r IN (
            SELECT *
            FROM v_prediction_comparison
            ORDER BY mean_absolute_error
        ) LOOP
            DBMS_OUTPUT.PUT_LINE(
                r.method_name || ': MAE = ' ||
                r.mean_absolute_error ||
                ' points, Games tested = ' ||
                r.games_tested
            );
        END LOOP;
    END compare_methods;


    PROCEDURE predict_team(p_team_id IN NUMBER) IS
        v_found BOOLEAN := FALSE;
    BEGIN
        FOR r IN (
            SELECT *
            FROM v_next_game_predictions
            WHERE team_id = p_team_id
        ) LOOP
            v_found := TRUE;

            DBMS_OUTPUT.PUT_LINE('COURTIQ POINTS PREDICTION');
            DBMS_OUTPUT.PUT_LINE('-------------------------');
            DBMS_OUTPUT.PUT_LINE('Team: ' || r.team_name);
            DBMS_OUTPUT.PUT_LINE(
                'Selected method: ' || r.selected_method
            );
            DBMS_OUTPUT.PUT_LINE(
                'Predicted next-game points: ' ||
                r.predicted_points
            );
        END LOOP;

        IF NOT v_found THEN
            RAISE_APPLICATION_ERROR(
                -20301,
                'Team not found or insufficient game history.'
            );
        END IF;
    END predict_team;

END courtiq_prediction;
/


-- 5. Compare the methods

SELECT *
FROM v_prediction_comparison
ORDER BY mean_absolute_error;


-- 6. Show next-game predictions for all teams

SELECT *
FROM v_next_game_predictions
ORDER BY team_name;


-- 7. Test prediction package

BEGIN
    courtiq_prediction.compare_methods;
    courtiq_prediction.predict_team(1);
END;
/

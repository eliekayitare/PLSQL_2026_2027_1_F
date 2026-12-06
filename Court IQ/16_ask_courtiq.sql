
SET SERVEROUTPUT ON;

CREATE OR REPLACE PACKAGE courtiq_questions AS
    PROCEDURE ask(p_question IN VARCHAR2);
END courtiq_questions;
/

CREATE OR REPLACE PACKAGE BODY courtiq_questions AS

    PROCEDURE ask(p_question IN VARCHAR2) IS
        v_question VARCHAR2(500);
        v_found NUMBER := 0;
    BEGIN
        v_question := LOWER(TRIM(p_question));

        DBMS_OUTPUT.PUT_LINE('COURTIQ QUESTION SYSTEM');
        DBMS_OUTPUT.PUT_LINE('-------------------------');
        DBMS_OUTPUT.PUT_LINE('Question: ' || p_question);

        IF v_question IS NULL THEN
            RAISE_APPLICATION_ERROR(
                -20401,
                'Please enter a question.'
            );

        ELSIF INSTR(v_question, 'scorer') > 0
           OR INSTR(v_question, 'top player') > 0 THEN

            DBMS_OUTPUT.PUT_LINE('TOP 10 NBA SCORERS');

            FOR r IN (
                SELECT player_name, avg_points
                FROM v_player_performance
                WHERE games_played >= 10
                ORDER BY avg_points DESC, player_name
                FETCH FIRST 10 ROWS ONLY
            ) LOOP
                v_found := v_found + 1;
                DBMS_OUTPUT.PUT_LINE(
                    v_found || '. ' || r.player_name
                    || ' - ' || r.avg_points || ' PPG'
                );
            END LOOP;

        ELSIF INSTR(v_question, 'turnover') > 0 THEN

            DBMS_OUTPUT.PUT_LINE(
                'TEAMS WITH HIGHEST TURNOVERS'
            );

            FOR r IN (
                SELECT team_name, avg_turnovers
                FROM v_team_performance
                ORDER BY avg_turnovers DESC
                FETCH FIRST 10 ROWS ONLY
            ) LOOP
                DBMS_OUTPUT.PUT_LINE(
                    r.team_name || ': '
                    || r.avg_turnovers
                );
            END LOOP;

        ELSIF INSTR(v_question, 'prediction') > 0
           OR INSTR(v_question, 'predict') > 0 THEN

            DBMS_OUTPUT.PUT_LINE(
                'NBA TEAM POINTS PREDICTIONS'
            );

            FOR r IN (
                SELECT team_name, predicted_points,
                       selected_method
                FROM v_next_game_predictions
                ORDER BY team_name
            ) LOOP
                DBMS_OUTPUT.PUT_LINE(
                    r.team_name || ': '
                    || r.predicted_points
                    || ' points ('
                    || r.selected_method || ')'
                );
            END LOOP;

        ELSIF INSTR(v_question, 'weakness') > 0
           OR INSTR(v_question, 'recommendation') > 0 THEN

            DBMS_OUTPUT.PUT_LINE(
                'TEAM TACTICAL RECOMMENDATIONS'
            );

            FOR r IN (
                SELECT team_name, weakness,
                       recommendation
                FROM v_tactical_recommendations
                ORDER BY team_name
            ) LOOP
                DBMS_OUTPUT.PUT_LINE(
                    r.team_name
                    || ' - Weakness: ' || r.weakness
                    || ' - Advice: ' || r.recommendation
                );
            END LOOP;

        ELSIF INSTR(v_question, 'assist') > 0 THEN

            DBMS_OUTPUT.PUT_LINE('TOP 10 PLAYMAKERS');

            FOR r IN (
                SELECT player_name, avg_assists
                FROM v_player_performance
                WHERE games_played >= 10
                ORDER BY avg_assists DESC, player_name
                FETCH FIRST 10 ROWS ONLY
            ) LOOP
                DBMS_OUTPUT.PUT_LINE(
                    r.player_name || ': '
                    || r.avg_assists || ' assists'
                );
            END LOOP;

        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'Sorry, this question is not supported.'
            );
            DBMS_OUTPUT.PUT_LINE(
                'Try asking about scorers, assists, '
                || 'turnovers, predictions or weaknesses.'
            );
        END IF;

    END ask;

END courtiq_questions;
/

-- TEST 1: Top scorers

BEGIN
    courtiq_questions.ask('Who are the top 10 scorers?');
END;
/

-- TEST 2: Turnovers

BEGIN
    courtiq_questions.ask(
        'Which teams have the most turnovers?'
    );
END;
/

-- TEST 3: Predictions

BEGIN
    courtiq_questions.ask(
        'Show me the NBA predictions'
    );
END;
/

-- TEST 4: Tactical recommendations

BEGIN
    courtiq_questions.ask(
        'Which teams have weaknesses?'
    );
END;
/

-- TEST 5: Unsupported question

BEGIN
    courtiq_questions.ask(
        'What is the weather tomorrow?'
    );
END;
/

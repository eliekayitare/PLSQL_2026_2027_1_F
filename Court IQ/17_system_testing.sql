
SET SERVEROUTPUT ON;

-- Check all six triggers are enabled and valid

SELECT
    t.trigger_name,
    t.status AS trigger_status,
    o.status AS compile_status
FROM user_triggers t
JOIN user_objects o
    ON o.object_name = t.trigger_name
WHERE t.trigger_name IN (
    'TRG_GAME_RULES',
    'TRG_PLAYER_STATS_RULES',
    'TRG_TACTICAL_PLAN_RULES',
    'TRG_PERFORMANCE_ALERT_RULES',
    'TRG_USER_STATUS_AUDIT',
    'TRG_PLAN_STATUS_AUDIT'
)
ORDER BY t.trigger_name;


-- Run system tests

DECLARE
    v_count NUMBER;
    v_id NUMBER;
    v_status VARCHAR2(20);
    v_before NUMBER;
    v_after NUMBER;

    PROCEDURE pass(p_name VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('PASS: ' || p_name);
    END;

    PROCEDURE fail(p_name VARCHAR2, p_reason VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(
            'FAIL: ' || p_name || ' - ' || p_reason
        );
    END;

BEGIN
    DBMS_OUTPUT.PUT_LINE('COURTIQ SYSTEM TEST REPORT');
    DBMS_OUTPUT.PUT_LINE('------------------------------');

    -- Test 1: Teams loaded

    SELECT COUNT(*) INTO v_count FROM teams;

    IF v_count = 30 THEN
        pass('1. NBA teams loaded');
    ELSE
        fail('1. NBA teams loaded',
             'Found ' || v_count || ' teams');
    END IF;

    -- Test 2: Statistics loaded

    SELECT COUNT(*) INTO v_count
    FROM player_game_stats;

    IF v_count = 28692 THEN
        pass('2. Player statistics loaded');
    ELSE
        fail('2. Player statistics loaded',
             'Found ' || v_count || ' records');
    END IF;

    -- Test 3: All six triggers valid and enabled

    SELECT COUNT(*) INTO v_count
    FROM user_triggers t
    JOIN user_objects o
      ON o.object_name = t.trigger_name
    WHERE t.trigger_name IN (
        'TRG_GAME_RULES',
        'TRG_PLAYER_STATS_RULES',
        'TRG_TACTICAL_PLAN_RULES',
        'TRG_PERFORMANCE_ALERT_RULES',
        'TRG_USER_STATUS_AUDIT',
        'TRG_PLAN_STATUS_AUDIT'
    )
    AND t.status = 'ENABLED'
    AND o.status = 'VALID';

    IF v_count = 6 THEN
        pass('3. Six valid and enabled triggers');
    ELSE
        fail('3. Trigger validation',
             'Only ' || v_count || ' passed');
    END IF;

    -- Test 4: Analytics view

    SELECT COUNT(*) INTO v_count
    FROM v_team_performance;

    IF v_count = 30 THEN
        pass('4. Team analytics');
    ELSE
        fail('4. Team analytics',
             'Found ' || v_count || ' teams');
    END IF;

    -- Test 5: Prediction methods

    SELECT COUNT(*) INTO v_count
    FROM v_prediction_comparison;

    IF v_count = 2 THEN
        pass('5. Two prediction methods');
    ELSE
        fail('5. Prediction comparison',
             'Expected 2 methods');
    END IF;

    -- Test 6: Next-game predictions

    SELECT COUNT(*) INTO v_count
    FROM v_next_game_predictions;

    IF v_count = 30 THEN
        pass('6. Next-game predictions');
    ELSE
        fail('6. Next-game predictions',
             'Found ' || v_count || ' teams');
    END IF;

    -- Test 7: Invalid game rejected

    SAVEPOINT test_game;

    BEGIN
        SELECT MIN(game_id) INTO v_id FROM games;

        UPDATE games
        SET away_team_id = home_team_id
        WHERE game_id = v_id;

        fail('7. Invalid game rejected',
             'Update was accepted');

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20101 THEN
                pass('7. Invalid game rejected');
            ELSE
                fail('7. Invalid game rejected',
                     SQLERRM);
            END IF;
    END;

    ROLLBACK TO test_game;

    -- Test 8: Negative player points rejected

    SAVEPOINT test_stats;

    BEGIN
        SELECT MIN(stat_id) INTO v_id
        FROM player_game_stats;

        UPDATE player_game_stats
        SET points = -1
        WHERE stat_id = v_id;

        fail('8. Negative points rejected',
             'Update was accepted');

    EXCEPTION
        WHEN OTHERS THEN
            IF SQLCODE = -20104 THEN
                pass('8. Negative points rejected');
            ELSE
                fail('8. Negative points rejected',
                     SQLERRM);
            END IF;
    END;

    ROLLBACK TO test_stats;

    -- Test 9: Coach can create a tactical plan

    SAVEPOINT test_coach;

    BEGIN
        courtiq_rules.login_user('coach1');

        courtiq_rules.create_plan(
            1,
            'System Test Plan',
            'Test defensive problem',
            'Test defensive improvement'
        );

        SELECT COUNT(*) INTO v_count
        FROM tactical_plans
        WHERE plan_title = 'System Test Plan';

        IF v_count > 0 THEN
            pass('9. Coach creates tactical plan');
        ELSE
            fail('9. Coach creates tactical plan',
                 'Plan was not found');
        END IF;

    EXCEPTION
        WHEN OTHERS THEN
            fail('9. Coach creates tactical plan',
                 SQLERRM);
    END;

    ROLLBACK TO test_coach;

    -- Test 10: Analyst cannot create coaching plans

    SAVEPOINT test_analyst;

    BEGIN
        courtiq_rules.login_user('analyst1');

        BEGIN
            courtiq_rules.create_plan(
                1,
                'Unauthorized Plan',
                'Unauthorized test',
                'Should not be created'
            );

            fail('10. Analyst access restriction',
                 'Unauthorized action accepted');

        EXCEPTION
            WHEN OTHERS THEN
                IF SQLCODE = -20002 THEN
                    pass('10. Analyst access restriction');
                ELSE
                    fail('10. Analyst access restriction',
                         SQLERRM);
                END IF;
        END;

    EXCEPTION
        WHEN OTHERS THEN
            fail('10. Analyst access restriction',
                 SQLERRM);
    END;

    ROLLBACK TO test_analyst;

    -- Test 11: Inactive account denied

    SAVEPOINT test_inactive;

    BEGIN
        SELECT account_status INTO v_status
        FROM app_users
        WHERE username = 'analyst1';

        IF v_status = 'ACTIVE' THEN
            UPDATE app_users
            SET account_status = 'INACTIVE'
            WHERE username = 'analyst1';

            BEGIN
                courtiq_rules.login_user('analyst1');

                fail('11. Inactive account restriction',
                     'Inactive user accepted');

            EXCEPTION
                WHEN OTHERS THEN
                    IF SQLCODE = -20004 THEN
                        pass('11. Inactive account restriction');
                    ELSE
                        fail('11. Inactive account restriction',
                             SQLERRM);
                    END IF;
            END;
        ELSE
            DBMS_OUTPUT.PUT_LINE(
                'SKIP: 11. Analyst is already inactive'
            );
        END IF;

    EXCEPTION
        WHEN OTHERS THEN
            fail('11. Inactive account restriction',
                 SQLERRM);
    END;

    ROLLBACK TO test_inactive;

    -- Test 12: Audit history records an account change

    SAVEPOINT test_audit;

    BEGIN
        SELECT COUNT(*) INTO v_before
        FROM audit_history;

        SELECT account_status INTO v_status
        FROM app_users
        WHERE username = 'analyst1';

        IF v_status = 'ACTIVE' THEN
            UPDATE app_users
            SET account_status = 'INACTIVE'
            WHERE username = 'analyst1';
        ELSE
            UPDATE app_users
            SET account_status = 'ACTIVE'
            WHERE username = 'analyst1';
        END IF;

        SELECT COUNT(*) INTO v_after
        FROM audit_history;

        IF v_after > v_before THEN
            pass('12. Account audit history');
        ELSE
            fail('12. Account audit history',
                 'No audit record created');
        END IF;

    EXCEPTION
        WHEN OTHERS THEN
            fail('12. Account audit history', SQLERRM);
    END;

    ROLLBACK TO test_audit;

    DBMS_OUTPUT.PUT_LINE('------------------------------');
    DBMS_OUTPUT.PUT_LINE('SYSTEM TESTING FINISHED');

    ROLLBACK;

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE(
            'TEST SCRIPT ERROR: ' || SQLERRM
        );
END;
/

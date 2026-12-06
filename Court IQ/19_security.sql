
SET SERVEROUTPUT ON;

-- Check the Oracle account being used

SELECT USER AS current_database_user
FROM dual;

-- Check CourtIQ application users and roles

SELECT
    u.user_id,
    u.username,
    r.role_name,
    u.account_status
FROM app_users u
JOIN roles r ON u.role_id = r.role_id
ORDER BY u.user_id;

-- Check privileges for creating database roles and users

SELECT privilege
FROM user_sys_privs
WHERE privilege IN (
    'CREATE USER',
    'CREATE ROLE',
    'CREATE ANY CONTEXT'
)
ORDER BY privilege;

-- Test existing application role permissions

DECLARE
    v_pass NUMBER := 0;
    v_fail NUMBER := 0;

    PROCEDURE report_test(
        p_name VARCHAR2,
        p_success BOOLEAN
    ) IS
    BEGIN
        IF p_success THEN
            v_pass := v_pass + 1;
            DBMS_OUTPUT.PUT_LINE('PASS: ' || p_name);
        ELSE
            v_fail := v_fail + 1;
            DBMS_OUTPUT.PUT_LINE('FAIL: ' || p_name);
        END IF;
    END;

BEGIN
    DBMS_OUTPUT.PUT_LINE('COURTIQ SECURITY TESTS');
    DBMS_OUTPUT.PUT_LINE('---------------------------');

    -- Test 1: Coach can create a plan

    SAVEPOINT security_test_1;

    BEGIN
        courtiq_rules.login_user('coach1');

        courtiq_rules.create_plan(
            1,
            'Security Test',
            'Testing coach access',
            'Testing valid permissions'
        );

        report_test('Coach can create tactical plans', TRUE);

    EXCEPTION
        WHEN OTHERS THEN
            report_test('Coach can create tactical plans', FALSE);
            DBMS_OUTPUT.PUT_LINE(SQLERRM);
    END;

    ROLLBACK TO security_test_1;

    -- Test 2: Coach cannot create analyst alerts

    SAVEPOINT security_test_2;

    BEGIN
        courtiq_rules.login_user('coach1');

        BEGIN
            courtiq_rules.create_alert(
                1,
                'SECURITY_TEST',
                'Unauthorized alert'
            );

            report_test('Coach denied analyst alert access', FALSE);

        EXCEPTION
            WHEN OTHERS THEN
                report_test(
                    'Coach denied analyst alert access',
                    SQLCODE = -20002
                );
        END;

    EXCEPTION
        WHEN OTHERS THEN
            report_test('Coach denied analyst alert access', FALSE);
    END;

    ROLLBACK TO security_test_2;

    -- Test 3: Analyst can create an alert

    SAVEPOINT security_test_3;

    BEGIN
        courtiq_rules.login_user('analyst1');

        courtiq_rules.create_alert(
            1,
            'PERFORMANCE',
            'Security test alert'
        );

        report_test('Analyst can create alerts', TRUE);

    EXCEPTION
        WHEN OTHERS THEN
            report_test('Analyst can create alerts', FALSE);
            DBMS_OUTPUT.PUT_LINE(SQLERRM);
    END;

    ROLLBACK TO security_test_3;

    -- Test 4: Analyst cannot create tactical plans

    SAVEPOINT security_test_4;

    BEGIN
        courtiq_rules.login_user('analyst1');

        BEGIN
            courtiq_rules.create_plan(
                1,
                'Unauthorized Plan',
                'Permission test',
                'Should be denied'
            );

            report_test('Analyst denied coaching access', FALSE);

        EXCEPTION
            WHEN OTHERS THEN
                report_test(
                    'Analyst denied coaching access',
                    SQLCODE = -20002
                );
        END;

    EXCEPTION
        WHEN OTHERS THEN
            report_test('Analyst denied coaching access', FALSE);
    END;

    ROLLBACK TO security_test_4;

    -- Test 5: Administrator can manage account status

    SAVEPOINT security_test_5;

    BEGIN
        courtiq_rules.login_user('admin');

        courtiq_rules.change_user_status(
            3,
            'INACTIVE'
        );

        report_test('Administrator manages account status', TRUE);

    EXCEPTION
        WHEN OTHERS THEN
            report_test('Administrator manages account status', FALSE);
            DBMS_OUTPUT.PUT_LINE(SQLERRM);
    END;

    ROLLBACK TO security_test_5;

    -- Test 6: Coach cannot manage account status

    SAVEPOINT security_test_6;

    BEGIN
        courtiq_rules.login_user('coach1');

        BEGIN
            courtiq_rules.change_user_status(
                3,
                'INACTIVE'
            );

            report_test('Coach denied account management', FALSE);

        EXCEPTION
            WHEN OTHERS THEN
                report_test(
                    'Coach denied account management',
                    SQLCODE = -20002
                );
        END;

    EXCEPTION
        WHEN OTHERS THEN
            report_test('Coach denied account management', FALSE);
    END;

    ROLLBACK TO security_test_6;

    -- Test 7: Invalid account status rejected

    SAVEPOINT security_test_7;

    BEGIN
        courtiq_rules.login_user('admin');

        BEGIN
            courtiq_rules.change_user_status(
                3,
                'UNKNOWN'
            );

            report_test('Invalid account status rejected', FALSE);

        EXCEPTION
            WHEN OTHERS THEN
                report_test(
                    'Invalid account status rejected',
                    SQLCODE = -20010
                );
        END;

    EXCEPTION
        WHEN OTHERS THEN
            report_test('Invalid account status rejected', FALSE);
    END;

    ROLLBACK TO security_test_7;

    DBMS_OUTPUT.PUT_LINE('---------------------------');
    DBMS_OUTPUT.PUT_LINE('Passed: ' || v_pass);
    DBMS_OUTPUT.PUT_LINE('Failed: ' || v_fail);

    ROLLBACK;

EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
        DBMS_OUTPUT.PUT_LINE('ERROR: ' || SQLERRM);
END;
/

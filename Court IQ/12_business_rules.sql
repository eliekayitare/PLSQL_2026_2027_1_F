
CREATE OR REPLACE PACKAGE courtiq_rules AS
    PROCEDURE login_user(p_username IN VARCHAR2);

    PROCEDURE create_plan(
        p_team_id IN NUMBER,
        p_title IN VARCHAR2,
        p_problem IN VARCHAR2,
        p_recommendation IN VARCHAR2
    );

    PROCEDURE create_alert(
        p_team_id IN NUMBER,
        p_alert_type IN VARCHAR2,
        p_message IN VARCHAR2
    );

    PROCEDURE change_user_status(
        p_user_id IN NUMBER,
        p_new_status IN VARCHAR2
    );

    PROCEDURE show_my_role;
END courtiq_rules;
/

CREATE OR REPLACE PACKAGE BODY courtiq_rules AS

    v_user_id NUMBER := NULL;
    v_role VARCHAR2(50);

    PROCEDURE require_role(p_role1 IN VARCHAR2,
                           p_role2 IN VARCHAR2 DEFAULT NULL) IS
    BEGIN
        IF v_user_id IS NULL THEN
            RAISE_APPLICATION_ERROR(-20001,
                'You must select a user first.');
        END IF;

        IF v_role <> p_role1
           AND (p_role2 IS NULL OR v_role <> p_role2) THEN
            RAISE_APPLICATION_ERROR(-20002,
                'Access denied for your role.');
        END IF;

        DECLARE
            v_status VARCHAR2(20);
        BEGIN
            SELECT account_status
            INTO v_status
            FROM app_users
            WHERE user_id = v_user_id;

            IF v_status <> 'ACTIVE' THEN
                RAISE_APPLICATION_ERROR(-20003,
                    'Your account is not active.');
            END IF;
        END;
    END require_role;

    PROCEDURE login_user(p_username IN VARCHAR2) IS
    BEGIN
        v_user_id := NULL;
        v_role := NULL;

        SELECT u.user_id, r.role_name
        INTO v_user_id, v_role
        FROM app_users u
        JOIN roles r ON r.role_id = u.role_id
        WHERE LOWER(u.username) = LOWER(TRIM(p_username))
          AND u.account_status = 'ACTIVE';

        DBMS_OUTPUT.PUT_LINE(
            'Selected user: ' || p_username
        );
        DBMS_OUTPUT.PUT_LINE(
            'Role: ' || v_role
        );

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20004,
                'User not found or account inactive.');
        WHEN TOO_MANY_ROWS THEN
            RAISE_APPLICATION_ERROR(-20005,
                'Username is not unique.');
    END login_user;

    PROCEDURE show_my_role IS
    BEGIN
        IF v_user_id IS NULL THEN
            DBMS_OUTPUT.PUT_LINE('No user selected.');
        ELSE
            DBMS_OUTPUT.PUT_LINE('Current role: ' || v_role);
        END IF;
    END show_my_role;

    PROCEDURE create_plan(
        p_team_id IN NUMBER,
        p_title IN VARCHAR2,
        p_problem IN VARCHAR2,
        p_recommendation IN VARCHAR2
    ) IS
        v_count NUMBER;
    BEGIN
        require_role('Coach');

        IF TRIM(p_title) IS NULL
           OR TRIM(p_problem) IS NULL
           OR TRIM(p_recommendation) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20006,
                'Plan details cannot be empty.');
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM teams WHERE team_id = p_team_id;

        IF v_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20007,
                'Team does not exist.');
        END IF;

        INSERT INTO tactical_plans (
            plan_id, team_id, coach_id,
            plan_title, problem_identified,
            recommendation, plan_status, created_date
        )
        SELECT
            NVL(MAX(plan_id), 0) + 1,
            p_team_id,
            v_user_id,
            p_title,
            p_problem,
            p_recommendation,
            'PENDING',
            SYSDATE
        FROM tactical_plans;

        DBMS_OUTPUT.PUT_LINE('Tactical plan created.');
    END create_plan;

    PROCEDURE create_alert(
        p_team_id IN NUMBER,
        p_alert_type IN VARCHAR2,
        p_message IN VARCHAR2
    ) IS
        v_count NUMBER;
    BEGIN
        require_role('Team Analyst', 'Administrator');

        IF TRIM(p_alert_type) IS NULL
           OR TRIM(p_message) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20008,
                'Alert details cannot be empty.');
        END IF;

        SELECT COUNT(*) INTO v_count
        FROM teams WHERE team_id = p_team_id;

        IF v_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20009,
                'Team does not exist.');
        END IF;

        INSERT INTO performance_alerts (
            alert_id, team_id, alert_type,
            alert_message, alert_status, created_date
        )
        SELECT
            NVL(MAX(alert_id), 0) + 1,
            p_team_id,
            p_alert_type,
            p_message,
            'OPEN',
            SYSDATE
        FROM performance_alerts;

        DBMS_OUTPUT.PUT_LINE('Performance alert created.');
    END create_alert;

    PROCEDURE change_user_status(
        p_user_id IN NUMBER,
        p_new_status IN VARCHAR2
    ) IS
        v_status VARCHAR2(20) := UPPER(TRIM(p_new_status));
    BEGIN
        require_role('Administrator');

        IF v_status NOT IN ('ACTIVE', 'INACTIVE') THEN
            RAISE_APPLICATION_ERROR(-20010,
                'Status must be ACTIVE or INACTIVE.');
        END IF;

        IF p_user_id = v_user_id
           AND v_status = 'INACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20011,
                'You cannot deactivate your own account.');
        END IF;

        UPDATE app_users
        SET account_status = v_status
        WHERE user_id = p_user_id;

        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20012,
                'User does not exist.');
        END IF;

        DBMS_OUTPUT.PUT_LINE('Account status updated.');
    END change_user_status;

END courtiq_rules;
/

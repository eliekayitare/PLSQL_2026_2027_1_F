CREATE OR REPLACE PACKAGE LG_ACCESS_PKG AS

    PROCEDURE LOGIN (
        p_username IN VARCHAR2,
        p_password IN VARCHAR2,
        p_success  OUT NUMBER,
        p_message  OUT VARCHAR2
    );

    PROCEDURE LOGOUT;

    PROCEDURE REQUIRE_PERMISSION (
        p_permission_code IN VARCHAR2
    );

    FUNCTION CURRENT_USER_ID
        RETURN NUMBER;

END LG_ACCESS_PKG;
CREATE OR REPLACE PACKAGE BODY LG_ACCESS_PKG AS

    c_context CONSTANT VARCHAR2(30) := 'LOANGUARD_CTX';

    PROCEDURE LOGIN (
        p_username IN VARCHAR2,
        p_password IN VARCHAR2,
        p_success  OUT NUMBER,
        p_message  OUT VARCHAR2
    )
    IS
        v_user_id NUMBER;
    BEGIN
        -- Clear any previous authenticated identity.
        DBMS_SESSION.SET_CONTEXT(
            c_context, 'USER_ID', NULL
        );

        DBMS_SESSION.SET_CONTEXT(
            c_context, 'USERNAME', NULL
        );

        p_success := 0;
        p_message := 'Authentication failed.';

        -- Authenticate credentials.
        LG_AUTH_PKG.AUTHENTICATE(
            p_username => p_username,
            p_password => p_password,
            p_success  => p_success,
            p_user_id  => v_user_id,
            p_message  => p_message
        );

        IF p_success = 1 THEN

            -- Establish the authenticated session identity.
            DBMS_SESSION.SET_CONTEXT(
                c_context,
                'USER_ID',
                TO_CHAR(v_user_id)
            );

            DBMS_SESSION.SET_CONTEXT(
                c_context,
                'USERNAME',
                UPPER(TRIM(p_username))
            );

            p_message := 'Login successful.';

        ELSE
            p_success := 0;
        END IF;

    END LOGIN;


    PROCEDURE LOGOUT
    IS
    BEGIN
        DBMS_SESSION.SET_CONTEXT(
            c_context, 'USER_ID', NULL
        );

        DBMS_SESSION.SET_CONTEXT(
            c_context, 'USERNAME', NULL
        );
    END LOGOUT;


    FUNCTION CURRENT_USER_ID
        RETURN NUMBER
    IS
        v_user_id VARCHAR2(30);
    BEGIN
        v_user_id := SYS_CONTEXT(
            c_context,
            'USER_ID'
        );

        IF v_user_id IS NULL THEN
            RETURN NULL;
        END IF;

        RETURN TO_NUMBER(v_user_id);

    END CURRENT_USER_ID;


    PROCEDURE REQUIRE_PERMISSION (
        p_permission_code IN VARCHAR2
    )
    IS
        v_user_id NUMBER;
        v_status VARCHAR2(15);
        v_count NUMBER;
    BEGIN

        v_user_id := CURRENT_USER_ID();

        IF v_user_id IS NULL THEN
            RAISE_APPLICATION_ERROR(
                -20020,
                'Access denied: user is not authenticated.'
            );
        END IF;

        -- Confirm that the account is still active.
        SELECT ACCOUNT_STATUS
        INTO v_status
        FROM LG_USERS
        WHERE USER_ID = v_user_id;

        IF v_status <> 'ACTIVE' THEN
            LOGOUT;

            RAISE_APPLICATION_ERROR(
                -20021,
                'Access denied: account is not active.'
            );
        END IF;

        -- Verify the permission through assigned roles.
        SELECT COUNT(*)
        INTO v_count
        FROM LG_USER_ROLES UR
        JOIN LG_ROLE_PERMISSIONS RP
            ON UR.ROLE_ID = RP.ROLE_ID
        JOIN LG_PERMISSIONS P
            ON RP.PERMISSION_ID = P.PERMISSION_ID
        WHERE UR.USER_ID = v_user_id
          AND P.PERMISSION_CODE = UPPER(
              TRIM(p_permission_code)
          );

        IF v_count = 0 THEN
            RAISE_APPLICATION_ERROR(
                -20022,
                'Access denied: required permission is missing.'
            );
        END IF;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            LOGOUT;

            RAISE_APPLICATION_ERROR(
                -20023,
                'Access denied: user account does not exist.'
            );

    END REQUIRE_PERMISSION;

END LG_ACCESS_PKG;
/
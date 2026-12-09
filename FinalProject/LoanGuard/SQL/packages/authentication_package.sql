CREATE OR REPLACE PACKAGE LG_AUTH_PKG AS

    PROCEDURE CREATE_USER (
        p_username  IN VARCHAR2,
        p_password  IN VARCHAR2,
        p_full_name IN VARCHAR2,
        p_email     IN VARCHAR2,
        p_user_id   OUT NUMBER
    );

    PROCEDURE AUTHENTICATE (
        p_username IN VARCHAR2,
        p_password IN VARCHAR2,
        p_success  OUT NUMBER,
        p_user_id  OUT NUMBER,
        p_message  OUT VARCHAR2
    );

END LG_AUTH_PKG;

CREATE OR REPLACE PACKAGE BODY LG_AUTH_PKG AS

    c_iterations CONSTANT PLS_INTEGER := 100000;

    FUNCTION DERIVE_PASSWORD_HASH (
        p_password IN VARCHAR2,
        p_salt     IN RAW,
        p_iterations IN PLS_INTEGER
    ) RETURN RAW
    IS
        v_password RAW(32767);
        v_u        RAW(32);
        v_result   RAW(32);
        v_counter  RAW(4);
    BEGIN
        IF p_password IS NULL OR p_iterations < 1 THEN
            RAISE_APPLICATION_ERROR(-20001, 'Invalid password parameters.');
        END IF;

        v_password := UTL_I18N.STRING_TO_RAW(
            p_password,
            'AL32UTF8'
        );

        -- PBKDF2 block index 1 (big-endian)
        v_counter := HEXTORAW('00000001');

        v_u := SYS.DBMS_CRYPTO.MAC(
            p_salt || v_counter,
            SYS.DBMS_CRYPTO.HMAC_SH256,
            v_password
        );

        v_result := v_u;

        FOR i IN 2 .. p_iterations LOOP

            v_u := SYS.DBMS_CRYPTO.MAC(
                v_u,
                SYS.DBMS_CRYPTO.HMAC_SH256,
                v_password
            );

            v_result := UTL_RAW.BIT_XOR(
                v_result,
                v_u
            );

        END LOOP;

        RETURN v_result;
    END DERIVE_PASSWORD_HASH;


    PROCEDURE CREATE_USER (
        p_username  IN VARCHAR2,
        p_password  IN VARCHAR2,
        p_full_name IN VARCHAR2,
        p_email     IN VARCHAR2,
        p_user_id   OUT NUMBER
    )
    IS
        v_salt RAW(16);
        v_hash RAW(32);
        v_username VARCHAR2(50);
    BEGIN
        v_username := UPPER(TRIM(p_username));

        IF v_username IS NULL
           OR p_password IS NULL
           OR LENGTH(p_password) < 12
           OR TRIM(p_full_name) IS NULL
        THEN
            RAISE_APPLICATION_ERROR(
                -20002,
                'Username and full name are required. Password must contain at least 12 characters.'
            );
        END IF;

        IF LENGTH(v_username) > 50 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Username is too long.');
        END IF;

        IF LENGTH(p_password) > 1000 THEN
            RAISE_APPLICATION_ERROR(-20004, 'Password is too long.');
        END IF;

        v_salt := SYS.DBMS_CRYPTO.RANDOMBYTES(16);

        v_hash := DERIVE_PASSWORD_HASH(
            p_password,
            v_salt,
            c_iterations
        );

        INSERT INTO LG_USERS (
            USERNAME,
            PASSWORD_SALT,
            PASSWORD_HASH,
            FULL_NAME,
            EMAIL,
            ACCOUNT_STATUS,
            PASSWORD_ALGORITHM,
            HASH_ITERATIONS
        )
        VALUES (
            v_username,
            RAWTOHEX(v_salt),
            RAWTOHEX(v_hash),
            TRIM(p_full_name),
            TRIM(p_email),
            'ACTIVE',
            'PBKDF2-HMAC-SHA256',
            c_iterations
        )
        RETURNING USER_ID INTO p_user_id;

    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(
                -20005,
                'Username already exists.'
            );
    END CREATE_USER;


    PROCEDURE AUTHENTICATE (
        p_username IN VARCHAR2,
        p_password IN VARCHAR2,
        p_success  OUT NUMBER,
        p_user_id  OUT NUMBER,
        p_message  OUT VARCHAR2
    )
    IS
        v_salt       RAW(16);
        v_stored_hash VARCHAR2(64);
        v_actual_hash RAW(32);
        v_status     VARCHAR2(15);
        v_algorithm  VARCHAR2(30);
        v_iterations NUMBER;
        v_username   VARCHAR2(50);
    BEGIN
        p_success := 0;
        p_user_id := NULL;
        p_message := 'Invalid username or password.';

        v_username := UPPER(TRIM(p_username));

        IF v_username IS NULL OR p_password IS NULL THEN
            RETURN;
        END IF;

        SELECT
            USER_ID,
            PASSWORD_SALT,
            PASSWORD_HASH,
            ACCOUNT_STATUS,
            PASSWORD_ALGORITHM,
            HASH_ITERATIONS
        INTO
            p_user_id,
            v_salt,
            v_stored_hash,
            v_status,
            v_algorithm,
            v_iterations
        FROM LG_USERS
        WHERE USERNAME = v_username;

        IF v_status <> 'ACTIVE' THEN
            p_user_id := NULL;
            p_message := 'Account is not active.';
            RETURN;
        END IF;

        IF v_algorithm <> 'PBKDF2-HMAC-SHA256'
           OR v_iterations < 1
           OR v_iterations > 1000000
        THEN
            p_user_id := NULL;
            p_message := 'Unsupported password configuration.';
            RETURN;
        END IF;

        v_actual_hash := DERIVE_PASSWORD_HASH(
            p_password,
            HEXTORAW(v_salt),
            v_iterations
        );

        IF UPPER(RAWTOHEX(v_actual_hash)) = UPPER(v_stored_hash) THEN

            UPDATE LG_USERS
            SET LAST_LOGIN_AT = SYSTIMESTAMP
            WHERE USER_ID = p_user_id;

            p_success := 1;
            p_message := 'Authentication successful.';

        ELSE
            p_user_id := NULL;
            p_message := 'Invalid username or password.';
        END IF;

    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            p_success := 0;
            p_user_id := NULL;
            p_message := 'Invalid username or password.';

        WHEN OTHERS THEN
            p_success := 0;
            p_user_id := NULL;
            p_message := 'Authentication could not be completed.';
            RAISE;
    END AUTHENTICATE;

END LG_AUTH_PKG;
/
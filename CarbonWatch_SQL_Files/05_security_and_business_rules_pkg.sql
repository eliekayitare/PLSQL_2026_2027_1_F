-- =====================================================
-- FILE   : 05_security_and_rules_pkg.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: Role-based access control (RBAC), active account checks,
--          configurable settings lookup, custom exceptions, and
--          autonomous audit logging in PL/SQL.
-- Run as : LECTURER_USER (after 04_cleaning_package.sql)
-- =====================================================

CREATE OR REPLACE PACKAGE pkg_security AS
    -- Custom business rule & security exceptions
    e_inactive_account  EXCEPTION;
    e_unauthorized_role EXCEPTION;
    e_user_not_found    EXCEPTION;
    e_invalid_co2       EXCEPTION;
    e_invalid_year      EXCEPTION;
    e_invalid_setting   EXCEPTION;
    e_duplicate_record  EXCEPTION;
    e_delete_blocked    EXCEPTION;
    e_invalid_review    EXCEPTION;
    e_record_not_found  EXCEPTION;

    PRAGMA EXCEPTION_INIT(e_inactive_account,  -20001);
    PRAGMA EXCEPTION_INIT(e_unauthorized_role, -20002);
    PRAGMA EXCEPTION_INIT(e_user_not_found,    -20003);
    PRAGMA EXCEPTION_INIT(e_invalid_co2,       -20004);
    PRAGMA EXCEPTION_INIT(e_invalid_year,      -20005);
    PRAGMA EXCEPTION_INIT(e_invalid_setting,   -20006);
    PRAGMA EXCEPTION_INIT(e_duplicate_record,  -20007);
    PRAGMA EXCEPTION_INIT(e_delete_blocked,    -20008);
    PRAGMA EXCEPTION_INIT(e_invalid_review,    -20009);
    PRAGMA EXCEPTION_INIT(e_record_not_found,  -20010);

    -- Package state shared with triggers
    g_bulk_load_mode BOOLEAN := FALSE;
    g_current_actor  VARCHAR2(50) := NULL;

    -- Set / get the current application actor (truncated to 30 chars for audit_log.done_by)
    PROCEDURE set_actor(p_username IN VARCHAR2);
    FUNCTION  fn_get_actor RETURN VARCHAR2;

    -- Read threshold from SETTINGS table
    FUNCTION fn_get_setting(p_setting_name IN VARCHAR2) RETURN NUMBER;

    -- Validate user exists, is ACTIVE, and holds one of p_allowed_roles (comma-separated, e.g. 'ANALYST' or 'CITIZEN,ANALYST,ADMIN')
    PROCEDURE validate_user_access(
        p_username      IN  VARCHAR2,
        p_allowed_roles IN  VARCHAR2,
        p_user_id       OUT NUMBER
    );

    -- Autonomous audit log writer (commits independently, ideal for DELETE_BLOCKED)
    PROCEDURE log_audit_autonomous(
        p_table_name  IN VARCHAR2,
        p_action_type IN VARCHAR2,
        p_record_id   IN VARCHAR2,
        p_old_value   IN VARCHAR2,
        p_new_value   IN VARCHAR2,
        p_done_by     IN VARCHAR2 DEFAULT NULL
    );
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS

    PROCEDURE set_actor(p_username IN VARCHAR2) IS
    BEGIN
        IF p_username IS NOT NULL AND TRIM(p_username) IS NOT NULL THEN
            g_current_actor := SUBSTR(UPPER(TRIM(p_username)), 1, 50);
        ELSE
            g_current_actor := USER;
        END IF;
    END set_actor;

    FUNCTION fn_get_actor RETURN VARCHAR2 IS
    BEGIN
        RETURN SUBSTR(NVL(g_current_actor, USER), 1, 30);
    END fn_get_actor;

    FUNCTION fn_get_setting(p_setting_name IN VARCHAR2) RETURN NUMBER IS
        v_val NUMBER;
    BEGIN
        SELECT setting_value
        INTO v_val
        FROM settings
        WHERE setting_name = UPPER(TRIM(p_setting_name));

        RETURN v_val;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20010, 'Setting "' || p_setting_name || '" was not found in SETTINGS.');
    END fn_get_setting;

    PROCEDURE validate_user_access(
        p_username      IN  VARCHAR2,
        p_allowed_roles IN  VARCHAR2,
        p_user_id       OUT NUMBER
    ) IS
        v_role_name   VARCHAR2(50);
        v_status      VARCHAR2(10);
        v_clean_user  VARCHAR2(50);
    BEGIN
        v_clean_user := UPPER(TRIM(p_username));
        IF v_clean_user IS NULL THEN
            RAISE_APPLICATION_ERROR(-20003, 'Access denied: username cannot be empty.');
        END IF;

        BEGIN
            SELECT u.user_id, r.role_name, u.account_status
            INTO p_user_id, v_role_name, v_status
            FROM app_users u
            JOIN roles r ON r.role_id = u.role_id
            WHERE UPPER(u.db_username) = v_clean_user;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(
                    -20003,
                    'Access denied: user "' || v_clean_user || '" is not registered in APP_USERS.'
                );
        END;

        IF v_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(
                -20001,
                'Access denied: account "' || v_clean_user || '" is INACTIVE and cannot perform any action.'
            );
        END IF;

        IF INSTR(',' || UPPER(REPLACE(p_allowed_roles, ' ', '')) || ',', ',' || UPPER(v_role_name) || ',') = 0 THEN
            RAISE_APPLICATION_ERROR(
                -20002,
                'Access denied: user "' || v_clean_user || '" has role ' || v_role_name ||
                ', which is not permitted for this action (requires: ' || p_allowed_roles || ').'
            );
        END IF;

        set_actor(v_clean_user);
    END validate_user_access;

    PROCEDURE log_audit_autonomous(
        p_table_name  IN VARCHAR2,
        p_action_type IN VARCHAR2,
        p_record_id   IN VARCHAR2,
        p_old_value   IN VARCHAR2,
        p_new_value   IN VARCHAR2,
        p_done_by     IN VARCHAR2 DEFAULT NULL
    ) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
        v_actor VARCHAR2(30);
    BEGIN
        v_actor := SUBSTR(NVL(NULLIF(TRIM(p_done_by), ''), fn_get_actor), 1, 30);

        INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
        VALUES (
            SUBSTR(p_table_name, 1, 30),
            p_action_type,
            SUBSTR(p_record_id, 1, 50),
            SUBSTR(p_old_value, 1, 400),
            SUBSTR(p_new_value, 1, 400),
            v_actor
        );
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
    END log_audit_autonomous;

END pkg_security;
/

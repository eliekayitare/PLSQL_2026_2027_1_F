-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/04_core_pkg.sql
-- Purpose: Shared security, business-rule helpers and immutable history.
-- ============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE wlg_core_pkg AS
    -- Custom exceptions with fixed Oracle error numbers ---------------------
    ex_access_denied     EXCEPTION;
    ex_role_denied       EXCEPTION;
    ex_invalid_period    EXCEPTION;
    ex_invalid_volume    EXCEPTION;
    ex_audit_immutable   EXCEPTION;
    ex_invalid_state     EXCEPTION;
    ex_missing_parameter EXCEPTION;

    PRAGMA EXCEPTION_INIT(ex_access_denied,     -20001);
    PRAGMA EXCEPTION_INIT(ex_role_denied,       -20002);
    PRAGMA EXCEPTION_INIT(ex_invalid_period,    -20003);
    PRAGMA EXCEPTION_INIT(ex_invalid_volume,    -20004);
    PRAGMA EXCEPTION_INIT(ex_audit_immutable,   -20005);
    PRAGMA EXCEPTION_INIT(ex_invalid_state,     -20006);
    PRAGMA EXCEPTION_INIT(ex_missing_parameter, -20007);

    -- The actor of the current PL/SQL call.  Triggers use it for history.
    g_actor_user_id NUMBER;
    g_actor_role    VARCHAR2(20);

    PROCEDURE set_actor_context(p_user_id IN NUMBER);

    -- BR1: the user must exist, be ACTIVE and hold one of the allowed roles.
    PROCEDURE assert_access(p_user_id       IN NUMBER,
                            p_allowed_roles IN VARCHAR2);

    FUNCTION get_param(p_name IN VARCHAR2) RETURN NUMBER;

    FUNCTION get_nrw_pct(p_supplied IN NUMBER, p_billed IN NUMBER) RETURN NUMBER;

    FUNCTION get_zone_threshold(p_zone_id IN NUMBER) RETURN NUMBER;

    FUNCTION make_zone_code(p_tariff IN VARCHAR2, p_use IN VARCHAR2) RETURN VARCHAR2;

    -- BR3: reporting period must be YYYY-MM, inside the allowed years and
    --      present in reporting_periods.
    PROCEDURE ensure_period(p_period_code IN  VARCHAR2,
                            p_period_id   OUT NUMBER);

    -- Append one row to the immutable history table.
    PROCEDURE log_audit(p_user_id  IN NUMBER,
                        p_action    IN VARCHAR2,
                        p_table     IN VARCHAR2,
                        p_key       IN VARCHAR2,
                        p_old_value IN VARCHAR2,
                        p_new_value IN VARCHAR2);
END wlg_core_pkg;
/

CREATE OR REPLACE PACKAGE BODY wlg_core_pkg AS

    PROCEDURE set_actor_context(p_user_id IN NUMBER) IS
    BEGIN
        g_actor_user_id := p_user_id;
    END set_actor_context;

    PROCEDURE assert_access(p_user_id       IN NUMBER,
                            p_allowed_roles IN VARCHAR2) IS
        v_status   sys_users.account_status%TYPE;
        v_role     sys_roles.role_code%TYPE;
        v_username sys_users.username%TYPE;
        v_allowed  VARCHAR2(200);
    BEGIN
        BEGIN
            SELECT u.account_status, r.role_code, u.username
              INTO v_status, v_role, v_username
              FROM sys_users u
              JOIN sys_roles r ON r.role_id = u.role_id
             WHERE u.user_id = p_user_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20001,
                    'Access denied: user id ' || NVL(TO_CHAR(p_user_id), 'NULL') ||
                    ' does not exist.');
        END;

        IF v_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20001,
                'Access denied: account ' || v_username || ' is ' || v_status ||
                '. Only ACTIVE accounts may perform actions.');
        END IF;

        v_allowed := ',' || REPLACE(UPPER(NVL(p_allowed_roles, '')), ' ', '') || ',';
        IF INSTR(v_allowed, ',' || UPPER(v_role) || ',') = 0 THEN
            RAISE_APPLICATION_ERROR(-20002,
                'Access denied: role ' || v_role || ' is not allowed for this action ' ||
                '(allowed: ' || p_allowed_roles || ').');
        END IF;

        g_actor_user_id := p_user_id;
        g_actor_role    := v_role;
    END assert_access;

    FUNCTION get_param(p_name IN VARCHAR2) RETURN NUMBER IS
        v_value sys_parameters.param_value%TYPE;
    BEGIN
        BEGIN
            SELECT param_value INTO v_value
              FROM sys_parameters
             WHERE param_name = p_name;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20007,
                    'Configuration parameter ' || p_name || ' is missing.');
        END;
        RETURN v_value;
    END get_param;

    FUNCTION get_nrw_pct(p_supplied IN NUMBER, p_billed IN NUMBER) RETURN NUMBER IS
        v_loss NUMBER;
    BEGIN
        IF p_supplied IS NULL OR p_supplied <= 0 THEN
            RETURN 0;
        END IF;
        v_loss := GREATEST(p_supplied - NVL(p_billed, 0), 0);
        RETURN ROUND(v_loss / p_supplied * 100, 2);
    END get_nrw_pct;

    FUNCTION get_zone_threshold(p_zone_id IN NUMBER) RETURN NUMBER IS
        v_pct water_zones.loss_threshold_pct%TYPE;
    BEGIN
        SELECT loss_threshold_pct INTO v_pct
          FROM water_zones
         WHERE zone_id = p_zone_id;
        RETURN v_pct;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20006,
                'Zone id ' || p_zone_id || ' does not exist.');
    END get_zone_threshold;

    FUNCTION make_zone_code(p_tariff IN VARCHAR2, p_use IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN SUBSTR(
                   REGEXP_REPLACE(UPPER(TRIM(p_tariff) || '_' || TRIM(p_use)),
                                  '[^A-Z0-9]+', '_'),
                   1, 40);
    END make_zone_code;

    PROCEDURE ensure_period(p_period_code IN  VARCHAR2,
                            p_period_id   OUT NUMBER) IS
        v_date DATE;
        v_min  NUMBER;
        v_max  NUMBER;
    BEGIN
        IF p_period_code IS NULL
           OR NOT REGEXP_LIKE(TRIM(p_period_code), '^\d{4}-\d{2}$') THEN
            RAISE_APPLICATION_ERROR(-20003,
                'Invalid reporting period "' || NVL(p_period_code, 'NULL') ||
                '". Expected format YYYY-MM.');
        END IF;

        BEGIN
            v_date := TO_DATE(TRIM(p_period_code) || '-01', 'YYYY-MM-DD');
        EXCEPTION
            WHEN OTHERS THEN
                RAISE_APPLICATION_ERROR(-20003,
                    'Reporting period "' || p_period_code || '" is not a real month.');
        END;

        v_min := get_param('MIN_VALID_YEAR');
        v_max := get_param('MAX_VALID_YEAR');
        IF EXTRACT(YEAR FROM v_date) < v_min OR EXTRACT(YEAR FROM v_date) > v_max THEN
            RAISE_APPLICATION_ERROR(-20003,
                'Reporting period ' || p_period_code || ' is outside the allowed years ' ||
                v_min || '-' || v_max || '.');
        END IF;

        BEGIN
            SELECT period_id INTO p_period_id
              FROM reporting_periods
             WHERE period_code = TRIM(p_period_code);
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20003,
                    'Reporting period ' || p_period_code ||
                    ' is not present in REPORTING_PERIODS.');
        END;
    END ensure_period;

    PROCEDURE log_audit(p_user_id  IN NUMBER,
                        p_action    IN VARCHAR2,
                        p_table     IN VARCHAR2,
                        p_key       IN VARCHAR2,
                        p_old_value IN VARCHAR2,
                        p_new_value IN VARCHAR2) IS
        v_user_id  NUMBER := NVL(p_user_id, 1);
        v_username sys_users.username%TYPE := 'SYSTEM';
        v_role     sys_roles.role_code%TYPE := 'SYSTEM';
    BEGIN
        BEGIN
            SELECT u.username, r.role_code
              INTO v_username, v_role
              FROM sys_users u
              JOIN sys_roles r ON r.role_id = u.role_id
             WHERE u.user_id = v_user_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                v_username := 'SYSTEM';
                v_role     := 'SYSTEM';
        END;

        INSERT INTO audit_log (
            actor_user_id, actor_username, actor_role,
            action_type, table_name, record_key, old_value, new_value
        ) VALUES (
            v_user_id, v_username, v_role,
            SUBSTR(p_action, 1, 30), SUBSTR(p_table, 1, 40), SUBSTR(p_key, 1, 100),
            SUBSTR(p_old_value, 1, 1000), SUBSTR(p_new_value, 1, 1000)
        );
    END log_audit;

END wlg_core_pkg;
/

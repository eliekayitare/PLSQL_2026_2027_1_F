-- =====================================================================
-- TechWorth | Step 2C-1: rules package + access package + starting data

-- PACKAGE 1: PKG_RULES -------------------------------------------------
-- ALL rule values and custom exceptions live here
CREATE OR REPLACE PACKAGE pkg_rules AS
    -- R1  Pay must be between these two values (USD per year)
    c_min_pay_usd     CONSTANT NUMBER := 1000;
    c_max_pay_usd     CONSTANT NUMBER := 1000000;
    -- R2  Work experience can not be more than this many years
    c_max_experience  CONSTANT NUMBER := 50;
    -- R3  A group (country, role...) needs at least this many people
    --     before we show a statistic for it (used in later steps)
    c_min_group_size  CONSTANT NUMBER := 30;
    -- How many rows the load reads at a time (BULK COLLECT LIMIT)
    c_batch_size      CONSTANT PLS_INTEGER := 5000;

    -- Custom exceptions: each has its own error number (-20000 to -20999)
    e_unknown_user  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_user,  -20010);
    e_inactive_user EXCEPTION;  PRAGMA EXCEPTION_INIT(e_inactive_user, -20011);
    e_not_allowed   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_allowed,   -20012);
    e_year_loaded   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_year_loaded,   -20020);
END pkg_rules;
/

-- PACKAGE 2: PKG_ACCESS ------------------------------------------------
-- Every action calls CHECK_ACCESS first:
--   1) does the user exist?  2) is the user ACTIVE?  3) may the role do it?
CREATE OR REPLACE PACKAGE pkg_access AS
    PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2);
    FUNCTION  current_username RETURN VARCHAR2;
END pkg_access;
/
CREATE OR REPLACE PACKAGE BODY pkg_access AS
    g_username VARCHAR2(50);
    PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2) IS
        v_username VARCHAR2(50);
        v_status   VARCHAR2(10);
        v_role     VARCHAR2(30);
        v_allowed  NUMBER;
    BEGIN
        BEGIN
            SELECT u.username, u.status, r.role_name
              INTO v_username, v_status, v_role
              FROM app_users u
              JOIN roles r ON r.role_id = u.role_id
             WHERE u.user_id = p_user_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20010,
                    'User id ' || p_user_id || ' does not exist.');
        END;

        IF v_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20011,
                'User ' || v_username || ' is ' || v_status ||
                ' and cannot do any action.');
        END IF;

        SELECT COUNT(*)
          INTO v_allowed
          FROM role_permissions rp
          JOIN roles r ON r.role_id = rp.role_id
         WHERE r.role_name = v_role
           AND rp.action_name = p_action;

        IF v_allowed = 0 THEN
            RAISE_APPLICATION_ERROR(-20012,
                'Role ' || v_role || ' cannot do ' || p_action || '.');
        END IF;

        g_username := v_username;      -- access granted: remember the user
    END check_access;

    FUNCTION current_username RETURN VARCHAR2 IS
    BEGIN
        RETURN NVL(g_username, USER);
    END current_username;
END pkg_access;
/

-- STARTING DATA: who may do what ---------------------------------------
INSERT INTO role_permissions (role_id, action_name)
SELECT r.role_id, a.action_name
  FROM roles r
  JOIN (
        SELECT 'ADMIN' role_name, 'RUN_LOAD'        action_name FROM dual UNION ALL
        SELECT 'ADMIN',           'MANAGE_USERS'                FROM dual UNION ALL
        SELECT 'ADMIN',           'VIEW_LOGS'                   FROM dual UNION ALL
        SELECT 'ADMIN',           'VIEW_STATS'                  FROM dual UNION ALL
        SELECT 'ADMIN',           'VIEW_PREDICTION'             FROM dual UNION ALL
        SELECT 'ADMIN',           'ASK_AI'                      FROM dual UNION ALL
        SELECT 'ADVISOR',         'VIEW_STATS'                  FROM dual UNION ALL
        SELECT 'ADVISOR',         'VIEW_PREDICTION'             FROM dual UNION ALL
        SELECT 'ADVISOR',         'SAVE_REPORT'                 FROM dual UNION ALL
        SELECT 'ADVISOR',         'ASK_AI'                      FROM dual UNION ALL
        SELECT 'EMPLOYER',        'VIEW_STATS'                  FROM dual UNION ALL
        SELECT 'EMPLOYER',        'VIEW_PREDICTION'             FROM dual UNION ALL
        SELECT 'EMPLOYER',        'CHECK_OFFER'                 FROM dual UNION ALL
        SELECT 'EMPLOYER',        'ASK_AI'                      FROM dual UNION ALL
        SELECT 'JOB_SEEKER',      'VIEW_STATS'                  FROM dual UNION ALL
        SELECT 'JOB_SEEKER',      'VIEW_PREDICTION'             FROM dual UNION ALL
        SELECT 'JOB_SEEKER',      'ASK_AI'                      FROM dual
       ) a ON a.role_name = r.role_name;

INSERT INTO app_users (username, full_name, role_id, status)
SELECT 'aline_seeker', 'Aline (job seeker)', role_id, 'ACTIVE' FROM roles WHERE role_name = 'JOB_SEEKER';
INSERT INTO app_users (username, full_name, role_id, status)
SELECT 'beata_advisor', 'Beata (advisor)', role_id, 'ACTIVE' FROM roles WHERE role_name = 'ADVISOR';
INSERT INTO app_users (username, full_name, role_id, status)
SELECT 'celestin_employer', 'Celestin (employer)', role_id, 'ACTIVE' FROM roles WHERE role_name = 'EMPLOYER';
INSERT INTO app_users (username, full_name, role_id, status)
SELECT 'dina_inactive', 'Dina (inactive advisor)', role_id, 'INACTIVE' FROM roles WHERE role_name = 'ADVISOR';

COMMIT;

-- Check: 5 users (admin + 4 demo) and 17 permissions
-- SELECT u.user_id, u.username, u.status, r.role_name FROM app_users u JOIN roles r ON r.role_id = u.role_id ORDER BY u.user_id;
-- SELECT COUNT(*) FROM role_permissions;

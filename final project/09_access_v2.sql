-- =====================================================================
-- TechWorth | Step 3-5, part 1: PKG_ACCESS version 2
-- It REPLACES the package from 05.
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_access AS
    PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2);
    PROCEDURE require_admin;
    FUNCTION  current_username RETURN VARCHAR2;
    FUNCTION  current_role     RETURN VARCHAR2;
    FUNCTION  current_action   RETURN VARCHAR2;
END pkg_access;
/

CREATE OR REPLACE PACKAGE BODY pkg_access AS
    -- who is working in this session, set by CHECK_ACCESS
    g_username VARCHAR2(50);
    g_role     VARCHAR2(30);
    g_action   VARCHAR2(50);

    PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2) IS
        v_username VARCHAR2(50);
        v_status   VARCHAR2(10);
        v_role     VARCHAR2(30);
        v_allowed  NUMBER;
    BEGIN
        -- start clean: if the check fails, nobody stays logged in
        g_username := NULL;  g_role := NULL;  g_action := NULL;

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

        g_username := v_username;      -- access granted: remember who and what
        g_role     := v_role;
        g_action   := p_action;
    END check_access;

    -- Called by the triggers on the data tables: only ADMIN may pass.
    PROCEDURE require_admin IS
    BEGIN
        IF NVL(g_role, 'NONE') <> 'ADMIN' THEN
            RAISE_APPLICATION_ERROR(-20030,
                'Only ADMIN can change data. Current role: ' ||
                NVL(g_role, 'not logged in') || '.');
        END IF;
    END require_admin;

    FUNCTION current_username RETURN VARCHAR2 IS
    BEGIN RETURN NVL(g_username, USER); END current_username;

    FUNCTION current_role RETURN VARCHAR2 IS
    BEGIN RETURN g_role; END current_role;

    FUNCTION current_action RETURN VARCHAR2 IS
    BEGIN RETURN g_action; END current_action;
END pkg_access;
/

-- ADMIN may also change data directly (used for manual fixes and tests)
INSERT INTO role_permissions (role_id, action_name)
SELECT role_id, 'CHANGE_DATA' FROM roles WHERE role_name = 'ADMIN';
COMMIT;

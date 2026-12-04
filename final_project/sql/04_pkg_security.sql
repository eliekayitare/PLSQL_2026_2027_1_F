-- =====================================================================
-- 04_pkg_security.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Every other package will call pkg_security first. It answers two questions:
--   1. Is this person real AND active?      (rule 1)
--   2. Is their role allowed to do this?    (rule 1)
-- and, for managers, "is this their own cooperative?"   (rule 2)
-- Error numbers, one per rule, so every message maps to a rule you can name:
--   -20001 account inactive   -20002 role not permitted
--   -20003 user not found     -20004 outside your own cooperative/district
-- =====================================================================

-- ---------- The package SPECIFICATION: the list of what others may call ----------
CREATE OR REPLACE PACKAGE pkg_security AS

  -- Custom exceptions. Other code can catch them by name, e.g. WHEN pkg_security.e_inactive_user.
  e_inactive_user  EXCEPTION;
  e_not_permitted  EXCEPTION;
  e_unknown_user   EXCEPTION;
  e_out_of_scope   EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_inactive_user, -20001);
  PRAGMA EXCEPTION_INIT(e_not_permitted, -20002);
  PRAGMA EXCEPTION_INIT(e_unknown_user,  -20003);
  PRAGMA EXCEPTION_INIT(e_out_of_scope,  -20004);

  -- Stops with a clear error unless the user exists, is ACTIVE and has one of the
  -- allowed roles. p_allowed_roles is a comma list, e.g. 'ADMIN,AGRONOMIST'.
  PROCEDURE require_role(p_user_id IN NUMBER, p_allowed_roles IN VARCHAR2);

  FUNCTION get_role(p_user_id IN NUMBER) RETURN VARCHAR2;

  -- Who was the last person who passed require_role in this session?
  -- Triggers use this to record WHO made a change in the audit log.
  FUNCTION current_user_id RETURN NUMBER;

  -- Forget who is acting (called at the end of an action, so a stale identity never lingers).
  PROCEDURE clear_current_user;

  -- TRUE if this user may see this cooperative:
  --   ADMIN: all   COOP_MANAGER: only their own   AGRONOMIST / FIELD_AGENT: their districts
  FUNCTION can_see_cooperative(p_user_id IN NUMBER, p_cooperative_id IN NUMBER) RETURN BOOLEAN;
  PROCEDURE require_cooperative_access(p_user_id IN NUMBER, p_cooperative_id IN NUMBER);

  -- Same answer as can_see_cooperative but as 'Y' / 'N', so it can be used inside a SELECT.
  FUNCTION can_see_cooperative_yn(p_user_id IN NUMBER, p_cooperative_id IN NUMBER) RETURN VARCHAR2;

  -- Test helper for demos: returns 'OK' or the error message, so you can run it inside a SELECT.
  FUNCTION try_access(p_user_id IN NUMBER, p_allowed_roles IN VARCHAR2) RETURN VARCHAR2;

END pkg_security;
/

-- ---------- The package BODY: the actual code ----------
CREATE OR REPLACE PACKAGE BODY pkg_security AS

  g_user_id NUMBER;     -- remembered between calls in the same session

  FUNCTION get_role(p_user_id IN NUMBER) RETURN VARCHAR2 IS
    v_role roles.role_name%TYPE;
  BEGIN
    SELECT r.role_name INTO v_role
    FROM   app_users u JOIN roles r ON r.role_id = u.role_id
    WHERE  u.user_id = p_user_id;
    RETURN v_role;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN NULL;     -- no such user
  END get_role;

  FUNCTION current_user_id RETURN NUMBER IS
  BEGIN
    RETURN g_user_id;
  END current_user_id;

  PROCEDURE clear_current_user IS
  BEGIN
    g_user_id := NULL;
  END clear_current_user;

  PROCEDURE require_role(p_user_id IN NUMBER, p_allowed_roles IN VARCHAR2) IS
    v_status app_users.status%TYPE;
    v_role   roles.role_name%TYPE;
  BEGIN
    g_user_id := NULL;      -- a failed check must never leave a previous person "logged in"
    -- 1. does the user exist? what are their status and role?
    BEGIN
      SELECT u.status, r.role_name INTO v_status, v_role
      FROM   app_users u JOIN roles r ON r.role_id = u.role_id
      WHERE  u.user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20003,
          'Access denied: user ' || NVL(TO_CHAR(p_user_id), 'NULL') || ' does not exist.');
    END;

    -- 2. inactive accounts can do nothing at all
    IF v_status <> 'ACTIVE' THEN
      RAISE_APPLICATION_ERROR(-20001,
        'Access denied: the account of user ' || p_user_id || ' is inactive.');
    END IF;

    -- 3. is the role on the allowed list? (we wrap both sides in commas so ADMIN cannot match SUBADMIN)
    IF INSTR(',' || p_allowed_roles || ',', ',' || v_role || ',') = 0 THEN
      RAISE_APPLICATION_ERROR(-20002,
        'Access denied: role ' || v_role || ' is not allowed to do this. Allowed roles: '
        || p_allowed_roles || '.');
    END IF;

    g_user_id := p_user_id;     -- passed all checks: remember who is acting
  END require_role;

  FUNCTION can_see_cooperative(p_user_id IN NUMBER, p_cooperative_id IN NUMBER) RETURN BOOLEAN IS
    v_role roles.role_name%TYPE := get_role(p_user_id);
    v_n    NUMBER := 0;
  BEGIN
    IF v_role = 'ADMIN' THEN
      RETURN TRUE;
    ELSIF v_role = 'COOP_MANAGER' THEN
      SELECT COUNT(*) INTO v_n
      FROM   cooperative_users
      WHERE  user_id = p_user_id AND cooperative_id = p_cooperative_id;
    ELSIF v_role IN ('AGRONOMIST', 'FIELD_AGENT') THEN
      SELECT COUNT(*) INTO v_n
      FROM   user_districts ud JOIN cooperatives c ON c.district_id = ud.district_id
      WHERE  ud.user_id = p_user_id AND c.cooperative_id = p_cooperative_id;
    END IF;
    RETURN v_n > 0;
  END can_see_cooperative;

  PROCEDURE require_cooperative_access(p_user_id IN NUMBER, p_cooperative_id IN NUMBER) IS
  BEGIN
    IF NOT can_see_cooperative(p_user_id, p_cooperative_id) THEN
      RAISE_APPLICATION_ERROR(-20004,
        'Access denied: user ' || p_user_id || ' is not allowed to see cooperative '
        || p_cooperative_id || '.');
    END IF;
  END require_cooperative_access;

  FUNCTION can_see_cooperative_yn(p_user_id IN NUMBER, p_cooperative_id IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE WHEN can_see_cooperative(p_user_id, p_cooperative_id) THEN 'Y' ELSE 'N' END;
  END can_see_cooperative_yn;

  FUNCTION try_access(p_user_id IN NUMBER, p_allowed_roles IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    require_role(p_user_id, p_allowed_roles);
    RETURN 'OK';
  EXCEPTION
    WHEN OTHERS THEN
      RETURN SQLERRM;           -- the message, including its ORA-200xx number
  END try_access;

END pkg_security;
/

-- CHECK 1: compile errors. An EMPTY result means the package compiled cleanly.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;

-- CHECK 2: the access test. Who may do an ADMIN-only action?
--   admin1 should say OK. Everyone else should be denied with a clear message.
--   agronomist_old should say its account is INACTIVE. User 999 should say it does not exist.
SELECT user_id, username, pkg_security.try_access(user_id, 'ADMIN') AS result
FROM   app_users
UNION ALL
SELECT 999, 'no_such_user', pkg_security.try_access(999, 'ADMIN') FROM dual
ORDER  BY 1;

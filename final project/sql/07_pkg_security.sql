CREATE OR REPLACE PACKAGE pkg_security AS
  c_admin      CONSTANT VARCHAR2(30) := 'DATA_ADMIN';
  c_ranger     CONSTANT VARCHAR2(30) := 'RANGER_OFFICER';
  c_researcher CONSTANT VARCHAR2(30) := 'RESEARCHER';

  e_user_not_found   EXCEPTION;
  e_user_inactive    EXCEPTION;
  e_role_not_allowed EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_user_not_found,   -20001);
  PRAGMA EXCEPTION_INIT(e_user_inactive,    -20002);
  PRAGMA EXCEPTION_INIT(e_role_not_allowed, -20003);

  FUNCTION  get_role(p_username IN VARCHAR2) RETURN VARCHAR2;
  PROCEDURE require_role(p_username IN VARCHAR2,
                         p_role_1   IN VARCHAR2,
                         p_role_2   IN VARCHAR2 DEFAULT NULL);
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS

  -- get_role: returns the role name of an ACTIVE user.
  -- Raises -20001 if the user does not exist and -20002 if the account is inactive,
  -- so an inactive account is blocked whatever its role.
  FUNCTION get_role(p_username IN VARCHAR2) RETURN VARCHAR2 IS
    l_role   roles.role_name%TYPE;
    l_active app_users.is_active%TYPE;
  BEGIN
    SELECT r.role_name, u.is_active
      INTO l_role, l_active
      FROM app_users u
      JOIN roles r ON r.role_id = u.role_id
     WHERE u.username = UPPER(TRIM(p_username));

    IF l_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20002, 'Account ' || UPPER(TRIM(p_username))
                              || ' is inactive and cannot perform any action');
    END IF;
    RETURN l_role;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20001, 'User ' || NVL(UPPER(TRIM(p_username)), '(none)')
                              || ' does not exist');
  END get_role;

  -- require_role: stops the action with -20003 unless the user's role is p_role_1 or p_role_2.
  PROCEDURE require_role(p_username IN VARCHAR2,
                         p_role_1   IN VARCHAR2,
                         p_role_2   IN VARCHAR2 DEFAULT NULL) IS
    l_role roles.role_name%TYPE;
  BEGIN
    l_role := get_role(p_username);        -- also checks the account is active
    IF l_role <> p_role_1 AND (p_role_2 IS NULL OR l_role <> p_role_2) THEN
      RAISE_APPLICATION_ERROR(-20003, 'Access denied: role ' || l_role
          || ' cannot do this action (allowed: ' || p_role_1
          || CASE WHEN p_role_2 IS NOT NULL THEN ' or ' || p_role_2 END || ')');
    END IF;
  END require_role;

END pkg_security;
/
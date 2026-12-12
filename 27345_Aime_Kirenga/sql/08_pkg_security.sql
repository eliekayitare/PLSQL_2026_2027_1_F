CREATE OR REPLACE PACKAGE pkg_security AS

  PROCEDURE check_access (p_user_id       IN NUMBER,
                          p_allowed_roles IN VARCHAR2);

  FUNCTION current_user_id RETURN NUMBER;

END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS

  g_user_id  app_users.user_id%TYPE;

  PROCEDURE check_access (p_user_id       IN NUMBER,
                          p_allowed_roles IN VARCHAR2) IS
    v_name    app_users.full_name%TYPE;
    v_active  app_users.is_active%TYPE;
    v_role    roles.role_name%TYPE;
  BEGIN
    BEGIN
      SELECT u.full_name, u.is_active, r.role_name
      INTO   v_name, v_active, v_role
      FROM   app_users u
      JOIN   roles r ON r.role_id = u.role_id
      WHERE  u.user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20100,
          'Access denied: user ' || p_user_id || ' does not exist.');
    END;

    IF v_active = 'N' THEN
      RAISE_APPLICATION_ERROR(-20101,
        'Access denied: the account of ' || v_name || ' is inactive. No action is allowed.');
    END IF;

    IF INSTR(',' || p_allowed_roles || ',', ',' || v_role || ',') = 0 THEN
      RAISE_APPLICATION_ERROR(-20102,
        'Access denied: ' || v_name || ' has role ' || v_role ||
        '. This action is only allowed for: ' || p_allowed_roles || '.');
    END IF;

    g_user_id := p_user_id;
  END check_access;

  FUNCTION current_user_id RETURN NUMBER IS
  BEGIN
    RETURN g_user_id;
  END current_user_id;

END pkg_security;
/
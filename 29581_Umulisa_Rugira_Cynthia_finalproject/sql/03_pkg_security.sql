-- 03_pkg_security.sql   RUN AS: lf_app
-- pkg_errors   : all custom exceptions (name <-> error number) in one place
-- pkg_security : login, role check, active check, own-airport check

CREATE OR REPLACE PACKAGE pkg_errors AS
  e_bad_item          EXCEPTION; PRAGMA EXCEPTION_INIT(e_bad_item,          -20001); -- rule 1
  e_match_mismatch    EXCEPTION; PRAGMA EXCEPTION_INIT(e_match_mismatch,    -20002); -- rule 2
  e_already_returned  EXCEPTION; PRAGMA EXCEPTION_INIT(e_already_returned,  -20003); -- rule 3
  e_claim_not_ready   EXCEPTION; PRAGMA EXCEPTION_INIT(e_claim_not_ready,   -20004); -- rule 4
  e_costly_admin_only EXCEPTION; PRAGMA EXCEPTION_INIT(e_costly_admin_only, -20005); -- rule 5
  e_not_own_airport   EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_own_airport,   -20006); -- rule 6
  e_for_disposal      EXCEPTION; PRAGMA EXCEPTION_INIT(e_for_disposal,      -20007); -- rule 7
  e_not_logged_in     EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_logged_in,     -20010);
  e_inactive_user     EXCEPTION; PRAGMA EXCEPTION_INIT(e_inactive_user,     -20011);
  e_wrong_role        EXCEPTION; PRAGMA EXCEPTION_INIT(e_wrong_role,        -20012);
  e_unknown_user      EXCEPTION; PRAGMA EXCEPTION_INIT(e_unknown_user,      -20013);
  e_not_found         EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_found,         -20014);
  e_bad_state         EXCEPTION; PRAGMA EXCEPTION_INIT(e_bad_state,         -20015);
  e_not_owner         EXCEPTION; PRAGMA EXCEPTION_INIT(e_not_owner,         -20016);
  e_bad_input         EXCEPTION; PRAGMA EXCEPTION_INIT(e_bad_input,         -20017);
END pkg_errors;
/

CREATE OR REPLACE PACKAGE pkg_security AS
  g_loading BOOLEAN := FALSE;   -- TRUE only while pkg_load runs (triggers skip the 18,000 bulk rows)

  PROCEDURE login(p_username VARCHAR2);
  PROCEDURE logout;
  -- Stops with an error unless: someone is logged in, the account is still active,
  -- and the role is one of the allowed roles.
  PROCEDURE require_role(p_r1 VARCHAR2, p_r2 VARCHAR2 DEFAULT NULL, p_r3 VARCHAR2 DEFAULT NULL);
  -- Rule 6: an OFFICER may only work at their own airport (ADMIN may work anywhere).
  PROCEDURE require_own_airport(p_airport_id NUMBER);
  FUNCTION current_user_id    RETURN NUMBER;
  FUNCTION current_role_name  RETURN VARCHAR2;
  FUNCTION current_airport_id RETURN NUMBER;
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS
  g_user_id NUMBER;
  g_role    VARCHAR2(20);
  g_airport NUMBER;

  FUNCTION current_user_id    RETURN NUMBER   IS BEGIN RETURN g_user_id; END;
  FUNCTION current_role_name  RETURN VARCHAR2 IS BEGIN RETURN g_role;    END;
  FUNCTION current_airport_id RETURN NUMBER   IS BEGIN RETURN g_airport; END;

  PROCEDURE logout IS
  BEGIN
    g_user_id := NULL; g_role := NULL; g_airport := NULL;
  END logout;

  PROCEDURE login(p_username VARCHAR2) IS
    l_id NUMBER; l_role VARCHAR2(20); l_air NUMBER; l_active CHAR(1);
  BEGIN
    logout;
    SELECT u.user_id, r.role_name, u.airport_id, u.is_active
      INTO l_id, l_role, l_air, l_active
      FROM app_users u JOIN roles r ON r.role_id = u.role_id
     WHERE u.username = LOWER(TRIM(p_username));
    IF l_active <> 'Y' THEN
      RAISE_APPLICATION_ERROR(-20011, 'Account "' || p_username || '" is inactive. Contact an administrator.');
    END IF;
    g_user_id := l_id; g_role := l_role; g_airport := l_air;
    DBMS_OUTPUT.PUT_LINE('>> Logged in as ' || LOWER(TRIM(p_username)) || ' (' || l_role || ')');
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20013, 'Unknown username: ' || p_username);
  END login;

  PROCEDURE require_role(p_r1 VARCHAR2, p_r2 VARCHAR2 DEFAULT NULL, p_r3 VARCHAR2 DEFAULT NULL) IS
    l_active CHAR(1); l_role VARCHAR2(20); l_air NUMBER; l_allowed VARCHAR2(80);
  BEGIN
    IF g_user_id IS NULL THEN
      RAISE_APPLICATION_ERROR(-20010, 'You are not logged in. Run: EXEC pkg_security.login(''username'');');
    END IF;
    -- Re-read the account EVERY time, so deactivating a user takes effect immediately.
    SELECT u.is_active, r.role_name, u.airport_id INTO l_active, l_role, l_air
      FROM app_users u JOIN roles r ON r.role_id = u.role_id
     WHERE u.user_id = g_user_id;
    IF l_active <> 'Y' THEN
      logout;
      RAISE_APPLICATION_ERROR(-20011, 'Your account is inactive. You cannot do any action.');
    END IF;
    g_role := l_role; g_airport := l_air;
    l_allowed := p_r1 || NVL2(p_r2, ' / ' || p_r2, '') || NVL2(p_r3, ' / ' || p_r3, '');
    IF g_role NOT IN (p_r1, NVL(p_r2, p_r1), NVL(p_r3, p_r1)) THEN
      RAISE_APPLICATION_ERROR(-20012, 'Access denied: role ' || g_role || ' cannot do this. Allowed: ' || l_allowed);
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      logout;
      RAISE_APPLICATION_ERROR(-20013, 'Your account no longer exists.');
  END require_role;

  PROCEDURE require_own_airport(p_airport_id NUMBER) IS
    l_name VARCHAR2(60);
  BEGIN
    IF g_role = 'OFFICER' AND (g_airport IS NULL OR g_airport <> p_airport_id) THEN
      SELECT city_name INTO l_name FROM airports WHERE airport_id = g_airport;
      RAISE_APPLICATION_ERROR(-20006, 'Rule 6: an officer can only work at their own airport (' || l_name || ').');
    END IF;
  END require_own_airport;
END pkg_security;
/
SHOW ERRORS

-- =====================================================================
-- EV Charge Watch  |  06_pkg_security.sql
-- PKG_SECURITY: access control shared by every package.
--
--   * check_access: the first call of every procedure. Refuses unknown
--     users, inactive accounts and roles without the permission.
--   * All custom error codes and named exceptions are declared here, so
--     the complete list of ORA-20xxx messages lives in one place.
--   * Remembers which application user passed the check, so the audit
--     triggers record the person, not only the database account.
--   * Refused attempts are logged as DENIED in an autonomous transaction,
--     so the record survives even when the caller rolls back.
--   * set_user_status: the admin action that activates or deactivates
--     an account.
-- =====================================================================

SET SERVEROUTPUT ON

-- Allow 'DENIED' in the audit history (re-runnable)
ALTER TABLE audit_log DROP CONSTRAINT ck_audit_action;
ALTER TABLE audit_log ADD CONSTRAINT ck_audit_action CHECK (action IN
  ('INSERT', 'UPDATE', 'DELETE', 'APPROVE', 'REJECT', 'CLOSE', 'LOAD', 'DENIED'));

-- ---------------------------------------------------------------------
-- Spec
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_security AS

  -- Error codes: every ORA-20xxx the system raises is listed here
  c_err_inactive        CONSTANT PLS_INTEGER := -20001;  -- account inactive
  c_err_not_allowed     CONSTANT PLS_INTEGER := -20002;  -- role lacks permission
  c_err_no_user         CONSTANT PLS_INTEGER := -20003;  -- user id does not exist
  c_err_bad_value       CONSTANT PLS_INTEGER := -20004;  -- invalid input value
  c_err_energy          CONSTANT PLS_INTEGER := -20011;  -- R1 impossible energy
  c_err_times           CONSTANT PLS_INTEGER := -20012;  -- R2 end before start
  c_err_out_of_service  CONSTANT PLS_INTEGER := -20013;  -- R3 charger out of service
  c_err_overlap         CONSTANT PLS_INTEGER := -20015;  -- R5 port already in use
  c_err_tariff_overlap  CONSTANT PLS_INTEGER := -20016;  -- R6 tariff dates overlap
  c_err_tariff_rise     CONSTANT PLS_INTEGER := -20017;  -- R7 rise needs approval
  c_err_refund          CONSTANT PLS_INTEGER := -20018;  -- R8 refund too large / wrong role

  -- Named exceptions, so callers (and the website) can catch them by name
  e_inactive        EXCEPTION;  PRAGMA EXCEPTION_INIT (e_inactive,        -20001);
  e_not_allowed     EXCEPTION;  PRAGMA EXCEPTION_INIT (e_not_allowed,     -20002);
  e_no_user         EXCEPTION;  PRAGMA EXCEPTION_INIT (e_no_user,         -20003);
  e_bad_value       EXCEPTION;  PRAGMA EXCEPTION_INIT (e_bad_value,       -20004);
  e_energy          EXCEPTION;  PRAGMA EXCEPTION_INIT (e_energy,          -20011);
  e_times           EXCEPTION;  PRAGMA EXCEPTION_INIT (e_times,           -20012);
  e_out_of_service  EXCEPTION;  PRAGMA EXCEPTION_INIT (e_out_of_service,  -20013);
  e_overlap         EXCEPTION;  PRAGMA EXCEPTION_INIT (e_overlap,         -20015);
  e_tariff_overlap  EXCEPTION;  PRAGMA EXCEPTION_INIT (e_tariff_overlap,  -20016);
  e_tariff_rise     EXCEPTION;  PRAGMA EXCEPTION_INIT (e_tariff_rise,     -20017);
  e_refund          EXCEPTION;  PRAGMA EXCEPTION_INIT (e_refund,          -20018);

  -- Raises ORA-20001 / 20002 / 20003 and logs a DENIED row when the user
  -- may not do p_action. On success, remembers p_user_id as the acting user.
  PROCEDURE check_access (p_user_id IN app_users.user_id%TYPE,
                          p_action  IN role_permissions.action%TYPE);

  -- Same test without raising (for the website menu)
  FUNCTION has_permission (p_user_id IN app_users.user_id%TYPE,
                           p_action  IN role_permissions.action%TYPE) RETURN BOOLEAN;

  -- The application user who passed the last access check in this session
  FUNCTION current_user_id RETURN app_users.user_id%TYPE;

  -- Admin action: activate or deactivate a user (needs MANAGE_USERS)
  PROCEDURE set_user_status (p_admin_id IN app_users.user_id%TYPE,
                             p_user_id  IN app_users.user_id%TYPE,
                             p_status   IN app_users.status%TYPE);
END pkg_security;
/

-- ---------------------------------------------------------------------
-- Body
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY pkg_security AS

  g_app_user_id app_users.user_id%TYPE;   -- one value per database session

  -- Writes a DENIED row in its own transaction, so it is kept even if the
  -- caller's work is rolled back after the error.
  PROCEDURE log_denied (p_known_user IN app_users.user_id%TYPE,
                        p_user_id    IN NUMBER,
                        p_action     IN VARCHAR2,
                        p_reason     IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_log (changed_by, action, table_name, record_id, new_value)
    VALUES (p_known_user, 'DENIED', 'APP_USERS', p_user_id,
            SUBSTR(p_action || ' refused: ' || p_reason, 1, 4000));
    COMMIT;
  END log_denied;

  -- -------------------------------------------------------------------
  PROCEDURE check_access (p_user_id IN app_users.user_id%TYPE,
                          p_action  IN role_permissions.action%TYPE) IS
    l_status   app_users.status%TYPE;
    l_role     roles.role_name%TYPE;
    l_username app_users.username%TYPE;
    l_ok       PLS_INTEGER;
  BEGIN
    BEGIN
      SELECT u.status, r.role_name, u.username
      INTO   l_status, l_role, l_username
      FROM   app_users u
      JOIN   roles r ON r.role_id = u.role_id
      WHERE  u.user_id = p_user_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        log_denied(NULL, p_user_id, p_action, 'user does not exist');
        RAISE_APPLICATION_ERROR(c_err_no_user, 'User ' || p_user_id || ' does not exist.');
    END;

    IF l_status <> 'ACTIVE' THEN
      log_denied(p_user_id, p_user_id, p_action, 'account inactive');
      RAISE_APPLICATION_ERROR(c_err_inactive, 'Your account is inactive. Contact the admin.');
    END IF;

    SELECT COUNT(*) INTO l_ok
    FROM   role_permissions p
    JOIN   app_users u ON u.role_id = p.role_id
    WHERE  u.user_id = p_user_id
    AND    p.action  = p_action;

    IF l_ok = 0 THEN
      log_denied(p_user_id, p_user_id, p_action, 'role ' || l_role);
      RAISE_APPLICATION_ERROR(c_err_not_allowed, 'Role ' || l_role || ' cannot ' || p_action || '.');
    END IF;

    -- Passed: remember who is acting (read by the audit triggers)
    g_app_user_id := p_user_id;
    DBMS_SESSION.SET_IDENTIFIER(l_username);
  END check_access;

  -- -------------------------------------------------------------------
  FUNCTION has_permission (p_user_id IN app_users.user_id%TYPE,
                           p_action  IN role_permissions.action%TYPE) RETURN BOOLEAN IS
    l_ok PLS_INTEGER;
  BEGIN
    SELECT COUNT(*) INTO l_ok
    FROM   app_users u
    JOIN   role_permissions p ON p.role_id = u.role_id
    WHERE  u.user_id = p_user_id
    AND    u.status  = 'ACTIVE'
    AND    p.action  = p_action;
    RETURN l_ok > 0;
  END has_permission;

  -- -------------------------------------------------------------------
  FUNCTION current_user_id RETURN app_users.user_id%TYPE IS
  BEGIN
    RETURN g_app_user_id;
  END current_user_id;

  -- -------------------------------------------------------------------
  PROCEDURE set_user_status (p_admin_id IN app_users.user_id%TYPE,
                             p_user_id  IN app_users.user_id%TYPE,
                             p_status   IN app_users.status%TYPE) IS
    l_old app_users.status%TYPE;
  BEGIN
    check_access(p_admin_id, 'MANAGE_USERS');

    IF p_status IS NULL OR p_status NOT IN ('ACTIVE', 'INACTIVE') THEN
      RAISE_APPLICATION_ERROR(c_err_bad_value, 'Status must be ACTIVE or INACTIVE.');
    END IF;
    IF p_admin_id = p_user_id AND p_status = 'INACTIVE' THEN
      RAISE_APPLICATION_ERROR(c_err_bad_value, 'You cannot deactivate your own account.');
    END IF;

    BEGIN
      SELECT status INTO l_old FROM app_users WHERE user_id = p_user_id FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(c_err_no_user, 'User ' || p_user_id || ' does not exist.');
    END;

    UPDATE app_users SET status = p_status WHERE user_id = p_user_id;
    -- The history row is written by TRG_AUDIT_USERS
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('User ' || p_user_id || ' status: ' || l_old || ' -> ' || p_status);
  END set_user_status;

END pkg_security;
/

SHOW ERRORS PACKAGE BODY pkg_security

-- =====================================================================
-- Access-control test cases. Statements 2-4 are refused by design;
-- statement 5 shows that each refusal is recorded.
-- =====================================================================

-- 1) Admin (user 1) deactivates billing officer 2 (user 4)
-- EXEC pkg_security.set_user_status(p_admin_id => 1, p_user_id => 4, p_status => 'INACTIVE');

-- 2) The inactive billing officer tries to approve a refund
-- EXEC pkg_security.check_access(p_user_id => 4, p_action => 'APPROVE_REFUND');
--    -> ORA-20001: Your account is inactive. Contact the admin.

-- 3) A DRIVER (user 5) tries to approve a refund
-- EXEC pkg_security.check_access(p_user_id => 5, p_action => 'APPROVE_REFUND');
--    -> ORA-20002: Role DRIVER cannot APPROVE_REFUND.

-- 4) A DRIVER tries to run the load (pkg_load now uses pkg_security)
-- EXEC pkg_load.run_load(p_user_id => 5);
--    -> ORA-20002: Role DRIVER cannot RUN_LOAD.

-- 5) The refused attempts are in the history, even though they failed
-- SELECT changed_at, changed_by, action, record_id, new_value
-- FROM   audit_log
-- WHERE  action = 'DENIED'
-- ORDER  BY audit_id DESC FETCH FIRST 5 ROWS ONLY;

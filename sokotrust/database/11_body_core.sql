-- =====================================================================
-- SokoTrust | 11_body_core.sql   (run as SOKOTRUST)
-- Bodies: CTX_PKG, UTIL_PKG, SECURITY_PKG
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

CREATE OR REPLACE PACKAGE BODY ctx_pkg AS
  c_ns CONSTANT VARCHAR2(30) := 'SOKOTRUST_CTX';

  PROCEDURE set_app_user(p_user_id IN NUMBER) IS
  BEGIN
    DBMS_SESSION.SET_CONTEXT(c_ns, 'APP_USER_ID', TO_CHAR(p_user_id));
  END set_app_user;

  PROCEDURE clear_app_user IS
  BEGIN
    DBMS_SESSION.SET_CONTEXT(c_ns, 'APP_USER_ID', NULL);
  END clear_app_user;

  PROCEDURE set_mode(p_mode IN VARCHAR2) IS
  BEGIN
    IF UPPER(p_mode) NOT IN ('NORMAL','IMPORT','MAINTENANCE') THEN
      RAISE_APPLICATION_ERROR(-20004, 'Unknown mode ' || p_mode);
    END IF;
    DBMS_SESSION.SET_CONTEXT(c_ns, 'MODE', UPPER(p_mode));
  END set_mode;

  FUNCTION app_user RETURN NUMBER IS
  BEGIN
    RETURN TO_NUMBER(SYS_CONTEXT(c_ns, 'APP_USER_ID'));
  END app_user;

  FUNCTION current_mode RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(SYS_CONTEXT(c_ns, 'MODE'), 'NORMAL');
  END current_mode;

  FUNCTION is_import RETURN BOOLEAN IS
  BEGIN
    RETURN current_mode = 'IMPORT';
  END is_import;

  FUNCTION is_maintenance RETURN BOOLEAN IS
  BEGIN
    RETURN current_mode = 'MAINTENANCE';
  END is_maintenance;
END ctx_pkg;
/

CREATE OR REPLACE PACKAGE BODY util_pkg AS

  FUNCTION cfg(p_key IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT config_value INTO v FROM system_config WHERE config_key = UPPER(p_key);
    RETURN v;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20004, 'Missing configuration key ' || p_key);
  END cfg;

  PROCEDURE audit(p_action IN VARCHAR2, p_table IN VARCHAR2, p_record_id IN VARCHAR2,
                  p_old IN VARCHAR2 DEFAULT NULL, p_new IN VARCHAR2 DEFAULT NULL,
                  p_decision IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    INSERT INTO audit_logs (app_user_id, action, table_name, record_id, old_value, new_value,
                            compliance_decision, outcome)
    VALUES (ctx_pkg.app_user, SUBSTR(p_action,1,30), SUBSTR(p_table,1,30), SUBSTR(p_record_id,1,60),
            SUBSTR(p_old,1,4000), SUBSTR(p_new,1,4000), SUBSTR(p_decision,1,500), 'SUCCESS');
  END audit;

  PROCEDURE audit_denied(p_action IN VARCHAR2, p_table IN VARCHAR2, p_record_id IN VARCHAR2,
                         p_reason IN VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    INSERT INTO audit_logs (app_user_id, action, table_name, record_id, new_value, outcome)
    VALUES (ctx_pkg.app_user, SUBSTR(p_action,1,30), SUBSTR(p_table,1,30), SUBSTR(p_record_id,1,60),
            SUBSTR(p_reason,1,4000), 'DENIED');
    COMMIT;
  END audit_denied;

  PROCEDURE evidence(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_table IN VARCHAR2,
                     p_related_id IN NUMBER, p_summary IN VARCHAR2,
                     p_status IN VARCHAR2, p_score IN NUMBER) IS
  BEGIN
    INSERT INTO evidence_records (seller_id, evidence_type, related_table, related_id, summary,
                                  seller_status_at_time, trust_score_at_time, recorded_by)
    VALUES (p_seller_id, p_type, p_table, p_related_id, SUBSTR(p_summary,1,1000),
            p_status, p_score, ctx_pkg.app_user);
  END evidence;

  PROCEDURE evidence(p_seller_id IN NUMBER, p_type IN VARCHAR2, p_table IN VARCHAR2,
                     p_related_id IN NUMBER, p_summary IN VARCHAR2) IS
    v_status sellers.seller_status%TYPE;
    v_score  sellers.current_trust_score%TYPE;
  BEGIN
    SELECT seller_status, current_trust_score INTO v_status, v_score
      FROM sellers WHERE seller_id = p_seller_id;
    evidence(p_seller_id, p_type, p_table, p_related_id, p_summary, v_status, v_score);
  END evidence;

  FUNCTION brl_to_rwf(p_brl IN NUMBER) RETURN NUMBER IS
  BEGIN
    RETURN ROUND(p_brl * cfg('BRL_TO_RWF'));
  END brl_to_rwf;
END util_pkg;
/

CREATE OR REPLACE PACKAGE BODY security_pkg AS

  -- ---------------------------------------------------------------- helpers
  FUNCTION hash_password(p_salt IN VARCHAR2, p_password IN VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(64);
  BEGIN
    -- dynamic SQL: STANDARD_HASH is a SQL-only function on some Oracle versions
    EXECUTE IMMEDIATE 'SELECT RAWTOHEX(STANDARD_HASH(:1, ''SHA256'')) FROM dual' INTO v USING p_salt || p_password;
    RETURN v;
  END hash_password;

  PROCEDURE check_password_strength(p_password IN VARCHAR2) IS
  BEGIN
    IF p_password IS NULL OR LENGTH(p_password) < 8
       OR NOT REGEXP_LIKE(p_password, '[0-9]') OR NOT REGEXP_LIKE(p_password, '[A-Za-z]') THEN
      RAISE_APPLICATION_ERROR(-20004, 'Password must be at least 8 characters and contain letters and digits');
    END IF;
  END check_password_strength;

  FUNCTION role_id_of(p_role_code IN VARCHAR2) RETURN NUMBER IS
    v NUMBER;
  BEGIN
    SELECT role_id INTO v FROM roles WHERE role_code = UPPER(p_role_code);
    RETURN v;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20004, 'Unknown role ' || p_role_code);
  END role_id_of;

  PROCEDURE register_failed_login(p_user_id IN NUMBER) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_max NUMBER := util_pkg.cfg('MAX_FAILED_LOGINS');
  BEGIN
    UPDATE users
       SET failed_logins  = failed_logins + 1,
           account_status = CASE WHEN failed_logins + 1 >= v_max THEN 'INACTIVE' ELSE account_status END
     WHERE user_id = p_user_id;
    COMMIT;
  END register_failed_login;

  -- Autonomous, like register_failed_login: a login never leaves a row lock in the
  -- caller's transaction (otherwise a later failed login of the same user in the
  -- same session would wait on its own parent -> ORA-00060).
  PROCEDURE register_successful_login(p_user_id IN NUMBER) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    UPDATE users SET failed_logins = 0, last_login_at = SYSDATE WHERE user_id = p_user_id;
    util_pkg.audit('LOGIN', 'USERS', p_user_id, NULL, 'roles=' || user_roles_csv(p_user_id));
    COMMIT;
  END register_successful_login;

  PROCEDURE ensure_customer(p_user_id IN NUMBER, p_full_name IN VARCHAR2, p_district_id IN NUMBER) IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v FROM customers WHERE user_id = p_user_id;
    IF v = 0 THEN
      INSERT INTO customers (user_id, full_name, district_id)
      VALUES (p_user_id, p_full_name, NVL(p_district_id, 1));
    END IF;
  END ensure_customer;

  FUNCTION create_user_internal(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                                p_email IN VARCHAR2, p_phone IN VARCHAR2, p_role_code IN VARCHAR2,
                                p_district_id IN NUMBER, p_assigned_by IN NUMBER) RETURN NUMBER IS
    v_salt VARCHAR2(32) := DBMS_RANDOM.STRING('X', 32);
    v_id   NUMBER;
    v_role NUMBER;
    v_hash VARCHAR2(64);
  BEGIN
    check_password_strength(p_password);
    v_role := role_id_of(p_role_code);           -- private functions cannot be called inside SQL
    v_hash := hash_password(v_salt, p_password);
    INSERT INTO users (username, password_salt, password_hash, full_name, email, phone)
    VALUES (LOWER(TRIM(p_username)), v_salt, v_hash,
            TRIM(p_full_name), LOWER(TRIM(p_email)), p_phone)
    RETURNING user_id INTO v_id;
    INSERT INTO user_roles (user_id, role_id, assigned_by)
    VALUES (v_id, v_role, p_assigned_by);
    IF UPPER(p_role_code) = 'CONSUMER' THEN
      ensure_customer(v_id, p_full_name, p_district_id);
    END IF;
    RETURN v_id;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20004, 'Username or e-mail already exists');
  END create_user_internal;

  -- ------------------------------------------------------------- queries
  FUNCTION user_roles_csv(p_user_id IN NUMBER) RETURN VARCHAR2 IS
    v VARCHAR2(400);
  BEGIN
    SELECT LISTAGG(r.role_code, ',') WITHIN GROUP (ORDER BY r.role_id)
      INTO v
      FROM user_roles ur JOIN roles r ON r.role_id = ur.role_id
     WHERE ur.user_id = p_user_id;
    RETURN v;
  END user_roles_csv;

  FUNCTION has_role(p_user_id IN NUMBER, p_role_code IN VARCHAR2) RETURN BOOLEAN IS
    v NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v
      FROM user_roles ur JOIN roles r ON r.role_id = ur.role_id
     WHERE ur.user_id = p_user_id AND r.role_code = UPPER(p_role_code);
    RETURN v > 0;
  END has_role;

  FUNCTION is_active(p_user_id IN NUMBER) RETURN BOOLEAN IS
    v users.account_status%TYPE;
  BEGIN
    SELECT account_status INTO v FROM users WHERE user_id = p_user_id;
    RETURN v = 'ACTIVE';
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN FALSE;
  END is_active;

  -- ------------------------------------------------------- authentication
  FUNCTION login(p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN NUMBER IS
    r users%ROWTYPE;
  BEGIN
    BEGIN
      SELECT * INTO r FROM users WHERE username = LOWER(TRIM(p_username));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        util_pkg.audit_denied('LOGIN', 'USERS', p_username, 'Unknown username');
        RAISE_APPLICATION_ERROR(-20001, 'Invalid username or password');
    END;
    ctx_pkg.set_app_user(r.user_id);
    IF r.account_status <> 'ACTIVE' THEN
      util_pkg.audit_denied('LOGIN', 'USERS', r.user_id, 'Inactive account');
      ctx_pkg.clear_app_user;
      RAISE_APPLICATION_ERROR(-20001, 'Account is INACTIVE - contact the administrator');
    END IF;
    IF hash_password(r.password_salt, p_password) <> r.password_hash THEN
      register_failed_login(r.user_id);
      util_pkg.audit_denied('LOGIN', 'USERS', r.user_id, 'Wrong password');
      ctx_pkg.clear_app_user;
      RAISE_APPLICATION_ERROR(-20001, 'Invalid username or password');
    END IF;
    register_successful_login(r.user_id);
    RETURN r.user_id;
  END login;

  -- ------------------------------------------------------- authorisation
  PROCEDURE require(p_actor_id IN NUMBER, p_roles IN VARCHAR2, p_action IN VARCHAR2) IS
    v_status users.account_status%TYPE;
    v_ok     NUMBER;
  BEGIN
    IF p_actor_id IS NULL THEN
      util_pkg.audit_denied(p_action, 'SESSION', NULL, 'No logged-in user');
      RAISE_APPLICATION_ERROR(-20001, 'You must be logged in to ' || p_action);
    END IF;
    ctx_pkg.set_app_user(p_actor_id);
    BEGIN
      SELECT account_status INTO v_status FROM users WHERE user_id = p_actor_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        util_pkg.audit_denied(p_action, 'USERS', p_actor_id, 'Unknown user');
        RAISE_APPLICATION_ERROR(-20001, 'Unknown user ' || p_actor_id);
    END;
    IF v_status <> 'ACTIVE' THEN
      util_pkg.audit_denied(p_action, 'USERS', p_actor_id, 'Inactive account');
      RAISE_APPLICATION_ERROR(-20001, 'Account is INACTIVE and cannot perform ' || p_action);
    END IF;
    SELECT COUNT(*) INTO v_ok
      FROM user_roles ur JOIN roles r ON r.role_id = ur.role_id
     WHERE ur.user_id = p_actor_id
       AND INSTR(',' || REPLACE(UPPER(p_roles), ' ') || ',', ',' || r.role_code || ',') > 0;
    IF v_ok = 0 THEN
      util_pkg.audit_denied(p_action, 'USER_ROLES', p_actor_id,
                            'Requires one of: ' || p_roles || '; has: ' || NVL(user_roles_csv(p_actor_id), 'none'));
      RAISE_APPLICATION_ERROR(-20002, 'Permission denied: ' || p_action || ' requires role ' || p_roles);
    END IF;
  END require;

  -- --------------------------------------------------------- registration
  FUNCTION register_user(p_username IN VARCHAR2, p_password IN VARCHAR2, p_full_name IN VARCHAR2,
                         p_email IN VARCHAR2, p_phone IN VARCHAR2, p_role_code IN VARCHAR2,
                         p_district_id IN NUMBER DEFAULT 1) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    IF UPPER(p_role_code) NOT IN ('CONSUMER','SELLER') THEN
      util_pkg.audit_denied('REGISTER', 'USERS', p_username, 'Self-registration as ' || p_role_code);
      RAISE_APPLICATION_ERROR(-20002, 'Only CONSUMER or SELLER accounts can self-register');
    END IF;
    v_id := create_user_internal(p_username, p_password, p_full_name, p_email, p_phone,
                                 p_role_code, p_district_id, NULL);
    ctx_pkg.set_app_user(v_id);
    util_pkg.audit('REGISTER', 'USERS', v_id, NULL, 'role=' || UPPER(p_role_code));
    RETURN v_id;
  END register_user;

  FUNCTION admin_create_user(p_actor_id IN NUMBER, p_username IN VARCHAR2, p_password IN VARCHAR2,
                             p_full_name IN VARCHAR2, p_email IN VARCHAR2, p_phone IN VARCHAR2,
                             p_role_code IN VARCHAR2, p_district_id IN NUMBER DEFAULT 1) RETURN NUMBER IS
  BEGIN
    require(p_actor_id, 'ADMIN', 'CREATE_USER');
    RETURN create_user_internal(p_username, p_password, p_full_name, p_email, p_phone,
                                p_role_code, p_district_id, p_actor_id);
  END admin_create_user;

  PROCEDURE assign_role(p_actor_id IN NUMBER, p_user_id IN NUMBER, p_role_code IN VARCHAR2) IS
    v_name users.full_name%TYPE;
    v_role NUMBER;
  BEGIN
    require(p_actor_id, 'ADMIN', 'ASSIGN_ROLE');
    v_role := role_id_of(p_role_code);
    SELECT full_name INTO v_name FROM users WHERE user_id = p_user_id;
    INSERT INTO user_roles (user_id, role_id, assigned_by)
    VALUES (p_user_id, v_role, p_actor_id);
    IF UPPER(p_role_code) = 'CONSUMER' THEN
      ensure_customer(p_user_id, v_name, 1);
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RAISE_APPLICATION_ERROR(-20003, 'User ' || p_user_id || ' not found');
    WHEN DUP_VAL_ON_INDEX THEN RAISE_APPLICATION_ERROR(-20004, 'User already has role ' || p_role_code);
  END assign_role;

  PROCEDURE revoke_role(p_actor_id IN NUMBER, p_user_id IN NUMBER, p_role_code IN VARCHAR2) IS
    v_admins NUMBER;
    v_role   NUMBER;
  BEGIN
    require(p_actor_id, 'ADMIN', 'REVOKE_ROLE');
    v_role := role_id_of(p_role_code);
    IF UPPER(p_role_code) = 'ADMIN' THEN
      SELECT COUNT(*) INTO v_admins
        FROM user_roles ur JOIN users u ON u.user_id = ur.user_id
       WHERE ur.role_id = v_role AND u.account_status = 'ACTIVE';
      IF v_admins <= 1 THEN
        RAISE_APPLICATION_ERROR(-20004, 'Cannot remove the last active administrator');
      END IF;
    END IF;
    DELETE FROM user_roles WHERE user_id = p_user_id AND role_id = v_role;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'User does not have role ' || p_role_code);
    END IF;
  END revoke_role;

  PROCEDURE set_account_status(p_actor_id IN NUMBER, p_user_id IN NUMBER, p_status IN VARCHAR2) IS
  BEGIN
    require(p_actor_id, 'ADMIN', 'SET_ACCOUNT_STATUS');
    IF p_user_id = p_actor_id AND UPPER(p_status) = 'INACTIVE' THEN
      RAISE_APPLICATION_ERROR(-20004, 'Administrators cannot deactivate their own account');
    END IF;
    UPDATE users
       SET account_status = UPPER(p_status),
           failed_logins  = CASE WHEN UPPER(p_status) = 'ACTIVE' THEN 0 ELSE failed_logins END
     WHERE user_id = p_user_id;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'User ' || p_user_id || ' not found');
    END IF;
    -- Seller accounts: account status influences the ability to sell
    FOR s IN (SELECT seller_id FROM sellers WHERE user_id = p_user_id) LOOP
      seller_pkg.sync_seller(s.seller_id);
    END LOOP;
  END set_account_status;

  PROCEDURE set_config(p_actor_id IN NUMBER, p_key IN VARCHAR2, p_value IN NUMBER) IS
  BEGIN
    require(p_actor_id, 'ADMIN', 'SET_CONFIG');
    UPDATE system_config
       SET config_value = p_value, updated_by = p_actor_id, updated_at = SYSDATE
     WHERE config_key = UPPER(p_key);
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20003, 'Unknown configuration key ' || p_key);
    END IF;
  EXCEPTION
    WHEN OTHERS THEN
      IF SQLCODE = -2290 THEN   -- check constraint ck_system_config_range
        RAISE_APPLICATION_ERROR(-20004, 'Value ' || p_value || ' is outside the allowed range for ' || p_key);
      END IF;
      RAISE;
  END set_config;

  PROCEDURE bootstrap_admin(p_username IN VARCHAR2, p_password IN VARCHAR2,
                            p_full_name IN VARCHAR2, p_email IN VARCHAR2) IS
    v_cnt  NUMBER;
    v_id   NUMBER;
    v_role NUMBER := role_id_of('ADMIN');
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM user_roles WHERE role_id = v_role;
    IF v_cnt > 0 THEN
      RAISE_APPLICATION_ERROR(-20002, 'An administrator already exists; use admin_create_user');
    END IF;
    v_id := create_user_internal(p_username, p_password, p_full_name, p_email, NULL, 'ADMIN', NULL, NULL);
    ctx_pkg.set_app_user(v_id);
    util_pkg.audit('BOOTSTRAP_ADMIN', 'USERS', v_id, NULL, p_username);
  END bootstrap_admin;
END security_pkg;
/

PROMPT 11_body_core.sql completed

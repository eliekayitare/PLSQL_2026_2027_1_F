-- Step 2 parts B+C+D in one run, as the owner account (EKDEV). Run 20_dba_roles_accounts.sql as SYSTEM FIRST (the roles must exist before the grants).

-- ===== 21_app_user.sql =====
-- STEP 2 / part B. Run as the owner account (EKDEV) on XEPDB1. Safe to run again.
-- app_user: who can act. 'guest' is the shared identity of every visitor (visitors need no login); admins are listed by name and recorded.
SET DEFINE OFF
BEGIN EXECUTE IMMEDIATE 'DROP TABLE app_user CASCADE CONSTRAINTS PURGE'; EXCEPTION WHEN OTHERS THEN IF SQLCODE != -942 THEN RAISE; END IF; END;
/
CREATE TABLE app_user (
  user_id NUMBER(10) GENERATED ALWAYS AS IDENTITY,
  user_name VARCHAR2(60 CHAR) NOT NULL,
  display_name VARCHAR2(100 CHAR) NOT NULL,
  user_role VARCHAR2(10 CHAR) NOT NULL,
  status VARCHAR2(10 CHAR) DEFAULT 'ACTIVE' NOT NULL,
  created_at TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
  CONSTRAINT pk_app_user PRIMARY KEY (user_id),
  CONSTRAINT uq_app_user_name UNIQUE (user_name),
  CONSTRAINT ck_app_user_role CHECK (user_role IN ('GUEST','ADMIN')),
  CONSTRAINT ck_app_user_status CHECK (status IN ('ACTIVE','DISABLED'))
);
COMMENT ON TABLE app_user IS 'People who can act in the advisor. One shared GUEST row stands for every visitor. ADMIN rows are named, recorded people.';
COMMENT ON COLUMN app_user.status IS 'A DISABLED user cannot log in as admin.';
INSERT INTO app_user (user_name, display_name, user_role) VALUES ('guest', 'Anonymous visitor', 'GUEST');
INSERT INTO app_user (user_name, display_name, user_role) VALUES ('admin', 'Main administrator', 'ADMIN');
-- two new friendly errors
DELETE FROM app_error WHERE error_code IN ('E014','E015');
INSERT INTO app_error (error_code, error_name, severity, user_message, hint) VALUES ('E014', 'NOT_AUTHORISED', 'USER', 'You are not allowed to do that.', 'This action is for administrators.');
INSERT INTO app_error (error_code, error_name, severity, user_message, hint) VALUES ('E015', 'INVALID_ROLE', 'SYSTEM', 'The session role is not valid.', 'Please start a new session.');
COMMIT;
SELECT user_id, user_name, user_role, status FROM app_user ORDER BY user_id;

-- ===== 22_pkg_session.sql =====
-- STEP 2 / part C. Run as the owner account (EKDEV) (after 21_app_user.sql and pkg_errors). Run Script (F5).
-- The session context ADVISOR_CTX can only be written by PKG_SESSION, so nobody can fake who they are.
-- The website calls start_guest or login_admin at the start of each request; triggers and procedures later read get_actor / is_admin.
-- These functions set the context, so call them from a PL/SQL block (not inside a SELECT).
CREATE OR REPLACE CONTEXT advisor_ctx USING pkg_session;

CREATE OR REPLACE PACKAGE pkg_session AS
  FUNCTION start_guest(p_session_id IN VARCHAR2 DEFAULT NULL) RETURN CLOB;
  FUNCTION login_admin(p_admin_name IN VARCHAR2) RETURN CLOB;
  PROCEDURE end_session;
  FUNCTION whoami RETURN CLOB;
  FUNCTION get_role RETURN VARCHAR2;
  FUNCTION get_user_id RETURN NUMBER;
  FUNCTION get_actor RETURN VARCHAR2;
  FUNCTION is_admin RETURN BOOLEAN;
  PROCEDURE require_admin;
END pkg_session;
/
CREATE OR REPLACE PACKAGE BODY pkg_session AS
  c_ctx CONSTANT VARCHAR2(30) := 'ADVISOR_CTX';

  PROCEDURE set_ctx(p_role IN VARCHAR2, p_user_id IN NUMBER, p_user_name IN VARCHAR2, p_session IN VARCHAR2) IS
  BEGIN
    DBMS_SESSION.SET_CONTEXT(c_ctx, 'ROLE', p_role);
    DBMS_SESSION.SET_CONTEXT(c_ctx, 'USER_ID', TO_CHAR(p_user_id));
    DBMS_SESSION.SET_CONTEXT(c_ctx, 'USER_NAME', p_user_name);
    DBMS_SESSION.SET_CONTEXT(c_ctx, 'SESSION_ID', p_session);
  END set_ctx;

  FUNCTION get_role RETURN VARCHAR2 IS
  BEGIN
    RETURN NVL(SYS_CONTEXT(c_ctx, 'ROLE'), 'GUEST');
  END get_role;

  FUNCTION get_user_id RETURN NUMBER IS
  BEGIN
    RETURN TO_NUMBER(SYS_CONTEXT(c_ctx, 'USER_ID'));
  END get_user_id;

  FUNCTION get_actor RETURN VARCHAR2 IS
  BEGIN
    IF get_role = 'ADMIN' THEN
      RETURN 'ADMIN:' || SYS_CONTEXT(c_ctx, 'USER_NAME');
    END IF;
    RETURN 'GUEST:' || NVL(SYS_CONTEXT(c_ctx, 'SESSION_ID'), 'anonymous');
  END get_actor;

  FUNCTION is_admin RETURN BOOLEAN IS
  BEGIN
    -- checked again at every call: the role in the context AND an account that may act as admin (OUTAGE_ADMIN, or the owner account for testing)
    RETURN get_role = 'ADMIN' AND SYS_CONTEXT('USERENV', 'SESSION_USER') IN ('OUTAGE_ADMIN', SYS_CONTEXT('USERENV', 'CURRENT_USER'));
  END is_admin;

  PROCEDURE require_admin IS
  BEGIN
    IF NOT is_admin THEN pkg_errors.raise_app('E014'); END IF;
  END require_admin;

  PROCEDURE end_session IS
  BEGIN
    DBMS_SESSION.CLEAR_ALL_CONTEXT(c_ctx);
  END end_session;

  FUNCTION who_json RETURN JSON_OBJECT_T IS
    j JSON_OBJECT_T := JSON_OBJECT_T();
  BEGIN
    j.put('status', 'OK');
    j.put('role', get_role);
    j.put('actor', get_actor);
    IF get_user_id IS NOT NULL THEN j.put('user_id', get_user_id); END IF;
    RETURN j;
  END who_json;

  FUNCTION start_guest(p_session_id IN VARCHAR2 DEFAULT NULL) RETURN CLOB IS
    v_sid VARCHAR2(64) := SUBSTR(p_session_id, 1, 64);
    v_uid NUMBER;
    v_msg VARCHAR2(4000); v_err JSON_OBJECT_T; v_who JSON_OBJECT_T;
  BEGIN
    IF v_sid IS NULL OR NOT REGEXP_LIKE(v_sid, '^[A-Za-z0-9_-]+$') THEN v_sid := 'anonymous'; END IF;
    BEGIN
      SELECT user_id INTO v_uid FROM app_user WHERE user_name = 'guest' AND user_role = 'GUEST';
    EXCEPTION WHEN NO_DATA_FOUND THEN v_uid := NULL;
    END;
    set_ctx('GUEST', v_uid, 'guest', v_sid);
    v_who := who_json;
    RETURN v_who.to_clob;
  EXCEPTION WHEN OTHERS THEN
    v_msg := SQLERRM;
    v_err := pkg_errors.error_result('E011', NULL);
    RETURN v_err.to_clob;
  END start_guest;

  FUNCTION login_admin(p_admin_name IN VARCHAR2) RETURN CLOB IS
    v_uid NUMBER; v_name app_user.user_name%TYPE;
    v_msg VARCHAR2(4000); v_err JSON_OBJECT_T; v_who JSON_OBJECT_T;
  BEGIN
    IF SYS_CONTEXT('USERENV', 'SESSION_USER') NOT IN ('OUTAGE_ADMIN', SYS_CONTEXT('USERENV', 'CURRENT_USER')) THEN
      pkg_errors.raise_app('E014');
    END IF;
    BEGIN
      SELECT user_id, user_name INTO v_uid, v_name
        FROM app_user
       WHERE LOWER(user_name) = LOWER(TRIM(p_admin_name)) AND user_role = 'ADMIN' AND status = 'ACTIVE';
    EXCEPTION WHEN NO_DATA_FOUND THEN pkg_errors.raise_app('E014');
    END;
    set_ctx('ADMIN', v_uid, v_name, NULL);
    v_who := who_json;
    RETURN v_who.to_clob;
  EXCEPTION
    WHEN pkg_errors.e_app THEN
      v_msg := SQLERRM;
      end_session;                                   -- a failed login never keeps an old admin session
      v_err := pkg_errors.error_result(pkg_errors.code_of(v_msg), NULL);
      RETURN v_err.to_clob;
    WHEN OTHERS THEN
      v_msg := SQLERRM;
      end_session;
      v_err := pkg_errors.error_result('E011', NULL);
      RETURN v_err.to_clob;
  END login_admin;

  FUNCTION whoami RETURN CLOB IS
    v_who JSON_OBJECT_T := who_json;
  BEGIN
    RETURN v_who.to_clob;
  END whoami;
END pkg_session;
/
SHOW ERRORS

-- ===== 23_grants.sql =====
-- STEP 2 / part D. Run as the owner account (EKDEV) AFTER 20_dba_roles_accounts.sql (roles must exist) and after the packages exist.
-- Guests (and admins) may run only these packages. Nobody gets table privileges: data is reached only through packages (definer rights).
GRANT EXECUTE ON pkg_session TO role_advisor_guest;
GRANT EXECUTE ON pkg_advisor TO role_advisor_guest;
-- admin-only packages (pkg_admin, pkg_contrib review) will be granted to role_advisor_admin in the next steps
SELECT grantee, table_name, privilege FROM user_tab_privs_made WHERE grantee LIKE 'ROLE_ADVISOR%' ORDER BY 1, 2;
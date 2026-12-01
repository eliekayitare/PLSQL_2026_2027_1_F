/* =====================================================================
   File    : 22_web_pkg.sql              Run as: LFS_OWNER   (a few seconds)
   Purpose : Step 9 - the read functions the website needs that no other
             package gives. Each one checks the user's permission first,
             exactly like the other packages (sec_pkg.authorize).

     my_actions      what this user may do  -> builds the website menu
     list_audit      history: who did what and when          (AUDIT_VIEW)
     list_parameters the business rules and their limits     (PARAM_UPDATE)
     list_users      the application users                   (USER_MANAGE)
     raw_sample      original rows BEFORE cleaning           (DATA_LOAD)

   The website (LFS_APP) can only EXECUTE packages, never read tables.
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED

CREATE OR REPLACE PACKAGE web_pkg AS
  FUNCTION my_actions      (p_user IN VARCHAR2) RETURN SYS_REFCURSOR;
  FUNCTION list_audit      (p_user IN VARCHAR2, p_rows IN NUMBER DEFAULT 200) RETURN SYS_REFCURSOR;
  FUNCTION list_parameters (p_user IN VARCHAR2) RETURN SYS_REFCURSOR;
  FUNCTION list_users      (p_user IN VARCHAR2) RETURN SYS_REFCURSOR;
  FUNCTION raw_sample      (p_user IN VARCHAR2, p_year IN NUMBER, p_rows IN NUMBER DEFAULT 20) RETURN SYS_REFCURSOR;
END web_pkg;
/

CREATE OR REPLACE PACKAGE BODY web_pkg AS

  FUNCTION my_actions (p_user IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    OPEN v_cur FOR
      SELECT rp.action_code
      FROM   role_permission rp JOIN app_user u ON u.role_code = rp.role_code
      WHERE  u.username = LOWER(p_user) AND u.is_active = 'Y'
      ORDER  BY rp.action_code;
    RETURN v_cur;
  END my_actions;

  FUNCTION list_audit (p_user IN VARCHAR2, p_rows IN NUMBER DEFAULT 200) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    sec_pkg.authorize(p_user, 'AUDIT_VIEW');
    OPEN v_cur FOR
      SELECT audit_id, event_time, app_username, event_type, table_name, record_key,
             old_value, new_value, details
      FROM   audit_log
      ORDER  BY audit_id DESC
      FETCH  FIRST p_rows ROWS ONLY;
    RETURN v_cur;
  END list_audit;

  FUNCTION list_parameters (p_user IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    sec_pkg.authorize(p_user, 'PARAM_UPDATE');
    OPEN v_cur FOR
      SELECT param_code, num_value, min_allowed, max_allowed, description, updated_by, updated_at
      FROM   system_parameter
      ORDER  BY param_code;
    RETURN v_cur;
  END list_parameters;

  FUNCTION list_users (p_user IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    sec_pkg.authorize(p_user, 'USER_MANAGE');
    OPEN v_cur FOR   -- never the password hash
      SELECT username, full_name, email, role_code, is_active, failed_logins, last_login_at
      FROM   app_user
      ORDER  BY role_code, username;
    RETURN v_cur;
  END list_users;

  FUNCTION raw_sample (p_user IN VARCHAR2, p_year IN NUMBER, p_rows IN NUMBER DEFAULT 20) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    sec_pkg.authorize(p_user, 'DATA_LOAD');
    OPEN v_cur FOR   -- the staging table keeps every value as the original text
      SELECT s.source_row_id, s.province_raw, s.district_raw, s.area_raw, s.sex_raw, s.age_raw,
             s.attained_raw, s.status_raw, s.weight_raw, s.cash_raw, s.sector_raw
      FROM   stg_lfs_raw s
      WHERE  s.survey_year = p_year
      ORDER  BY s.stg_id
      FETCH  FIRST p_rows ROWS ONLY;
    RETURN v_cur;
  END raw_sample;

END web_pkg;
/
SHOW ERRORS PACKAGE BODY web_pkg

GRANT EXECUTE ON web_pkg TO lfs_app;

-- Check: VALID, and what the website account may execute
SELECT object_name, object_type, status FROM user_objects WHERE object_name = 'WEB_PKG';

SELECT table_name AS package_name, privilege
FROM   user_tab_privs_made
WHERE  grantee = 'LFS_APP'
ORDER  BY table_name;

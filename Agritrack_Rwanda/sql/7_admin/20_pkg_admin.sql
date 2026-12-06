/* =====================================================================
   AgriTrack Rwanda - 20_pkg_admin.sql
   Package PKG_ADMIN: what the "History" and "Users" pages read.
     - history: who did what, with which role, and when (requirement 9)
       with filters (user, action, table, number of days)
     - users:   the accounts, their role, district, active flag, last login
   Changes to users go through PKG_SECURITY (create_user, set_active,
   change_password), which already checks that the caller is ADMIN.
   Run as: AGRITRACK on XEPDB1  (F5) - after 12 and 15
   ===================================================================== */

CREATE OR REPLACE PACKAGE pkg_admin AS

  -- the history, newest first (at most 200 rows)
  -- any filter left NULL means "all"
  FUNCTION history (p_username IN VARCHAR2 DEFAULT NULL,
                    p_action   IN VARCHAR2 DEFAULT NULL,
                    p_table    IN VARCHAR2 DEFAULT NULL,
                    p_days     IN NUMBER   DEFAULT 7) RETURN SYS_REFCURSOR;

  -- how many actions per user and action, for the same period
  FUNCTION history_summary (p_days IN NUMBER DEFAULT 7) RETURN SYS_REFCURSOR;

  -- usernames for the filter drop-down (SUPERVISOR, ADMIN)
  FUNCTION usernames RETURN SYS_REFCURSOR;

  -- all accounts with role, district, active flag and last login (ADMIN)
  FUNCTION user_list RETURN SYS_REFCURSOR;

  -- roles and districts for the "new user" form (ADMIN)
  FUNCTION role_list RETURN SYS_REFCURSOR;

END pkg_admin;
/

CREATE OR REPLACE PACKAGE BODY pkg_admin AS

  -- ------------------------------------------------------------------
  FUNCTION history (p_username IN VARCHAR2 DEFAULT NULL,
                    p_action   IN VARCHAR2 DEFAULT NULL,
                    p_table    IN VARCHAR2 DEFAULT NULL,
                    p_days     IN NUMBER   DEFAULT 7) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role('ADMIN,SUPERVISOR', 'see the history');
    OPEN c FOR
      SELECT a.audit_id,
             TO_CHAR(a.changed_at, 'YYYY-MM-DD HH24:MI:SS') AS changed,
             u.username, a.role_name, a.action, a.table_name, a.record_key,
             a.old_values, a.new_values, a.reason
      FROM   audit_history a
      JOIN   app_user u ON u.user_id = a.user_id
      WHERE  (p_username IS NULL OR u.username   = LOWER(p_username))
      AND    (p_action   IS NULL OR a.action     = UPPER(p_action))
      AND    (p_table    IS NULL OR a.table_name = UPPER(p_table))
      AND    a.changed_at > SYSTIMESTAMP - NUMTODSINTERVAL(NVL(p_days, 7), 'DAY')
      ORDER  BY a.audit_id DESC
      FETCH  FIRST 200 ROWS ONLY;
    RETURN c;
  END history;

  -- ------------------------------------------------------------------
  FUNCTION history_summary (p_days IN NUMBER DEFAULT 7) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role('ADMIN,SUPERVISOR', 'see the history');
    OPEN c FOR
      SELECT u.username, MAX(a.role_name) AS role_name,
             SUM(CASE WHEN a.action IN ('INSERT','UPDATE','DELETE') THEN 1 ELSE 0 END) AS changes,
             SUM(CASE WHEN a.action = 'LOGIN'  THEN 1 ELSE 0 END) AS logins,
             SUM(CASE WHEN a.action = 'DENIED' THEN 1 ELSE 0 END) AS refused,
             TO_CHAR(MAX(a.changed_at), 'YYYY-MM-DD HH24:MI') AS last_seen
      FROM   audit_history a
      JOIN   app_user u ON u.user_id = a.user_id
      WHERE  a.changed_at > SYSTIMESTAMP - NUMTODSINTERVAL(NVL(p_days, 7), 'DAY')
      GROUP  BY u.username
      ORDER  BY changes DESC, logins DESC;
    RETURN c;
  END history_summary;

  -- ------------------------------------------------------------------
  FUNCTION usernames RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role('ADMIN,SUPERVISOR', 'see the history');
    OPEN c FOR SELECT username FROM app_user ORDER BY username;
    RETURN c;
  END usernames;

  -- ------------------------------------------------------------------
  FUNCTION user_list RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role('ADMIN', 'manage users');
    OPEN c FOR
      SELECT u.user_id, u.username, u.full_name, u.is_active,
             (SELECT LISTAGG(r.role_name, ', ') WITHIN GROUP (ORDER BY r.role_id)
              FROM   user_role ur JOIN app_role r ON r.role_id = ur.role_id
              WHERE  ur.user_id = u.user_id)                       AS roles,
             d.district_name,
             (SELECT TO_CHAR(MAX(a.changed_at), 'YYYY-MM-DD HH24:MI')
              FROM   audit_history a
              WHERE  a.user_id = u.user_id AND a.action = 'LOGIN') AS last_login
      FROM   app_user u
      LEFT   JOIN district d ON d.district_id = u.district_id
      ORDER  BY u.user_id;
    RETURN c;
  END user_list;

  -- ------------------------------------------------------------------
  FUNCTION role_list RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role('ADMIN', 'manage users');
    OPEN c FOR SELECT role_name, description FROM app_role ORDER BY role_id;
    RETURN c;
  END role_list;

END pkg_admin;
/

SHOW ERRORS PACKAGE BODY pkg_admin

GRANT EXECUTE ON pkg_admin TO agritrack_web;

-- ---------------------------------------------------------------------
-- Quick look: the last 5 things that happened
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  c SYS_REFCURSOR;
  v_id NUMBER; v_at VARCHAR2(20); v_user VARCHAR2(30); v_role VARCHAR2(20); v_act VARCHAR2(10);
  v_tab VARCHAR2(30); v_key VARCHAR2(100); v_old VARCHAR2(4000); v_new VARCHAR2(4000); v_why VARCHAR2(400);
  n PLS_INTEGER := 0;
BEGIN
  pkg_security.login('patrick', 'Admin#2026');
  c := pkg_admin.history(p_days => 30);
  LOOP
    FETCH c INTO v_id, v_at, v_user, v_role, v_act, v_tab, v_key, v_old, v_new, v_why;
    EXIT WHEN c%NOTFOUND OR n = 5;
    n := n + 1;
    DBMS_OUTPUT.PUT_LINE(v_at || '  ' || RPAD(v_user, 10) || RPAD(NVL(v_role, '-'), 12) ||
                         RPAD(v_act, 8) || v_tab || ' ' || v_key);
  END LOOP;
  CLOSE c;
  pkg_security.logout;
END;
/
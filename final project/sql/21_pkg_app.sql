-- 21_pkg_app.sql| Functions the website calls. Every one checks role and account.
CREATE OR REPLACE PACKAGE pkg_app AS
  FUNCTION  list_users RETURN SYS_REFCURSOR;
  FUNCTION  login(p_username IN VARCHAR2) RETURN VARCHAR2;
  FUNCTION  open_alerts(p_username IN VARCHAR2, p_limit IN NUMBER DEFAULT 50) RETURN SYS_REFCURSOR;
  FUNCTION  notifications(p_username IN VARCHAR2, p_limit IN NUMBER DEFAULT 10) RETURN SYS_REFCURSOR;
  FUNCTION  report(p_username IN VARCHAR2, p_report IN VARCHAR2) RETURN SYS_REFCURSOR;
  FUNCTION  users_list(p_admin IN VARCHAR2) RETURN SYS_REFCURSOR;
  PROCEDURE add_user(p_admin IN VARCHAR2, p_username IN VARCHAR2,
                     p_full_name IN VARCHAR2, p_role_name IN VARCHAR2);
  PROCEDURE set_user_active(p_admin IN VARCHAR2, p_target IN VARCHAR2, p_active IN VARCHAR2);
  PROCEDURE run_area_mapping(p_admin IN VARCHAR2);
END pkg_app;
/
CREATE OR REPLACE PACKAGE BODY pkg_app AS

  -- list_users: names for the login list. No role check: it is needed before anyone has signed in.
  FUNCTION list_users RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    OPEN c FOR SELECT u.username, r.role_name, u.is_active
                 FROM app_users u JOIN roles r ON r.role_id = u.role_id
                ORDER BY u.username;
    RETURN c;
  END list_users;

  -- login: returns the role of an ACTIVE user; raises -20001 or -20002 otherwise.
  FUNCTION login(p_username IN VARCHAR2) RETURN VARCHAR2 IS
  BEGIN
    RETURN pkg_security.get_role(p_username);
  END login;

  -- open_alerts: Ranger/Officer or Data Admin. Unresolved alerts, newest sighting first.
  FUNCTION open_alerts(p_username IN VARCHAR2, p_limit IN NUMBER DEFAULT 50) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(p_username, pkg_security.c_ranger, pkg_security.c_admin);
    OPEN c FOR SELECT alert_id, scientific_name AS species, category_code AS category,
                      event_date AS sighting_date, province
                 FROM v_q5_open_alerts
                ORDER BY event_date DESC, alert_id
                FETCH FIRST p_limit ROWS ONLY;
    RETURN c;
  END open_alerts;

  -- notifications: any ACTIVE user sees their own latest notifications.
  FUNCTION notifications(p_username IN VARCHAR2, p_limit IN NUMBER DEFAULT 10) RETURN SYS_REFCURSOR IS
    c     SYS_REFCURSOR;
    l_role roles.role_name%TYPE;
    l_uid  app_users.user_id%TYPE;
  BEGIN
    l_role := pkg_security.get_role(p_username);
    SELECT user_id INTO l_uid FROM app_users WHERE username = UPPER(TRIM(p_username));
    OPEN c FOR SELECT message, created_at, is_read
                 FROM notifications WHERE user_id = l_uid
                ORDER BY notification_id DESC FETCH FIRST p_limit ROWS ONLY;
    RETURN c;
  END notifications;

  -- report: any ACTIVE user. Q1..Q5 are the five business questions (read-only views).
  FUNCTION report(p_username IN VARCHAR2, p_report IN VARCHAR2) RETURN SYS_REFCURSOR IS
    c      SYS_REFCURSOR;
    l_role roles.role_name%TYPE;
    l_rep  VARCHAR2(10) := UPPER(TRIM(p_report));
  BEGIN
    l_role := pkg_security.get_role(p_username);
    IF l_rep = 'Q1' THEN
      OPEN c FOR SELECT scientific_name AS species, category_code AS category, sightings
                   FROM v_q1_top_protected_species ORDER BY sightings DESC FETCH FIRST 10 ROWS ONLY;
    ELSIF l_rep = 'Q2' THEN
      OPEN c FOR SELECT province, alerts FROM v_q2_alerts_by_province ORDER BY alerts DESC;
    ELSIF l_rep = 'Q3' THEN
      OPEN c FOR SELECT rule_code, rule_description, rejected_rows
                   FROM v_q3_rejections ORDER BY rejected_rows DESC;
    ELSIF l_rep = 'Q4' THEN
      OPEN c FOR SELECT month_start, sightings FROM v_q4_monthly_sightings
                  ORDER BY month_start DESC FETCH FIRST 24 ROWS ONLY;
    ELSIF l_rep = 'Q5' THEN
      OPEN c FOR SELECT alert_id, scientific_name AS species, category_code AS category,
                        event_date AS sighting_date, province
                   FROM v_q5_open_alerts ORDER BY event_date DESC, alert_id FETCH FIRST 200 ROWS ONLY;
    ELSE
      RAISE_APPLICATION_ERROR(-20170, 'Unknown report ' || p_report || ' (use Q1 to Q5)');
    END IF;
    RETURN c;
  END report;

  -- users_list: Data Admin only.
  FUNCTION users_list(p_admin IN VARCHAR2) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(p_admin, pkg_security.c_admin);
    OPEN c FOR SELECT u.user_id, u.username, u.full_name, r.role_name, u.is_active
                 FROM app_users u JOIN roles r ON r.role_id = u.role_id ORDER BY u.user_id;
    RETURN c;
  END users_list;

  -- add_user: Data Admin only. Checks the name, the role and duplicates.
  PROCEDURE add_user(p_admin IN VARCHAR2, p_username IN VARCHAR2,
                     p_full_name IN VARCHAR2, p_role_name IN VARCHAR2) IS
    l_role_id roles.role_id%TYPE;
    l_name    VARCHAR2(50) := UPPER(TRIM(p_username));
  BEGIN
    pkg_security.require_role(p_admin, pkg_security.c_admin);
    IF l_name IS NULL OR TRIM(p_full_name) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20160, 'Username and full name are required');
    END IF;
    BEGIN
      SELECT role_id INTO l_role_id FROM roles WHERE role_name = UPPER(TRIM(p_role_name));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20161, 'Unknown role ' || p_role_name);
    END;
    INSERT INTO app_users (username, full_name, role_id, is_active)
    VALUES (l_name, TRIM(p_full_name), l_role_id, 'Y');
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || l_name || ' created with role ' || UPPER(TRIM(p_role_name)));
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      ROLLBACK;
      RAISE_APPLICATION_ERROR(-20162, 'User ' || l_name || ' already exists');
    WHEN OTHERS THEN ROLLBACK; RAISE;
  END add_user;

  -- set_user_active: Data Admin only. An admin cannot deactivate their own account.
  PROCEDURE set_user_active(p_admin IN VARCHAR2, p_target IN VARCHAR2, p_active IN VARCHAR2) IS
    l_target VARCHAR2(50) := UPPER(TRIM(p_target));
    l_flag   VARCHAR2(1)  := UPPER(TRIM(p_active));
  BEGIN
    pkg_security.require_role(p_admin, pkg_security.c_admin);
    IF l_flag NOT IN ('Y','N') THEN
      RAISE_APPLICATION_ERROR(-20164, 'Active flag must be Y or N');
    END IF;
    IF l_target = UPPER(TRIM(p_admin)) AND l_flag = 'N' THEN
      RAISE_APPLICATION_ERROR(-20166, 'You cannot deactivate your own account');
    END IF;
    UPDATE app_users SET is_active = l_flag WHERE username = l_target;
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20165, 'User ' || l_target || ' does not exist');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || l_target || ' is now ' || CASE l_flag WHEN 'Y' THEN 'active' ELSE 'inactive' END);
  EXCEPTION WHEN OTHERS THEN ROLLBACK; RAISE;
  END set_user_active;

  -- run_area_mapping: Data Admin only. Re-applies area_aliases to areas.province.
  PROCEDURE run_area_mapping(p_admin IN VARCHAR2) IS
  BEGIN
    pkg_area.apply_mapping(p_admin);
  END run_area_mapping;

END pkg_app;
/
SELECT name, type, line, text FROM user_errors;   -- must be no rows
-- =====================================================================
-- Food Safe Watch - 06_pkg_app.sql
-- Run as FOODSAFE (XEPDB1), AFTER 05_triggers.sql.
--
-- OPTION B INTERFACE: one procedure per user action.
-- The user calls a procedure; the answer is printed with DBMS_OUTPUT.
--
--   Every action:
--     1. checks access FIRST  (pkg_security.require_role - rules 1, 2)
--     2. checks the input     (clear error if wrong)
--     3. does the work        (the triggers from step 5 fire by themselves)
--     4. prints the result
--
--   Who can do what:
--     ALL roles        help, search_restaurants, view_restaurant
--     INSPECTOR, ADMIN record_inspection, add_violation, list_open_alerts,
--                      confirm_alert, close_alert
--     ADMIN            add_user, set_user_active, change_limit
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

-- =====================================================================
-- 1. SPECIFICATION - the menu of actions
-- =====================================================================
CREATE OR REPLACE PACKAGE pkg_app AS

  -- ===== My own errors =====
  e_bad_input  EXCEPTION;                       -- wrong or empty value
  e_not_found  EXCEPTION;                       -- restaurant / alert / user not found
  PRAGMA EXCEPTION_INIT(e_bad_input, -20002);
  PRAGMA EXCEPTION_INIT(e_not_found, -20004);

  -- ===== Start here =====
  PROCEDURE login (p_username IN VARCHAR2);
  PROCEDURE help;

  -- ===== Everyone (PUBLIC, INSPECTOR, ADMIN): view only =====
  PROCEDURE search_restaurants (p_name IN VARCHAR2);
  PROCEDURE view_restaurant    (p_restaurant_id IN NUMBER);

  -- ===== INSPECTOR and ADMIN =====
  PROCEDURE record_inspection (p_restaurant_id IN NUMBER,
                               p_date          IN DATE,
                               p_score         IN NUMBER,
                               p_type          IN VARCHAR2 DEFAULT 'Cycle Inspection / Initial Inspection');
  PROCEDURE add_violation     (p_inspection_id IN NUMBER,
                               p_code          IN VARCHAR2);
  PROCEDURE list_open_alerts  (p_max_rows IN NUMBER DEFAULT 15);
  PROCEDURE confirm_alert     (p_alert_id IN NUMBER);
  PROCEDURE close_alert       (p_alert_id IN NUMBER,
                               p_note     IN VARCHAR2);

  -- ===== ADMIN only =====
  PROCEDURE add_user        (p_username  IN VARCHAR2,
                             p_full_name IN VARCHAR2,
                             p_role      IN VARCHAR2);
  PROCEDURE set_user_active (p_username  IN VARCHAR2,
                             p_active    IN VARCHAR2);   -- 'Y' or 'N'
  PROCEDURE change_limit    (p_limit_name IN VARCHAR2,
                             p_value      IN NUMBER);

END pkg_app;
/

-- =====================================================================
-- 2. BODY
-- =====================================================================
CREATE OR REPLACE PACKAGE BODY pkg_app AS

  -- Print one line (short name, used everywhere below)
  PROCEDURE say (p_text IN VARCHAR2) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_text);
    
  END say;

  -- ===============================================================
  -- START HERE
  -- ===============================================================
  PROCEDURE login (p_username IN VARCHAR2) IS
  BEGIN
    pkg_security.login(p_username);
    say('Type:  EXEC pkg_app.help   to see what you can do.');
  END login;

  PROCEDURE help IS
    v_role  VARCHAR2(40) := NVL(pkg_security.current_role, 'nobody - log in first');
  BEGIN
    say('==================== FOOD SAFE WATCH ====================');
    say(' Logged in as: ' || pkg_security.current_username || ' (' || v_role || ')');
    say('---------------------------------------------------------');
    say(' Everyone:');
    say('   pkg_app.search_restaurants(''pizza'')');
    say('   pkg_app.view_restaurant(41234567)');
    IF pkg_security.current_role IN ('INSPECTOR', 'ADMIN') THEN
      say(' Inspector / Admin:');
      say('   pkg_app.record_inspection(<restaurant_id>, DATE ''2026-11-30'', <score>)');
      say('   pkg_app.add_violation(<inspection_id>, ''04L'')');
      say('   pkg_app.list_open_alerts');
      say('   pkg_app.confirm_alert(<alert_id>)');
      say('   pkg_app.close_alert(<alert_id>, ''<closing note>'')');
    END IF;
    IF pkg_security.current_role = 'ADMIN' THEN
      say(' Admin:');
      say('   pkg_app.add_user(''inspector3'', ''Full Name'', ''INSPECTOR'')');
      say('   pkg_app.set_user_active(''inspector3'', ''N'')');
      say('   pkg_app.change_limit(''GRADE_A_MAX'', 10)');
    END IF;
    say('=========================================================');
  END help;

  -- ===============================================================
  -- EVERYONE: VIEW ONLY
  -- ===============================================================

  -- Find restaurants by part of their name (max 20 shown)
  PROCEDURE search_restaurants (p_name IN VARCHAR2) IS
    v_found  NUMBER := 0;
  BEGIN
    pkg_security.require_role('PUBLIC,INSPECTOR,ADMIN', 'search restaurants');

    IF TRIM(p_name) IS NULL OR LENGTH(TRIM(p_name)) < 3 THEN
      RAISE_APPLICATION_ERROR(-20002, 'Type at least 3 letters of the restaurant name.');
    END IF;

    say(RPAD('ID', 10) || RPAD('NAME', 36) || RPAD('BOROUGH', 15) || 'LATEST GRADE');
    say(RPAD('-', 72, '-'));

    -- cursor FOR loop: each restaurant with its latest grade
    FOR r IN (SELECT r.restaurant_id, r.dba_name, b.borough_name,
                     (SELECT MAX(i.grade) KEEP (DENSE_RANK LAST ORDER BY i.inspection_date)
                      FROM   inspections i
                      WHERE  i.restaurant_id = r.restaurant_id) AS latest_grade
              FROM   restaurants r
              JOIN   boroughs b ON b.borough_id = r.borough_id
              WHERE  r.dba_name LIKE '%' || UPPER(TRIM(p_name)) || '%'
              ORDER  BY r.dba_name
              FETCH FIRST 20 ROWS ONLY)
    LOOP
      v_found := v_found + 1;
      say(RPAD(r.restaurant_id, 10) || RPAD(SUBSTR(r.dba_name, 1, 34), 36)
          || RPAD(r.borough_name, 15) || NVL(r.latest_grade, '-'));
    END LOOP;

    IF v_found = 0 THEN
      say('No restaurant found with "' || p_name || '" in its name.');
    END IF;
  END search_restaurants;

  -- One restaurant: details, latest inspections, latest violations
  PROCEDURE view_restaurant (p_restaurant_id IN NUMBER) IS
    v_name     restaurants.dba_name%TYPE;
    v_borough  boroughs.borough_name%TYPE;
    v_cuisine  cuisines.cuisine_name%TYPE;
    v_street   VARCHAR2(100);
    v_status   restaurants.status%TYPE;
    v_last_id  inspections.inspection_id%TYPE;
  BEGIN
    pkg_security.require_role('PUBLIC,INSPECTOR,ADMIN', 'view restaurants');

    BEGIN
      SELECT r.dba_name, b.borough_name, c.cuisine_name,
             TRIM(r.building || ' ' || r.street), r.status
      INTO   v_name, v_borough, v_cuisine, v_street, v_status
      FROM   restaurants r
      JOIN   boroughs b      ON b.borough_id = r.borough_id
      LEFT   JOIN cuisines c ON c.cuisine_id = r.cuisine_id
      WHERE  r.restaurant_id = p_restaurant_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20004, 'Restaurant ' || p_restaurant_id || ' does not exist.');
    END;

    say('=========================================================');
    say(' ' || v_name || '  (ID ' || p_restaurant_id || ')');
    say(' ' || v_street || ', ' || v_borough || '  |  ' || NVL(v_cuisine, 'cuisine unknown'));
    say(' Status: ' || v_status);
    say('---------------------------------------------------------');
    say(' Last 5 inspections:');

    FOR i IN (SELECT inspection_id, inspection_date, score, grade, critical_count
              FROM   inspections
              WHERE  restaurant_id = p_restaurant_id
              ORDER  BY inspection_date DESC, inspection_id DESC
              FETCH FIRST 5 ROWS ONLY)
    LOOP
      IF v_last_id IS NULL THEN
        v_last_id := i.inspection_id;
      END IF;
      say('   ' || TO_CHAR(i.inspection_date, 'DD-MON-YYYY')
          || '  score ' || LPAD(i.score, 3) || '  grade ' || i.grade
          || '  critical: ' || i.critical_count || '  (inspection ' || i.inspection_id || ')');
    END LOOP;

    IF v_last_id IS NULL THEN
      say('   No inspections yet.');
    ELSE
      say(' Violations in the latest inspection:');
      FOR v IN (SELECT vc.violation_code, vc.category, vc.critical_flag,
                       SUBSTR(vc.description, 1, 70) AS short_desc
                FROM   inspection_violations iv
                JOIN   violation_codes vc ON vc.violation_code = iv.violation_code
                WHERE  iv.inspection_id = v_last_id
                ORDER  BY vc.critical_flag, vc.violation_code)
      LOOP
        say('   ' || RPAD(v.violation_code, 5) || RPAD(v.critical_flag, 14)
            || v.short_desc || '...');
      END LOOP;
    END IF;
    say('=========================================================');
  END view_restaurant;

  -- ===============================================================
  -- INSPECTOR AND ADMIN
  -- ===============================================================

  -- Record a new inspection. The triggers then:
  --   set the grade (rule 4), refuse a future date (rule 3),
  --   create alerts + re-inspection (rule 5), update the fail streak (rule 7)
  PROCEDURE record_inspection (p_restaurant_id IN NUMBER,
                               p_date          IN DATE,
                               p_score         IN NUMBER,
                               p_type          IN VARCHAR2 DEFAULT 'Cycle Inspection / Initial Inspection') IS
    v_type_id  inspection_types.type_id%TYPE;
    v_exists   NUMBER;
    v_new_id   inspections.inspection_id%TYPE;
    v_grade    inspections.grade%TYPE;
  BEGIN
    pkg_security.require_role('INSPECTOR,ADMIN', 'record an inspection');

    IF p_date IS NULL OR p_score IS NULL THEN
      RAISE_APPLICATION_ERROR(-20002, 'Date and score are required.');
    END IF;

    SELECT COUNT(*) INTO v_exists FROM restaurants WHERE restaurant_id = p_restaurant_id;
    IF v_exists = 0 THEN
      RAISE_APPLICATION_ERROR(-20004, 'Restaurant ' || p_restaurant_id || ' does not exist.');
    END IF;

    BEGIN
      SELECT type_id INTO v_type_id FROM inspection_types WHERE type_name = p_type;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20002, 'Unknown inspection type "' || p_type || '".');
    END;

    INSERT INTO inspections (restaurant_id, type_id, inspection_date, score,
                             inspector_id, source)
    VALUES (p_restaurant_id, v_type_id, TRUNC(p_date), p_score,
            pkg_security.current_user_id, 'MANUAL')
    RETURNING inspection_id, grade INTO v_new_id, v_grade;

    COMMIT;

    say('OK: inspection ' || v_new_id || ' saved. Score ' || p_score
        || ' -> grade ' || v_grade || ' (worked out automatically, rule 4).');

    -- show what the triggers did
    FOR a IN (SELECT alert_type, message FROM alerts WHERE inspection_id = v_new_id) LOOP
      say('   ALERT ' || a.alert_type || ': ' || a.message);
    END LOOP;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20002,
        'This restaurant already has an inspection of this type on that date.');
  END record_inspection;

  -- Add one violation to an inspection. Trigger: rule 6 (3+ critical -> alert)
  PROCEDURE add_violation (p_inspection_id IN NUMBER,
                           p_code          IN VARCHAR2) IS
    v_exists  NUMBER;
    v_count   NUMBER;
  BEGIN
    pkg_security.require_role('INSPECTOR,ADMIN', 'add a violation');

    SELECT COUNT(*) INTO v_exists FROM inspections WHERE inspection_id = p_inspection_id;
    IF v_exists = 0 THEN
      RAISE_APPLICATION_ERROR(-20004, 'Inspection ' || p_inspection_id || ' does not exist.');
    END IF;

    SELECT COUNT(*) INTO v_exists FROM violation_codes WHERE violation_code = UPPER(TRIM(p_code));
    IF v_exists = 0 THEN
      RAISE_APPLICATION_ERROR(-20002, 'Unknown violation code "' || p_code || '".');
    END IF;

    INSERT INTO inspection_violations (inspection_id, violation_code)
    VALUES (p_inspection_id, UPPER(TRIM(p_code)));
    COMMIT;

    SELECT critical_count INTO v_count FROM inspections WHERE inspection_id = p_inspection_id;
    say('OK: violation ' || UPPER(TRIM(p_code)) || ' added to inspection ' || p_inspection_id
        || '. Critical violations now: ' || v_count || '.');

    FOR a IN (SELECT message FROM alerts
              WHERE  inspection_id = p_inspection_id AND alert_type = 'CRITICAL_VIOLATION') LOOP
      say('   ALERT CRITICAL_VIOLATION: ' || a.message);
    END LOOP;
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20002,
        'Violation ' || p_code || ' is already recorded for inspection ' || p_inspection_id || '.');
  END add_violation;

  -- Show open alerts, newest first (question 4)
  PROCEDURE list_open_alerts (p_max_rows IN NUMBER DEFAULT 15) IS
    v_total  NUMBER;
  BEGIN
    pkg_security.require_role('INSPECTOR,ADMIN', 'see open alerts');

    SELECT COUNT(*) INTO v_total FROM alerts WHERE status <> 'CLOSED';
    say('Open alerts: ' || v_total || '   (showing the newest ' || p_max_rows || ')');
    say(RPAD('ALERT', 7) || RPAD('TYPE', 20) || RPAD('STATUS', 11) || 'RESTAURANT');
    say(RPAD('-', 72, '-'));

    FOR a IN (SELECT a.alert_id, a.alert_type, a.status, r.dba_name
              FROM   alerts a
              JOIN   restaurants r ON r.restaurant_id = a.restaurant_id
              WHERE  a.status <> 'CLOSED'
              ORDER  BY a.alert_id DESC
              FETCH FIRST p_max_rows ROWS ONLY)
    LOOP
      say(RPAD(a.alert_id, 7) || RPAD(a.alert_type, 20) || RPAD(a.status, 11)
          || SUBSTR(a.dba_name, 1, 34));
    END LOOP;
  END list_open_alerts;

  -- Confirm an alert (the inspector has seen it and agrees)
  PROCEDURE confirm_alert (p_alert_id IN NUMBER) IS
  BEGIN
    pkg_security.require_role('INSPECTOR,ADMIN', 'confirm an alert');

    UPDATE alerts SET status = 'CONFIRMED'
    WHERE  alert_id = p_alert_id AND status = 'OPEN';

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20004, 'No OPEN alert with ID ' || p_alert_id || '.');
    END IF;
    COMMIT;
    say('OK: alert ' || p_alert_id || ' confirmed by ' || pkg_security.current_username || '.');
  END confirm_alert;

  -- Close an alert with a note (rule 8; the trigger also checks it)
  PROCEDURE close_alert (p_alert_id IN NUMBER,
                         p_note     IN VARCHAR2) IS
    v_status  alerts.status%TYPE;
  BEGIN
    pkg_security.require_role('INSPECTOR,ADMIN', 'close an alert');

    BEGIN
      SELECT status INTO v_status FROM alerts WHERE alert_id = p_alert_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20004, 'Alert ' || p_alert_id || ' does not exist.');
    END;

    -- the trigger trg_alerts_close checks the note and fills in who/when
    UPDATE alerts SET status = 'CLOSED', closing_note = TRIM(p_note)
    WHERE  alert_id = p_alert_id;
    COMMIT;

    say('OK: alert ' || p_alert_id || ' closed by ' || pkg_security.current_username
        || '. Note: ' || TRIM(p_note));
  END close_alert;

  -- ===============================================================
  -- ADMIN ONLY
  -- ===============================================================

  PROCEDURE add_user (p_username  IN VARCHAR2,
                      p_full_name IN VARCHAR2,
                      p_role      IN VARCHAR2) IS
    v_role_id  roles.role_id%TYPE;
  BEGIN
    pkg_security.require_role('ADMIN', 'add a user');

    IF TRIM(p_username) IS NULL OR TRIM(p_full_name) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20002, 'Username and full name are required.');
    END IF;

    BEGIN
      SELECT role_id INTO v_role_id FROM roles WHERE role_name = UPPER(TRIM(p_role));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20002,
          'Unknown role "' || p_role || '". Use PUBLIC, INSPECTOR or ADMIN.');
    END;

    INSERT INTO app_users (username, full_name, role_id)
    VALUES (LOWER(TRIM(p_username)), TRIM(p_full_name), v_role_id);
    COMMIT;

    say('OK: user ' || LOWER(TRIM(p_username)) || ' added as ' || UPPER(TRIM(p_role)) || '.');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20002, 'Username "' || p_username || '" is already taken.');
  END add_user;

  PROCEDURE set_user_active (p_username IN VARCHAR2,
                             p_active   IN VARCHAR2) IS
  BEGIN
    pkg_security.require_role('ADMIN', 'activate or deactivate a user');

    IF UPPER(p_active) NOT IN ('Y', 'N') OR p_active IS NULL THEN
      RAISE_APPLICATION_ERROR(-20002, 'Active must be ''Y'' or ''N''.');
    END IF;

    IF LOWER(TRIM(p_username)) = pkg_security.current_username THEN
      RAISE_APPLICATION_ERROR(-20002, 'You cannot deactivate your own account.');
    END IF;

    UPDATE app_users SET is_active = UPPER(p_active)
    WHERE  username = LOWER(TRIM(p_username));

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20004, 'User "' || p_username || '" does not exist.');
    END IF;
    COMMIT;

    say('OK: user ' || LOWER(TRIM(p_username)) || ' is now '
        || CASE UPPER(p_active) WHEN 'Y' THEN 'ACTIVE' ELSE 'INACTIVE' END || '.');
  END set_user_active;

  -- Change a rule limit. The history trigger records who changed it.
  PROCEDURE change_limit (p_limit_name IN VARCHAR2,
                          p_value      IN NUMBER) IS
    v_old    score_limits.limit_value%TYPE;
    v_a_max  score_limits.limit_value%TYPE;
    v_b_max  score_limits.limit_value%TYPE;
  BEGIN
    pkg_security.require_role('ADMIN', 'change a score limit');

    BEGIN
      SELECT limit_value INTO v_old FROM score_limits WHERE limit_name = UPPER(TRIM(p_limit_name));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20004, 'Unknown limit "' || p_limit_name || '".');
    END;

    IF p_value IS NULL OR p_value < 0 THEN
      RAISE_APPLICATION_ERROR(-20002, 'The new value must be 0 or more.');
    END IF;

    -- keep the grade limits in order: A max must stay below B max
    SELECT limit_value INTO v_a_max FROM score_limits WHERE limit_name = 'GRADE_A_MAX';
    SELECT limit_value INTO v_b_max FROM score_limits WHERE limit_name = 'GRADE_B_MAX';
    IF (UPPER(p_limit_name) = 'GRADE_A_MAX' AND p_value >= v_b_max)
       OR (UPPER(p_limit_name) = 'GRADE_B_MAX' AND p_value <= v_a_max) THEN
      RAISE_APPLICATION_ERROR(-20002, 'GRADE_A_MAX must stay below GRADE_B_MAX.');
    END IF;

    UPDATE score_limits
    SET    limit_value = p_value,
           updated_by  = pkg_security.current_username,
           updated_at  = SYSDATE
    WHERE  limit_name  = UPPER(TRIM(p_limit_name));
    COMMIT;

    say('OK: ' || UPPER(TRIM(p_limit_name)) || ' changed from ' || v_old || ' to ' || p_value
        || '. New inspections use the new value at once.');
  END change_limit;

END pkg_app;
/

-- Compile check: no rows = good
SELECT name, type, line, text FROM user_errors WHERE name = 'PKG_APP' ORDER BY line;

-- =====================================================================
-- 3. DEMO SCRIPT - in the same order as the demo video.
--    Highlight ONE line (or one BEGIN ... / block) and press F5.
--    Lines marked "FAILS" are meant to fail: that is the proof.
-- =====================================================================

-- ---------------------------------------------------------------------
-- DEMO STEP 13 - Easy way to use the system (Option B)
--   "Each action is one procedure. I log in, then call the action."
-- ---------------------------------------------------------------------
EXEC pkg_app.login('public1');
EXEC pkg_app.help;
EXEC pkg_app.search_restaurants('pizza');
EXEC pkg_app.view_restaurant(99999901);

-- ---------------------------------------------------------------------
-- DEMO STEP 7 - Roles and inactive accounts are stopped
--   "Every action calls pkg_security.require_role first."
-- ---------------------------------------------------------------------
-- wrong role: PUBLIC may only view                         FAILS (rule 2)
EXEC pkg_app.record_inspection(99999901, TRUNC(SYSDATE) - 5, 20);

-- inspector2 was set to INACTIVE                           FAILS (rule 1)
EXEC pkg_app.login('inspector2');

-- an INSPECTOR may not change score limits                 FAILS (rule 2)
EXEC pkg_app.login('inspector1');
EXEC pkg_app.change_limit('GRADE_A_MAX', 10);

-- ---------------------------------------------------------------------
-- DEMO STEP 6 - Break a business rule on purpose, then do it correctly
--   "Rule 3 is enforced by the trigger trg_inspections_check;
--    rule 8 by the trigger trg_alerts_close."
-- ---------------------------------------------------------------------
EXEC pkg_app.login('inspector1');

-- rule 3: date in the future                               FAILS (ORA-20003)
EXEC pkg_app.record_inspection(99999901, TRUNC(SYSDATE) + 10, 20);

-- rule 3: negative score                                   FAILS (ORA-20003)
EXEC pkg_app.record_inspection(99999901, TRUNC(SYSDATE) - 5, -4);

-- now correctly: score 31 -> grade C (rule 4) + HIGH_RISK alert (rule 5)
EXEC pkg_app.record_inspection(99999901, TRUNC(SYSDATE) - 5, 31);

-- rule 8: close an alert without a note                    FAILS (ORA-20008)
-- (use an alert ID from the list printed by list_open_alerts)
EXEC pkg_app.list_open_alerts;
EXEC pkg_app.close_alert(1, '');

-- now correctly, with a note
EXEC pkg_app.close_alert(1, 'Owner fixed the problem; checked on site.');

-- ---------------------------------------------------------------------
-- DEMO STEP 8 - a trigger firing through the interface (rule 6)
--   Adds 3 critical violations to the inspection just recorded.
--   The 3rd one makes trg_violations_critical create an alert.
-- ---------------------------------------------------------------------
DECLARE
  v_id  inspections.inspection_id%TYPE;
BEGIN
  SELECT MAX(inspection_id) INTO v_id FROM inspections WHERE restaurant_id = 99999901;
  pkg_app.add_violation(v_id, '02B');
  pkg_app.add_violation(v_id, '04L');
  pkg_app.add_violation(v_id, '06C');
END;
/

-- ---------------------------------------------------------------------
-- DEMO STEP 7 (continued) - the admin deactivates a user
-- ---------------------------------------------------------------------
EXEC pkg_app.login('admin1');
EXEC pkg_app.add_user('inspector3', 'New Inspector', 'INSPECTOR');
EXEC pkg_app.set_user_active('inspector3', 'N');
EXEC pkg_app.login('inspector3');                                    -- FAILS (rule 1)

-- ---------------------------------------------------------------------
-- DEMO STEP 9 - History: who did what, and when
-- ---------------------------------------------------------------------
SELECT TO_CHAR(changed_at, 'DD-MON HH24:MI:SS') AS changed_at,
       changed_by, table_name, record_id, action, old_values, new_values
FROM   audit_history
ORDER  BY audit_id DESC
FETCH FIRST 15 ROWS ONLY;


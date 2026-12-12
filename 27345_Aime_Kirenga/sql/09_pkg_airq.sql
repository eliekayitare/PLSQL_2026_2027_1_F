CREATE OR REPLACE PACKAGE pkg_airq AS

  PROCEDURE subscribe         (p_user_id IN NUMBER, p_district IN VARCHAR2);
  PROCEDURE unsubscribe       (p_user_id IN NUMBER, p_district IN VARCHAR2);
  PROCEDURE publish_advisory  (p_user_id  IN NUMBER, p_district IN VARCHAR2,
                               p_category IN VARCHAR2, p_message IN VARCHAR2,
                               p_hours    IN NUMBER);
  PROCEDURE set_threshold     (p_user_id IN NUMBER, p_applies_to IN VARCHAR2,
                               p_limit   IN NUMBER);
  PROCEDURE set_user_active   (p_user_id IN NUMBER, p_target_user IN NUMBER,
                               p_active  IN VARCHAR2);
  PROCEDURE acknowledge_alert (p_user_id IN NUMBER, p_alert_id IN NUMBER);
  PROCEDURE close_alert       (p_user_id IN NUMBER, p_alert_id IN NUMBER,
                               p_note    IN VARCHAR2);

  PROCEDURE help;
  PROCEDURE show_district_air   (p_user_id IN NUMBER, p_district IN VARCHAR2);
  PROCEDURE my_notifications    (p_user_id IN NUMBER);
  PROCEDURE my_alerts           (p_user_id IN NUMBER);
  PROCEDURE add_reading         (p_user_id IN NUMBER, p_district IN VARCHAR2,
                                 p_time    IN VARCHAR2, p_pm10 IN NUMBER,
                                 p_pm2_5   IN NUMBER,   p_aqi  IN NUMBER);
  PROCEDURE data_quality_report (p_user_id IN NUMBER);
  PROCEDURE list_users          (p_user_id IN NUMBER);
  PROCEDURE view_history        (p_user_id IN NUMBER, p_rows IN NUMBER DEFAULT 20);
  PROCEDURE load_predictions    (p_user_id IN NUMBER);

END pkg_airq;
/

CREATE OR REPLACE PACKAGE BODY pkg_airq AS

  -- Prediction method with the lower error (MAE) in the notebook comparison.
  -- Change to 'MOVING_AVG_7D' if that method won.
  c_best_method CONSTANT VARCHAR2(30) := 'LINEAR_REGRESSION';

  -- Private helpers for formatted output
  PROCEDURE line (p_text IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(p_text);
  END line;

  PROCEDURE header (p_title IN VARCHAR2) IS
  BEGIN
    line(RPAD('=', 70, '='));
    line('  ' || p_title);
    line(RPAD('=', 70, '='));
  END header;

  -- Private helper: district name -> id
  FUNCTION get_district_id (p_district IN VARCHAR2) RETURN NUMBER IS
    v_id districts.district_id%TYPE;
  BEGIN
    SELECT district_id INTO v_id
    FROM   districts
    WHERE  UPPER(district_name) = UPPER(TRIM(p_district));
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20200, 'District "' || p_district || '" does not exist.');
  END get_district_id;

  -- Private helper: rule 5 (officer must be assigned to the district)
  PROCEDURE check_officer_district (p_user_id     IN NUMBER,
                                    p_district_id IN NUMBER,
                                    p_district    IN VARCHAR2) IS
    v_count NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_count
    FROM   officer_districts
    WHERE  user_id = p_user_id AND district_id = p_district_id;

    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(-20201,
        'Access denied: you are not assigned to ' || p_district || '.');
    END IF;
  END check_officer_district;

  -- Citizen: follow a district (rule 8: maximum 3)
  PROCEDURE subscribe (p_user_id IN NUMBER, p_district IN VARCHAR2) IS
    v_district_id districts.district_id%TYPE;
    v_count       NUMBER;
  BEGIN
    pkg_security.check_access(p_user_id, 'CITIZEN');
    v_district_id := get_district_id(p_district);

    SELECT COUNT(*) INTO v_count
    FROM   subscriptions
    WHERE  user_id = p_user_id AND district_id = v_district_id;
    IF v_count > 0 THEN
      RAISE_APPLICATION_ERROR(-20203, 'You already follow ' || p_district || '.');
    END IF;

    SELECT COUNT(*) INTO v_count FROM subscriptions WHERE user_id = p_user_id;
    IF v_count >= 3 THEN
      RAISE_APPLICATION_ERROR(-20202,
        'You already follow 3 districts (the maximum). Unsubscribe from one first.');
    END IF;

    INSERT INTO subscriptions (user_id, district_id) VALUES (p_user_id, v_district_id);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('You now follow ' || p_district || '.');
  END subscribe;

  -- Citizen: stop following a district
  PROCEDURE unsubscribe (p_user_id IN NUMBER, p_district IN VARCHAR2) IS
    v_district_id districts.district_id%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'CITIZEN');
    v_district_id := get_district_id(p_district);

    DELETE FROM subscriptions
    WHERE  user_id = p_user_id AND district_id = v_district_id;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20204, 'You do not follow ' || p_district || '.');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('You no longer follow ' || p_district || '.');
  END unsubscribe;

  -- Health officer: publish advice (rules 5 and 6)
  PROCEDURE publish_advisory (p_user_id  IN NUMBER, p_district IN VARCHAR2,
                              p_category IN VARCHAR2, p_message IN VARCHAR2,
                              p_hours    IN NUMBER) IS
    v_district_id  districts.district_id%TYPE;
    v_grid_id      districts.grid_area_id%TYPE;
    v_adv_cat_id   aqi_categories.category_id%TYPE;
    v_adv_min      aqi_categories.min_aqi%TYPE;
    v_cur_name     aqi_categories.category_name%TYPE;
    v_cur_min      aqi_categories.min_aqi%TYPE;
    v_cur_aqi      air_readings.us_aqi%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'HEALTH_OFFICER');
    v_district_id := get_district_id(p_district);
    check_officer_district(p_user_id, v_district_id, p_district);

    IF p_message IS NULL THEN
      RAISE_APPLICATION_ERROR(-20205, 'The advisory message cannot be empty.');
    END IF;
    IF p_hours IS NULL OR p_hours NOT BETWEEN 1 AND 72 THEN
      RAISE_APPLICATION_ERROR(-20206, 'An advisory must last between 1 and 72 hours.');
    END IF;

    BEGIN
      SELECT category_id, min_aqi INTO v_adv_cat_id, v_adv_min
      FROM   aqi_categories
      WHERE  UPPER(category_name) = UPPER(TRIM(p_category));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20207, 'Unknown AQI category "' || p_category || '".');
    END;

    SELECT grid_area_id INTO v_grid_id FROM districts WHERE district_id = v_district_id;

    SELECT c.category_name, c.min_aqi, r.us_aqi
    INTO   v_cur_name, v_cur_min, v_cur_aqi
    FROM   air_readings r
    JOIN   aqi_categories c ON c.category_id = r.category_id
    WHERE  r.grid_area_id = v_grid_id
    AND    r.reading_time = (SELECT MAX(r2.reading_time)
                             FROM   air_readings r2
                             WHERE  r2.grid_area_id = v_grid_id
                             AND    r2.category_id IS NOT NULL);

    IF v_adv_min < v_cur_min THEN
      RAISE_APPLICATION_ERROR(-20208,
        'Advisory level "' || p_category || '" is lower than the current air quality in ' ||
        p_district || ': "' || v_cur_name || '" (AQI ' || v_cur_aqi || ').');
    END IF;

    INSERT INTO health_advisories
      (district_id, category_id, issued_by, message, starts_at, expires_at)
    VALUES
      (v_district_id, v_adv_cat_id, p_user_id, p_message, SYSDATE, SYSDATE + p_hours / 24);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Advisory published for ' || p_district || ' for ' || p_hours || ' hours.');
  END publish_advisory;

  -- Admin: change an alert threshold (rule 8)
  PROCEDURE set_threshold (p_user_id IN NUMBER, p_applies_to IN VARCHAR2,
                           p_limit   IN NUMBER) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'ADMIN');

    IF p_limit IS NULL OR p_limit NOT BETWEEN 0 AND 500 THEN
      RAISE_APPLICATION_ERROR(-20209, 'A threshold must be between 0 and 500.');
    END IF;

    UPDATE thresholds
    SET    aqi_limit = p_limit, updated_by = p_user_id, updated_at = SYSDATE
    WHERE  applies_to = UPPER(TRIM(p_applies_to));

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20210,
        'Unknown threshold type "' || p_applies_to || '". Use GENERAL or SENSITIVE.');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE(UPPER(p_applies_to) || ' threshold set to AQI ' || p_limit || '.');
  END set_threshold;

  -- Admin: activate or deactivate an account
  PROCEDURE set_user_active (p_user_id IN NUMBER, p_target_user IN NUMBER,
                             p_active  IN VARCHAR2) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'ADMIN');

    IF p_active NOT IN ('Y', 'N') OR p_active IS NULL THEN
      RAISE_APPLICATION_ERROR(-20211, 'Active must be Y or N.');
    END IF;
    IF p_target_user = p_user_id AND p_active = 'N' THEN
      RAISE_APPLICATION_ERROR(-20212, 'You cannot deactivate your own account.');
    END IF;

    UPDATE app_users SET is_active = p_active WHERE user_id = p_target_user;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20213, 'User ' || p_target_user || ' does not exist.');
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || p_target_user || ' active = ' || p_active || '.');
  END set_user_active;

  -- Health officer: acknowledge an alert
  PROCEDURE acknowledge_alert (p_user_id IN NUMBER, p_alert_id IN NUMBER) IS
    v_district_id  alerts.district_id%TYPE;
    v_district     districts.district_name%TYPE;
    v_status       alerts.status%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'HEALTH_OFFICER');

    BEGIN
      SELECT a.district_id, d.district_name, a.status
      INTO   v_district_id, v_district, v_status
      FROM   alerts a JOIN districts d ON d.district_id = a.district_id
      WHERE  a.alert_id = p_alert_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20214, 'Alert ' || p_alert_id || ' does not exist.');
    END;

    check_officer_district(p_user_id, v_district_id, v_district);

    IF v_status <> 'OPEN' THEN
      RAISE_APPLICATION_ERROR(-20215,
        'Alert ' || p_alert_id || ' is already ' || v_status || '.');
    END IF;

    UPDATE alerts
    SET    status = 'ACKNOWLEDGED', acknowledged_by = p_user_id
    WHERE  alert_id = p_alert_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert ' || p_alert_id || ' for ' || v_district || ' acknowledged.');
  END acknowledge_alert;

  -- Health officer: close an alert with an action note (rule 7)
  PROCEDURE close_alert (p_user_id IN NUMBER, p_alert_id IN NUMBER,
                         p_note    IN VARCHAR2) IS
    v_district_id  alerts.district_id%TYPE;
    v_district     districts.district_name%TYPE;
  BEGIN
    pkg_security.check_access(p_user_id, 'HEALTH_OFFICER');

    BEGIN
      SELECT a.district_id, d.district_name
      INTO   v_district_id, v_district
      FROM   alerts a JOIN districts d ON d.district_id = a.district_id
      WHERE  a.alert_id = p_alert_id;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20214, 'Alert ' || p_alert_id || ' does not exist.');
    END;

    check_officer_district(p_user_id, v_district_id, v_district);

    IF TRIM(p_note) IS NULL THEN
      RAISE_APPLICATION_ERROR(-20216, 'An action note is required to close an alert.');
    END IF;

    UPDATE alerts
    SET    status = 'CLOSED', closed_by = p_user_id, action_note = TRIM(p_note)
    WHERE  alert_id = p_alert_id;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Alert ' || p_alert_id || ' for ' || v_district || ' closed.');
  END close_alert;

  -- Everyone: the menu
  PROCEDURE help IS
  BEGIN
    header('RWANDA AIR QUALITY SYSTEM - COMMANDS');
    line('CITIZEN');
    line('  pkg_airq.show_district_air(user_id, ''district'')');
    line('  pkg_airq.subscribe(user_id, ''district'')   /  unsubscribe(...)');
    line('  pkg_airq.my_notifications(user_id)');
    line('HEALTH OFFICER');
    line('  pkg_airq.my_alerts(user_id)');
    line('  pkg_airq.acknowledge_alert(user_id, alert_id)');
    line('  pkg_airq.close_alert(user_id, alert_id, ''note'')');
    line('  pkg_airq.publish_advisory(user_id, ''district'', ''category'', ''message'', hours)');
    line('ANALYST');
    line('  pkg_airq.add_reading(user_id, ''district'', ''YYYY-MM-DD HH24:MI'', pm10, pm2_5, aqi)');
    line('  pkg_airq.data_quality_report(user_id)');
    line('  pkg_data_load.load_readings(user_id)');
    line('  pkg_airq.load_predictions(user_id)');
    line('ADMIN');
    line('  pkg_airq.list_users(user_id)');
    line('  pkg_airq.set_user_active(user_id, target_user_id, ''Y''/''N'')');
    line('  pkg_airq.set_threshold(user_id, ''GENERAL''/''SENSITIVE'', limit)');
    line('  pkg_airq.view_history(user_id, rows)');
  END help;

  -- Everyone: current air quality and active advice for a district
  PROCEDURE show_district_air (p_user_id IN NUMBER, p_district IN VARCHAR2) IS
    v_district_id  districts.district_id%TYPE;
    v_name         districts.district_name%TYPE;
    v_grid_id      districts.grid_area_id%TYPE;
    v_time         air_readings.reading_time%TYPE;
    v_aqi          air_readings.us_aqi%TYPE;
    v_pm25         air_readings.pm2_5%TYPE;
    v_pm10         air_readings.pm10%TYPE;
    v_no2          air_readings.no2%TYPE;
    v_o3           air_readings.o3%TYPE;
    v_cat          aqi_categories.category_name%TYPE;
    v_advice       aqi_categories.health_message%TYPE;
    v_count        NUMBER := 0;
  BEGIN
    pkg_security.check_access(p_user_id, 'CITIZEN,HEALTH_OFFICER,ANALYST,ADMIN');
    v_district_id := get_district_id(p_district);

    SELECT district_name, grid_area_id INTO v_name, v_grid_id
    FROM   districts WHERE district_id = v_district_id;

    SELECT r.reading_time, r.us_aqi, r.pm2_5, r.pm10, r.no2, r.o3,
           c.category_name, c.health_message
    INTO   v_time, v_aqi, v_pm25, v_pm10, v_no2, v_o3, v_cat, v_advice
    FROM   air_readings r
    JOIN   aqi_categories c ON c.category_id = r.category_id
    WHERE  r.grid_area_id = v_grid_id
    AND    r.reading_time = (SELECT MAX(r2.reading_time) FROM air_readings r2
                             WHERE r2.grid_area_id = v_grid_id
                             AND r2.category_id IS NOT NULL);

    header('AIR QUALITY - ' || UPPER(v_name));
    line('Last reading : ' || TO_CHAR(v_time, 'DD-Mon-YYYY HH24:MI'));
    line('AQI          : ' || v_aqi || '  (' || v_cat || ')');
    line('PM2.5        : ' || NVL(TO_CHAR(v_pm25), '-') || ' ug/m3');
    line('PM10         : ' || NVL(TO_CHAR(v_pm10), '-') || ' ug/m3');
    line('NO2          : ' || NVL(TO_CHAR(v_no2),  '-') || ' ug/m3');
    line('Ozone        : ' || NVL(TO_CHAR(v_o3),   '-') || ' ug/m3');
    line('Advice       : ' || v_advice);
    line(RPAD('-', 70, '-'));
    line('Active health advisories:');

    FOR a IN (SELECT c.category_name, h.message, h.expires_at, u.full_name
              FROM   health_advisories h
              JOIN   aqi_categories c ON c.category_id = h.category_id
              JOIN   app_users u      ON u.user_id = h.issued_by
              WHERE  h.district_id = v_district_id
              AND    h.status = 'ACTIVE'
              AND    h.expires_at > SYSDATE
              ORDER  BY h.starts_at DESC) LOOP
      v_count := v_count + 1;
      line('  [' || a.category_name || '] ' || a.message);
      line('     by ' || a.full_name || ', valid until ' ||
           TO_CHAR(a.expires_at, 'DD-Mon HH24:MI'));
    END LOOP;

    IF v_count = 0 THEN
      line('  None.');
    END IF;

    line(RPAD('-', 70, '-'));
    line('Forecast (daily average PM2.5):');
    v_count := 0;
    FOR f IN (SELECT predicted_for, method_name, predicted_pm2_5, expected_level
              FROM   v_q6_forecast
              WHERE  district_name = v_name
              AND    predicted_for = (SELECT MAX(predicted_for) FROM v_q6_forecast
                                      WHERE district_name = v_name)
              ORDER  BY method_name) LOOP
      v_count := v_count + 1;
      line('  ' || TO_CHAR(f.predicted_for, 'DD-Mon-YYYY') || '  ' || RPAD(f.method_name, 18) ||
           LPAD(f.predicted_pm2_5, 7) || ' ug/m3  -> ' || f.expected_level ||
           CASE WHEN f.method_name = c_best_method THEN '  (best method)' END);
      IF f.method_name = c_best_method AND f.predicted_pm2_5 > 35.4 THEN
        line('  WARNING: unhealthy air expected. Sensitive groups should limit outdoor activity.');
      END IF;
    END LOOP;
    IF v_count = 0 THEN
      line('  No forecast available.');
    END IF;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      line('No readings available for ' || p_district || '.');
  END show_district_air;

  -- Citizen: my notifications (marks them as read)
  PROCEDURE my_notifications (p_user_id IN NUMBER) IS
    v_count NUMBER := 0;
  BEGIN
    pkg_security.check_access(p_user_id, 'CITIZEN');
    header('MY NOTIFICATIONS');

    FOR n IN (SELECT notification_id, message, created_at, is_read
              FROM   notifications
              WHERE  user_id = p_user_id
              ORDER  BY created_at DESC, notification_id DESC) LOOP
      v_count := v_count + 1;
      line(CASE WHEN n.is_read = 'N' THEN '[NEW] ' ELSE '      ' END ||
           TO_CHAR(n.created_at, 'DD-Mon HH24:MI') || '  ' || n.message);
    END LOOP;

    IF v_count = 0 THEN
      line('You have no notifications.');
    END IF;

    UPDATE notifications SET is_read = 'Y'
    WHERE  user_id = p_user_id AND is_read = 'N';
    COMMIT;
  END my_notifications;

  -- Health officer: open alerts in my districts
  PROCEDURE my_alerts (p_user_id IN NUMBER) IS
    v_count NUMBER := 0;
  BEGIN
    pkg_security.check_access(p_user_id, 'HEALTH_OFFICER');
    header('MY OPEN ALERTS');
    line(RPAD('ID', 6) || RPAD('District', 14) || RPAD('AQI', 6) ||
         RPAD('Type', 11) || RPAD('Status', 14) || 'Created');
    line(RPAD('-', 70, '-'));

    FOR a IN (SELECT a.alert_id, d.district_name, a.aqi_value, t.applies_to,
                     a.status, a.created_at
              FROM   alerts a
              JOIN   districts d  ON d.district_id = a.district_id
              JOIN   thresholds t ON t.threshold_id = a.threshold_id
              JOIN   officer_districts o
                     ON o.district_id = a.district_id AND o.user_id = p_user_id
              WHERE  a.status <> 'CLOSED'
              ORDER  BY a.created_at) LOOP
      v_count := v_count + 1;
      line(RPAD(a.alert_id, 6) || RPAD(a.district_name, 14) || RPAD(a.aqi_value, 6) ||
           RPAD(a.applies_to, 11) || RPAD(a.status, 14) ||
           TO_CHAR(a.created_at, 'DD-Mon HH24:MI'));
    END LOOP;

    IF v_count = 0 THEN
      line('No open alerts in your districts.');
    END IF;
  END my_alerts;

  -- Analyst: add one new reading (rules 1, 2 and 3); triggers create alerts
  PROCEDURE add_reading (p_user_id IN NUMBER, p_district IN VARCHAR2,
                         p_time    IN VARCHAR2, p_pm10 IN NUMBER,
                         p_pm2_5   IN NUMBER,   p_aqi  IN NUMBER) IS
    v_district_id  districts.district_id%TYPE;
    v_grid_id      districts.grid_area_id%TYPE;
    v_time         DATE;
    v_reading_id   air_readings.reading_id%TYPE;
    v_alerts       NUMBER;
  BEGIN
    pkg_security.check_access(p_user_id, 'ANALYST,ADMIN');
    v_district_id := get_district_id(p_district);

    BEGIN
      v_time := TO_DATE(p_time, 'YYYY-MM-DD HH24:MI');
    EXCEPTION
      WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20218,
          'Invalid time "' || p_time || '". Use the format YYYY-MM-DD HH24:MI.');
    END;

    IF v_time > SYSDATE THEN
      RAISE_APPLICATION_ERROR(-20217, 'A reading cannot be in the future (rule 3).');
    END IF;
    IF p_pm10 < 0 OR p_pm2_5 < 0 THEN
      RAISE_APPLICATION_ERROR(-20220, 'Concentrations cannot be negative (rule 1).');
    END IF;
    IF p_pm2_5 > p_pm10 THEN
      RAISE_APPLICATION_ERROR(-20221, 'PM2.5 cannot be greater than PM10 (rule 1).');
    END IF;
    IF p_aqi IS NULL OR p_aqi NOT BETWEEN 0 AND 500 THEN
      RAISE_APPLICATION_ERROR(-20222, 'AQI must be between 0 and 500 (rule 1).');
    END IF;

    SELECT grid_area_id INTO v_grid_id FROM districts WHERE district_id = v_district_id;

    BEGIN
      INSERT INTO air_readings (grid_area_id, reading_time, pm10, pm2_5, us_aqi, source)
      VALUES (v_grid_id, v_time, p_pm10, p_pm2_5, p_aqi, 'MANUAL')
      RETURNING reading_id INTO v_reading_id;
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR(-20219,
          'A reading for ' || p_district || ' at ' || p_time || ' already exists (rule 2).');
    END;

    SELECT COUNT(*) INTO v_alerts FROM alerts WHERE reading_id = v_reading_id;
    COMMIT;

    line('Reading ' || v_reading_id || ' added for ' || p_district ||
         ' at ' || p_time || ' (AQI ' || p_aqi || ').');
    line('Alerts created automatically: ' || v_alerts);
  END add_reading;

  -- Analyst: data loading and cleaning report
  PROCEDURE data_quality_report (p_user_id IN NUMBER) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'ANALYST,ADMIN');
    header('DATA QUALITY REPORT');

    FOR b IN (SELECT b.batch_id, b.file_name, b.status, b.rows_read, b.rows_loaded,
                     b.rows_rejected, b.started_at, u.full_name
              FROM   load_batches b
              LEFT JOIN app_users u ON u.user_id = b.loaded_by
              ORDER  BY b.batch_id) LOOP
      line('Batch ' || b.batch_id || ' - ' || b.file_name || ' - ' || b.status ||
           ' - ' || TO_CHAR(b.started_at, 'DD-Mon-YYYY HH24:MI') ||
           ' - by ' || NVL(b.full_name, 'setup'));
      line('  Read: ' || b.rows_read || '   Loaded: ' || b.rows_loaded ||
           '   Rejected: ' || b.rows_rejected ||
           '   (' || TO_CHAR(b.rows_rejected * 100 / NULLIF(b.rows_read, 0), 'FM990.00') || '%)');
      FOR r IN (SELECT reject_reason, COUNT(*) AS n
                FROM   rejected_readings
                WHERE  batch_id = b.batch_id
                GROUP  BY reject_reason
                ORDER  BY n DESC) LOOP
        line('    - ' || RPAD(r.reject_reason, 40) || LPAD(r.n, 8));
      END LOOP;
    END LOOP;
  END data_quality_report;

  -- Admin: all users
  PROCEDURE list_users (p_user_id IN NUMBER) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'ADMIN');
    header('USERS');
    line(RPAD('ID', 4) || RPAD('Name', 20) || RPAD('Role', 16) ||
         RPAD('Active', 8) || RPAD('Sens.', 7) || 'Districts');
    line(RPAD('-', 70, '-'));

    FOR u IN (SELECT u.user_id, u.full_name, r.role_name, u.is_active, u.is_sensitive,
                     LISTAGG(d.district_name, ', ') WITHIN GROUP (ORDER BY d.district_name) AS districts
              FROM   app_users u
              JOIN   roles r ON r.role_id = u.role_id
              LEFT JOIN officer_districts o ON o.user_id = u.user_id
              LEFT JOIN districts d ON d.district_id = o.district_id
              GROUP  BY u.user_id, u.full_name, r.role_name, u.is_active, u.is_sensitive
              ORDER  BY u.user_id) LOOP
      line(RPAD(u.user_id, 4) || RPAD(u.full_name, 20) || RPAD(u.role_name, 16) ||
           RPAD(u.is_active, 8) || RPAD(u.is_sensitive, 7) || NVL(u.districts, '-'));
    END LOOP;
  END list_users;

  -- Admin: latest history entries
  PROCEDURE view_history (p_user_id IN NUMBER, p_rows IN NUMBER DEFAULT 20) IS
  BEGIN
    pkg_security.check_access(p_user_id, 'ADMIN');
    header('HISTORY (latest ' || p_rows || ' changes)');

    FOR h IN (SELECT a.changed_at, a.table_name, a.action, a.details,
                     a.old_value, a.new_value, NVL(u.full_name, a.db_user) AS who
              FROM   audit_log a
              LEFT JOIN app_users u ON u.user_id = a.app_user_id
              ORDER  BY a.audit_id DESC
              FETCH FIRST p_rows ROWS ONLY) LOOP
      line(TO_CHAR(h.changed_at, 'DD-Mon HH24:MI:SS') || '  ' || RPAD(h.who, 16) ||
           RPAD(h.table_name, 18) || h.action);
      line('    ' || h.details ||
           CASE WHEN h.old_value IS NOT NULL OR h.new_value IS NOT NULL
                THEN '  [' || NVL(h.old_value, '-') || ' -> ' || NVL(h.new_value, '-') || ']'
           END);
    END LOOP;
  END view_history;

  -- Analyst: load forecasts from the notebook (stg_predictions -> predictions)
  PROCEDURE load_predictions (p_user_id IN NUMBER) IS
    v_rows NUMBER;
  BEGIN
    pkg_security.check_access(p_user_id, 'ANALYST,ADMIN');
    EXECUTE IMMEDIATE q'[ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,']';

    MERGE INTO predictions p
    USING (SELECT TO_NUMBER(grid_area_id)              AS grid_area_id,
                  TO_DATE(predicted_for, 'YYYY-MM-DD') AS predicted_for,
                  TRIM(method_name)                    AS method_name,
                  TO_NUMBER(predicted_pm2_5)           AS predicted_pm2_5
           FROM   stg_predictions) s
    ON (p.grid_area_id = s.grid_area_id
        AND p.predicted_for = s.predicted_for
        AND p.method_name = s.method_name)
    WHEN MATCHED THEN
      UPDATE SET p.predicted_pm2_5 = s.predicted_pm2_5, p.created_at = SYSDATE
    WHEN NOT MATCHED THEN
      INSERT (grid_area_id, predicted_for, method_name, predicted_pm2_5)
      VALUES (s.grid_area_id, s.predicted_for, s.method_name, s.predicted_pm2_5);

    v_rows := SQL%ROWCOUNT;
    COMMIT;
    line(v_rows || ' predictions loaded.');
  END load_predictions;

END pkg_airq;
/
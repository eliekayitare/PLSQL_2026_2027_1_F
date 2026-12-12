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

END pkg_airq;
/

CREATE OR REPLACE PACKAGE BODY pkg_airq AS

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

END pkg_airq;
/
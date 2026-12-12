-- Trigger 1: fill the AQI category automatically
CREATE OR REPLACE TRIGGER trg_readings_category
BEFORE INSERT OR UPDATE OF us_aqi ON air_readings
FOR EACH ROW
BEGIN
  IF :NEW.us_aqi IS NULL THEN
    :NEW.category_id := NULL;
  ELSE
    SELECT category_id INTO :NEW.category_id
    FROM   aqi_categories
    WHERE  :NEW.us_aqi BETWEEN min_aqi AND max_aqi;
  END IF;
END;
/

-- Trigger 2: create an alert when AQI crosses a threshold (rule 4)
CREATE OR REPLACE TRIGGER trg_readings_alert
AFTER INSERT ON air_readings
FOR EACH ROW
DECLARE
  v_general_id    thresholds.threshold_id%TYPE;
  v_general       thresholds.aqi_limit%TYPE;
  v_sensitive_id  thresholds.threshold_id%TYPE;
  v_sensitive     thresholds.aqi_limit%TYPE;
  v_threshold_id  thresholds.threshold_id%TYPE;
BEGIN
  IF :NEW.us_aqi IS NULL THEN
    RETURN;
  END IF;

  SELECT threshold_id, aqi_limit INTO v_general_id, v_general
  FROM   thresholds WHERE applies_to = 'GENERAL';
  SELECT threshold_id, aqi_limit INTO v_sensitive_id, v_sensitive
  FROM   thresholds WHERE applies_to = 'SENSITIVE';

  IF :NEW.us_aqi > v_general THEN
    v_threshold_id := v_general_id;
  ELSIF :NEW.us_aqi > v_sensitive THEN
    v_threshold_id := v_sensitive_id;
  ELSE
    RETURN;
  END IF;

  INSERT INTO alerts (district_id, reading_id, threshold_id, aqi_value)
  SELECT district_id, :NEW.reading_id, v_threshold_id, :NEW.us_aqi
  FROM   districts
  WHERE  grid_area_id = :NEW.grid_area_id;
END;
/

-- Trigger 3: notify the people who follow that district
CREATE OR REPLACE TRIGGER trg_alerts_notify
AFTER INSERT ON alerts
FOR EACH ROW
DECLARE
  v_applies   thresholds.applies_to%TYPE;
  v_district  districts.district_name%TYPE;
  v_advice    aqi_categories.health_message%TYPE;
BEGIN
  SELECT applies_to INTO v_applies FROM thresholds WHERE threshold_id = :NEW.threshold_id;
  SELECT district_name INTO v_district FROM districts WHERE district_id = :NEW.district_id;
  SELECT health_message INTO v_advice
  FROM   aqi_categories
  WHERE  :NEW.aqi_value BETWEEN min_aqi AND max_aqi;

  INSERT INTO notifications (user_id, alert_id, message)
  SELECT s.user_id, :NEW.alert_id,
         'Air quality alert for ' || v_district || ': AQI ' || :NEW.aqi_value || '. ' || v_advice
  FROM   subscriptions s
  JOIN   app_users u ON u.user_id = s.user_id
  WHERE  s.district_id = :NEW.district_id
  AND    u.is_active = 'Y'
  AND    (v_applies = 'GENERAL' OR u.is_sensitive = 'Y');
END;
/





EXEC pkg_airq.subscribe(6, 'Rubavu');


INSERT INTO air_readings (grid_area_id, reading_time, pm10, pm2_5, us_aqi)
SELECT grid_area_id, TO_DATE('2026-12-11 08:00', 'YYYY-MM-DD HH24:MI'), 60, 45, 120
FROM   districts WHERE district_name = 'Rubavu';


INSERT INTO air_readings (grid_area_id, reading_time, pm10, pm2_5, us_aqi)
SELECT grid_area_id, TO_DATE('2026-12-11 09:00', 'YYYY-MM-DD HH24:MI'), 110, 80, 165
FROM   districts WHERE district_name = 'Rubavu';

COMMIT;



SELECT r.reading_time, r.us_aqi, c.category_name
FROM   air_readings r JOIN aqi_categories c ON c.category_id = r.category_id
WHERE  r.reading_time >= TO_DATE('2026-12-11', 'YYYY-MM-DD');

SELECT a.alert_id, d.district_name, a.aqi_value, t.applies_to, a.status
FROM   alerts a
JOIN   districts d  ON d.district_id = a.district_id
JOIN   thresholds t ON t.threshold_id = a.threshold_id;

SELECT u.full_name, u.is_sensitive, n.message
FROM   notifications n JOIN app_users u ON u.user_id = n.user_id
ORDER  BY n.alert_id, u.full_name;







CREATE OR REPLACE TRIGGER trg_alerts_status
BEFORE UPDATE ON alerts
FOR EACH ROW
BEGIN
  IF :OLD.status = 'CLOSED' THEN
    RAISE_APPLICATION_ERROR(-20300,
      'Alert ' || :OLD.alert_id || ' is closed and cannot be changed.');
  END IF;

  IF :OLD.status = 'ACKNOWLEDGED' AND :NEW.status = 'OPEN' THEN
    RAISE_APPLICATION_ERROR(-20301,
      'Alert ' || :OLD.alert_id || ' cannot go back from ACKNOWLEDGED to OPEN.');
  END IF;

  IF :NEW.status = 'ACKNOWLEDGED' AND :OLD.status = 'OPEN' THEN
    :NEW.acknowledged_at := SYSDATE;
  END IF;

  IF :NEW.status = 'CLOSED' THEN
    :NEW.closed_at := SYSDATE;
  END IF;
END;
/
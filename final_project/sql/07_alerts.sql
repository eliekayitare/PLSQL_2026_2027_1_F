-- =====================================================================
-- 07_alerts.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Needs (run these first, in this order): 04_pkg_security, 04b_pkg_rules, 05_pkg_load, 06_seed_reference.
--
-- THE CHAIN OF AUTOMATIC ACTIONS (one real event starts it):
--   1. A reading is added            -> trigger trg_weather_alerts looks at it
--   2. It crosses a threshold        -> an alert row is created (highest severity crossed)
--   3. The alert row is inserted     -> trg_alert_fill copies the severity from the threshold
--   4. The alert row has been added  -> trg_alert_tasks creates the phone-call tasks:
--                                       every active field agent of the district, and for a
--                                       CRITICAL alert also the cooperative manager(s)
--   Rules enforced here: 3 (plausible readings), 4 (threshold -> alert, escalating severity),
--   and the delivery rule (a task always exists; if no agent, the manager is used).
-- Historical rows loaded by pkg_load are older than the alert window (see pkg_rules),
-- so loading history does NOT flood the system with old alerts.
-- =====================================================================

-- ---------- A. the alert remembers WHICH value caused it (added only if missing) ----------
DECLARE
  v_n NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM user_tab_columns
  WHERE  table_name = 'ALERTS' AND column_name = 'DETAIL';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'ALTER TABLE alerts ADD (reading_value NUMBER(7,2), detail VARCHAR2(200))';
  END IF;
END;
/

-- ---------- B. pkg_alerts: the logic the triggers call ----------
CREATE OR REPLACE PACKAGE pkg_alerts AS
  -- Called by the trigger on weather_daily: looks at one reading and raises alerts.
  PROCEDURE check_reading(p_weather_id IN NUMBER, p_site_id IN NUMBER, p_date IN DATE,
                          p_tmax IN NUMBER, p_tmin IN NUMBER, p_rain IN NUMBER);

  -- Called by the trigger on alerts: creates the contact tasks for that alert.
  PROCEDURE create_tasks(p_alert_id IN NUMBER, p_site_id IN NUMBER,
                         p_severity IN VARCHAR2, p_detail IN VARCHAR2);
END pkg_alerts;
/

CREATE OR REPLACE PACKAGE BODY pkg_alerts AS

  -- number -> text with a decimal point, whatever the PC language is
  FUNCTION num_txt(p IN NUMBER) RETURN VARCHAR2 IS
  BEGIN
    RETURN REPLACE(TO_CHAR(p, 'FM9990.0'), ',', '.');
  END num_txt;

  -- fills a message template: picks the user's language, falls back to English
  FUNCTION build_msg(p_severity IN VARCHAR2, p_lang IN VARCHAR2,
                     p_site IN VARCHAR2, p_detail IN VARCHAR2) RETURN VARCHAR2 IS
    v_text message_templates.message_text%TYPE;
  BEGIN
    BEGIN
      SELECT message_text INTO v_text FROM message_templates
      WHERE  severity = p_severity AND language = p_lang;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        SELECT message_text INTO v_text FROM message_templates
        WHERE  severity = p_severity AND language = 'EN';
    END;
    RETURN SUBSTR(REPLACE(REPLACE(v_text, '{SITE}', p_site), '{DETAIL}', p_detail), 1, 500);
  END build_msg;

  -- For ONE variable of ONE reading: find the highest severity whose limit is crossed
  -- and, if there is one, create the alert.
  PROCEDURE raise_if_crossed(p_weather_id IN NUMBER, p_site_id IN NUMBER, p_crop_id IN NUMBER,
                             p_variable IN VARCHAR2, p_value IN NUMBER) IS
    v_thr_id crop_thresholds.threshold_id%TYPE;
    v_limit  crop_thresholds.limit_value%TYPE;
    v_dir    crop_thresholds.direction%TYPE;
    v_detail VARCHAR2(200);
  BEGIN
    IF p_value IS NULL THEN
      RETURN;                                   -- a missing value cannot cross anything
    END IF;

    BEGIN
      SELECT threshold_id, limit_value, direction
      INTO   v_thr_id, v_limit, v_dir
      FROM  (SELECT threshold_id, limit_value, direction
             FROM   crop_thresholds
             WHERE  crop_id = p_crop_id
             AND    variable = p_variable
             AND    ((direction = 'ABOVE' AND p_value > limit_value) OR
                     (direction = 'BELOW' AND p_value < limit_value))
             ORDER  BY CASE severity WHEN 'CRITICAL' THEN 3 WHEN 'WARNING' THEN 2 ELSE 1 END DESC)
      WHERE  ROWNUM = 1;                         -- the most serious one crossed
    EXCEPTION
      WHEN NO_DATA_FOUND THEN RETURN;            -- nothing crossed: no alert
    END;

    v_detail := CASE p_variable
                  WHEN 'TEMP_MAX' THEN 'max temperature '
                  WHEN 'TEMP_MIN' THEN 'min temperature '
                  ELSE 'rainfall '
                END
                || num_txt(p_value) || CASE WHEN p_variable = 'RAIN_MM' THEN ' mm' ELSE ' C' END
                || CASE v_dir WHEN 'ABOVE' THEN ' above ' ELSE ' below ' END
                || num_txt(v_limit);

    -- severity and status are filled in by the trigger trg_alert_fill
    INSERT INTO alerts (site_id, threshold_id, weather_id, alert_source, reading_value, detail)
    VALUES (p_site_id, v_thr_id, p_weather_id, 'OBSERVED', p_value, v_detail);
  END raise_if_crossed;

  PROCEDURE check_reading(p_weather_id IN NUMBER, p_site_id IN NUMBER, p_date IN DATE,
                          p_tmax IN NUMBER, p_tmin IN NUMBER, p_rain IN NUMBER) IS
    v_crop_id sites.crop_id%TYPE;
  BEGIN
    -- old readings are history for the analysis, not live events
    IF p_date < TRUNC(SYSDATE) - pkg_rules.c_alert_window_days THEN
      RETURN;
    END IF;

    SELECT crop_id INTO v_crop_id FROM sites WHERE site_id = p_site_id;
    raise_if_crossed(p_weather_id, p_site_id, v_crop_id, 'TEMP_MAX', p_tmax);
    raise_if_crossed(p_weather_id, p_site_id, v_crop_id, 'TEMP_MIN', p_tmin);
    raise_if_crossed(p_weather_id, p_site_id, v_crop_id, 'RAIN_MM',  p_rain);
  END check_reading;

  PROCEDURE create_tasks(p_alert_id IN NUMBER, p_site_id IN NUMBER,
                         p_severity IN VARCHAR2, p_detail IN VARCHAR2) IS
    v_site_name   sites.site_name%TYPE;
    v_coop_id     sites.cooperative_id%TYPE;
    v_district_id cooperatives.district_id%TYPE;
    v_agent_tasks NUMBER := 0;
    v_msg         VARCHAR2(500);     -- the message is built first, then inserted
  BEGIN
    SELECT s.site_name, s.cooperative_id, c.district_id
    INTO   v_site_name, v_coop_id, v_district_id
    FROM   sites s JOIN cooperatives c ON c.cooperative_id = s.cooperative_id
    WHERE  s.site_id = p_site_id;

    -- every ACTIVE field agent responsible for this district gets a call task
    FOR a IN (SELECT u.user_id, u.language
              FROM   user_districts ud
              JOIN   app_users u ON u.user_id = ud.user_id
              JOIN   roles r     ON r.role_id = u.role_id
              WHERE  ud.district_id = v_district_id
              AND    r.role_name = 'FIELD_AGENT'
              AND    u.status = 'ACTIVE') LOOP
      v_msg := build_msg(p_severity, a.language, v_site_name, p_detail);
      INSERT INTO contact_tasks (alert_id, assigned_to, task_type, message_text)
      VALUES (p_alert_id, a.user_id, 'AGENT_CALL', v_msg);
      v_agent_tasks := v_agent_tasks + 1;
    END LOOP;

    -- an emergency also goes straight to the cooperative manager(s);
    -- and if no agent was available, the manager is the fallback so nothing goes undelivered
    IF p_severity = 'CRITICAL' OR v_agent_tasks = 0 THEN
      FOR m IN (SELECT u.user_id, u.language
                FROM   cooperative_users cu
                JOIN   app_users u ON u.user_id = cu.user_id
                WHERE  cu.cooperative_id = v_coop_id
                AND    u.status = 'ACTIVE') LOOP
        v_msg := build_msg(p_severity, m.language, v_site_name, p_detail);
        INSERT INTO contact_tasks (alert_id, assigned_to, task_type, message_text)
        VALUES (p_alert_id, m.user_id, 'MANAGER_EMERGENCY', v_msg);
      END LOOP;
    END IF;
  END create_tasks;

END pkg_alerts;
/

-- ---------- C. pkg_weather: the ONE allowed way to add a reading by hand ----------
CREATE OR REPLACE PACKAGE pkg_weather AS
  -- Adds one daily reading. Only an active ADMIN or AGRONOMIST may do it (rule 1).
  -- Errors: -20010 reading not believable (rule 3)  -20011 reading already exists
  --         -20012 unknown site
  PROCEDURE add_reading(p_user_id IN NUMBER, p_site_code IN VARCHAR2, p_date IN DATE,
                        p_temp_max IN NUMBER, p_temp_min IN NUMBER, p_rain_mm IN NUMBER,
                        p_et0_mm IN NUMBER DEFAULT NULL);
END pkg_weather;
/

CREATE OR REPLACE PACKAGE BODY pkg_weather AS

  PROCEDURE add_reading(p_user_id IN NUMBER, p_site_code IN VARCHAR2, p_date IN DATE,
                        p_temp_max IN NUMBER, p_temp_min IN NUMBER, p_rain_mm IN NUMBER,
                        p_et0_mm IN NUMBER DEFAULT NULL) IS
    v_site_id sites.site_id%TYPE;
  BEGIN
    pkg_security.require_role(p_user_id, 'ADMIN,AGRONOMIST');

    BEGIN
      SELECT site_id INTO v_site_id FROM sites WHERE site_code = UPPER(TRIM(p_site_code));
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20012,
          'Unknown site "' || p_site_code || '". Use a site_code that exists in the sites table.');
    END;

    IF p_date IS NULL OR TRUNC(p_date) > TRUNC(SYSDATE) THEN
      RAISE_APPLICATION_ERROR(-20010, 'Invalid reading: the date is missing or in the future.');
    END IF;

    IF p_temp_max IS NOT NULL AND (p_temp_max < pkg_rules.c_temp_low OR p_temp_max > pkg_rules.c_temp_high) THEN
      RAISE_APPLICATION_ERROR(-20010, 'Invalid reading: maximum temperature ' || p_temp_max ||
        ' C is outside the believable range ' || pkg_rules.c_temp_low || ' to ' || pkg_rules.c_temp_high || ' C.');
    END IF;
    IF p_temp_min IS NOT NULL AND (p_temp_min < pkg_rules.c_temp_low OR p_temp_min > pkg_rules.c_temp_high) THEN
      RAISE_APPLICATION_ERROR(-20010, 'Invalid reading: minimum temperature ' || p_temp_min ||
        ' C is outside the believable range ' || pkg_rules.c_temp_low || ' to ' || pkg_rules.c_temp_high || ' C.');
    END IF;
    IF p_temp_max IS NOT NULL AND p_temp_min IS NOT NULL AND p_temp_min > p_temp_max THEN
      RAISE_APPLICATION_ERROR(-20010, 'Invalid reading: minimum temperature is above the maximum.');
    END IF;
    IF p_rain_mm IS NOT NULL AND (p_rain_mm < 0 OR p_rain_mm > pkg_rules.c_rain_high) THEN
      RAISE_APPLICATION_ERROR(-20010, 'Invalid reading: rainfall ' || p_rain_mm ||
        ' mm is outside the believable range 0 to ' || pkg_rules.c_rain_high || ' mm.');
    END IF;

    BEGIN
      -- the trigger trg_weather_alerts fires from this insert
      INSERT INTO weather_daily (site_id, weather_date, temp_max, temp_min, rain_mm, et0_mm)
      VALUES (v_site_id, TRUNC(p_date), p_temp_max, p_temp_min, p_rain_mm, p_et0_mm);
    EXCEPTION
      WHEN DUP_VAL_ON_INDEX THEN
        RAISE_APPLICATION_ERROR(-20011, 'A reading for site ' || UPPER(TRIM(p_site_code)) ||
          ' on ' || TO_CHAR(p_date, 'YYYY-MM-DD') || ' already exists.');
    END;

    COMMIT;
  END add_reading;

END pkg_weather;
/

-- ---------- D. the three triggers ----------

-- 1. A new reading is added -> check it against the thresholds.
CREATE OR REPLACE TRIGGER trg_weather_alerts
AFTER INSERT ON weather_daily
FOR EACH ROW
BEGIN
  pkg_alerts.check_reading(:NEW.weather_id, :NEW.site_id, :NEW.weather_date,
                           :NEW.temp_max, :NEW.temp_min, :NEW.rain_mm);
END trg_weather_alerts;
/

-- 2. An alert is about to be inserted -> fill its severity from the threshold, start it as NEW.
CREATE OR REPLACE TRIGGER trg_alert_fill
BEFORE INSERT ON alerts
FOR EACH ROW
BEGIN
  SELECT severity INTO :NEW.severity
  FROM   crop_thresholds
  WHERE  threshold_id = :NEW.threshold_id;
  :NEW.status := 'NEW';
END trg_alert_fill;
/

-- 3. An alert has been created -> create the phone-call tasks.
CREATE OR REPLACE TRIGGER trg_alert_tasks
AFTER INSERT ON alerts
FOR EACH ROW
BEGIN
  pkg_alerts.create_tasks(:NEW.alert_id, :NEW.site_id, :NEW.severity, :NEW.detail);
END trg_alert_tasks;
/

-- CHECK 1: compile errors. An EMPTY result means everything compiled cleanly.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;

-- CHECK 2: the triggers exist and are enabled. Expected: 3 rows, all ENABLED.
SELECT trigger_name, table_name, triggering_event, status
FROM   user_triggers ORDER BY trigger_name;

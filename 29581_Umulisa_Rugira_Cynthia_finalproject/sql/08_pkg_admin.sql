-- 08_pkg_admin.sql   RUN AS: lf_app
-- Admin actions: users, history, the 5 questions, and the forecast.

CREATE OR REPLACE PACKAGE pkg_admin AS
  PROCEDURE add_user(p_username VARCHAR2, p_full_name VARCHAR2, p_email VARCHAR2,
                     p_role VARCHAR2, p_city VARCHAR2 DEFAULT NULL);
  PROCEDURE deactivate_user(p_username VARCHAR2);
  PROCEDURE activate_user(p_username VARCHAR2);
  PROCEDURE show_history(p_table VARCHAR2 DEFAULT NULL, p_limit NUMBER DEFAULT 20);
  PROCEDURE answer_question(p_number NUMBER);            -- Q1..Q5 from the proposal
  PROCEDURE run_forecast;                                -- prediction + warnings
END pkg_admin;
/

CREATE OR REPLACE PACKAGE BODY pkg_admin AS

  PROCEDURE add_user(p_username VARCHAR2, p_full_name VARCHAR2, p_email VARCHAR2,
                     p_role VARCHAR2, p_city VARCHAR2 DEFAULT NULL) IS
    l_role NUMBER; l_airport NUMBER;
  BEGIN
    pkg_security.require_role('ADMIN');
    BEGIN
      SELECT role_id INTO l_role FROM roles WHERE role_name = UPPER(TRIM(p_role));
    EXCEPTION WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20017, 'Role must be PASSENGER, OFFICER or ADMIN.');
    END;
    IF p_city IS NOT NULL THEN
      BEGIN
        SELECT airport_id INTO l_airport FROM airports WHERE UPPER(city_name) = UPPER(TRIM(p_city));
      EXCEPTION WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20001, 'Rule 1: unknown airport city: ' || p_city);
      END;
    END IF;
    INSERT INTO app_users (username, full_name, email, role_id, airport_id)
    VALUES (LOWER(TRIM(p_username)), p_full_name, LOWER(p_email), l_role, l_airport);   -- trigger checks rule 6
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User created: ' || LOWER(TRIM(p_username)) || ' (' || UPPER(TRIM(p_role)) || ')');
  EXCEPTION
    WHEN DUP_VAL_ON_INDEX THEN
      RAISE_APPLICATION_ERROR(-20017, 'Username or email already exists.');
  END add_user;

  PROCEDURE set_active(p_username VARCHAR2, p_flag CHAR) IS
    l_me VARCHAR2(30);
  BEGIN
    pkg_security.require_role('ADMIN');
    SELECT username INTO l_me FROM app_users WHERE user_id = pkg_security.current_user_id;
    IF p_flag = 'N' AND LOWER(TRIM(p_username)) = l_me THEN
      RAISE_APPLICATION_ERROR(-20015, 'You cannot deactivate your own account.');
    END IF;
    UPDATE app_users SET is_active = p_flag WHERE username = LOWER(TRIM(p_username));
    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20013, 'Unknown username: ' || p_username);
    END IF;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('User ' || LOWER(TRIM(p_username)) || CASE p_flag WHEN 'N' THEN ' is now INACTIVE.' ELSE ' is now ACTIVE.' END);
  END set_active;

  PROCEDURE deactivate_user(p_username VARCHAR2) IS BEGIN set_active(p_username, 'N'); END;
  PROCEDURE activate_user(p_username VARCHAR2)   IS BEGIN set_active(p_username, 'Y'); END;

  PROCEDURE show_history(p_table VARCHAR2 DEFAULT NULL, p_limit NUMBER DEFAULT 20) IS
    l_n PLS_INTEGER := 0;
    l_lim NUMBER := NVL(p_limit, 20);
  BEGIN
    pkg_security.require_role('ADMIN');
    DBMS_OUTPUT.PUT_LINE('--- History (audit log, newest first) ---');
    DBMS_OUTPUT.PUT_LINE(RPAD('WHEN', 18) || RPAD('WHO', 12) || RPAD('TABLE', 13) || RPAD('ACTION', 8) || RPAD('RECORD', 8) || 'CHANGE');
    FOR r IN (SELECT l.changed_at, NVL(u.username, '(system)') AS who, l.table_name, l.action,
                     l.record_id, l.old_value, l.new_value
                FROM audit_log l LEFT JOIN app_users u ON u.user_id = l.user_id
               WHERE p_table IS NULL OR l.table_name = UPPER(p_table)
               ORDER BY l.log_id DESC FETCH FIRST l_lim ROWS ONLY) LOOP
      l_n := l_n + 1;
      DBMS_OUTPUT.PUT_LINE(RPAD(TO_CHAR(r.changed_at, 'DD-MM-YY HH24:MI:SS'), 18) || RPAD(r.who, 12) ||
                           RPAD(r.table_name, 13) || RPAD(r.action, 8) || RPAD(NVL(r.record_id, '-'), 8) ||
                           NVL(r.old_value, '') || CASE WHEN r.old_value IS NOT NULL THEN ' -> ' END || NVL(r.new_value, ''));
    END LOOP;
    IF l_n = 0 THEN DBMS_OUTPUT.PUT_LINE('No history yet.'); END IF;
  END show_history;

  PROCEDURE answer_question(p_number NUMBER) IS
  BEGIN
    pkg_security.require_role('ADMIN');
    CASE p_number
      WHEN 1 THEN
        DBMS_OUTPUT.PUT_LINE('Q1. Which airports find the most items? (top 10)');
        FOR r IN (SELECT city, SUM(item_count) AS n FROM v_items_by_airport GROUP BY city ORDER BY n DESC FETCH FIRST 10 ROWS ONLY) LOOP
          DBMS_OUTPUT.PUT_LINE(RPAD(r.city, 20) || r.n);
        END LOOP;
      WHEN 2 THEN
        DBMS_OUTPUT.PUT_LINE('Q2. Which categories are found most? (top 10)');
        FOR r IN (SELECT category, item_count, pct_of_all FROM v_items_by_category ORDER BY item_count DESC FETCH FIRST 10 ROWS ONLY) LOOP
          DBMS_OUTPUT.PUT_LINE(RPAD(r.category, 30) || RPAD(r.item_count, 8) || r.pct_of_all || '%');
        END LOOP;
      WHEN 3 THEN
        DBMS_OUTPUT.PUT_LINE('Q3. When are items found? (by weekday)');
        FOR r IN (SELECT weekday, item_count FROM v_items_by_weekday ORDER BY weekday_no) LOOP
          DBMS_OUTPUT.PUT_LINE(RPAD(r.weekday, 6) || r.item_count);
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('... and by month:');
        FOR r IN (SELECT found_month, item_count FROM v_items_by_month ORDER BY found_month) LOOP
          DBMS_OUTPUT.PUT_LINE(RPAD(r.found_month, 10) || r.item_count);
        END LOOP;
      WHEN 4 THEN
        DBMS_OUTPUT.PUT_LINE('Q4. Where are costly items found? (top 10 airports)');
        FOR r IN (SELECT city, SUM(costly_count) AS n FROM v_costly_items GROUP BY city ORDER BY n DESC FETCH FIRST 10 ROWS ONLY) LOOP
          DBMS_OUTPUT.PUT_LINE(RPAD(r.city, 20) || r.n);
        END LOOP;
      WHEN 5 THEN
        DBMS_OUTPUT.PUT_LINE('Q5. Categories found more at International than Domestic terminals (top 10)');
        FOR r IN (SELECT category, domestic_count, international_count, difference FROM v_terminal_compare
                   WHERE more_found_at = 'International' ORDER BY difference DESC FETCH FIRST 10 ROWS ONLY) LOOP
          DBMS_OUTPUT.PUT_LINE(RPAD(r.category, 30) || 'dom ' || RPAD(r.domestic_count, 7) || 'intl ' || RPAD(r.international_count, 7) || '+' || r.difference);
        END LOOP;
      ELSE
        RAISE_APPLICATION_ERROR(-20017, 'Choose a question number from 1 to 5.');
    END CASE;
  END answer_question;

  ----------------------------------------------------------------------------
  -- PREDICTION: items per airport for NEXT week, with 2 methods; the one with the
  -- smaller back-test error is marked is_best = 'Y'. The trigger trg_forecast_alert warns
  -- the admins when the best forecast is more than 120% of the airport's usual week.
  PROCEDURE run_forecast IS
    CURSOR c_fc IS
      SELECT airport_id, MAX(week_no) AS mx,
             AVG(CASE WHEN rn <= 4  THEN items END) AS ma,
             REGR_SLOPE(CASE WHEN rn <= 12 THEN items END, CASE WHEN rn <= 12 THEN week_no END)     AS slope,
             REGR_INTERCEPT(CASE WHEN rn <= 12 THEN items END, CASE WHEN rn <= 12 THEN week_no END) AS icpt
        FROM (SELECT w.*, ROW_NUMBER() OVER (PARTITION BY airport_id ORDER BY week_no DESC) AS rn
                FROM v_weekly_items w)
       GROUP BY airport_id;
    TYPE t_rows IS TABLE OF c_fc%ROWTYPE;
    TYPE t_fc   IS TABLE OF item_forecasts%ROWTYPE INDEX BY PLS_INTEGER;
    l_rows t_rows; l_fc t_fc; l_n PLS_INTEGER := 0;
    l_ma_mae NUMBER; l_lin_mae NUMBER; l_best VARCHAR2(15); l_next DATE; l_lin NUMBER;
  BEGIN
    pkg_security.require_role('ADMIN');
    SELECT MAX(CASE WHEN method = 'MOVING_AVG'   THEN mae END),
           MAX(CASE WHEN method = 'LINEAR_TREND' THEN mae END)
      INTO l_ma_mae, l_lin_mae FROM v_forecast_accuracy;
    IF l_ma_mae IS NULL OR l_lin_mae IS NULL THEN
      RAISE_APPLICATION_ERROR(-20015, 'Not enough weekly data to forecast (load data and create views first).');
    END IF;
    l_best := CASE WHEN l_lin_mae < l_ma_mae THEN 'LINEAR_TREND' ELSE 'MOVING_AVG' END;
    SELECT MAX(week_start) + 7 INTO l_next FROM v_weekly_items;
    DELETE FROM item_forecasts WHERE week_start = l_next;

    OPEN c_fc;
    FETCH c_fc BULK COLLECT INTO l_rows;                          -- BULK COLLECT
    CLOSE c_fc;
    FOR i IN 1 .. l_rows.COUNT LOOP
      l_lin := GREATEST(NVL(l_rows(i).icpt + l_rows(i).slope * (l_rows(i).mx + 1), l_rows(i).ma), 0);
      l_n := l_n + 1;
      l_fc(l_n).airport_id := l_rows(i).airport_id; l_fc(l_n).week_start := l_next;
      l_fc(l_n).method := 'MOVING_AVG'; l_fc(l_n).predicted_items := ROUND(l_rows(i).ma, 1);
      l_fc(l_n).is_best := CASE WHEN l_best = 'MOVING_AVG' THEN 'Y' ELSE 'N' END; l_fc(l_n).created_at := SYSDATE;
      l_n := l_n + 1;
      l_fc(l_n).airport_id := l_rows(i).airport_id; l_fc(l_n).week_start := l_next;
      l_fc(l_n).method := 'LINEAR_TREND'; l_fc(l_n).predicted_items := ROUND(l_lin, 1);
      l_fc(l_n).is_best := CASE WHEN l_best = 'LINEAR_TREND' THEN 'Y' ELSE 'N' END; l_fc(l_n).created_at := SYSDATE;
    END LOOP;
    FORALL i IN 1 .. l_n INSERT INTO item_forecasts VALUES l_fc(i);   -- FORALL (trigger warns admins)
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('=== FORECAST for week starting ' || TO_CHAR(l_next, 'DD-MM-YYYY') || ' ===');
    DBMS_OUTPUT.PUT_LINE('Back-test error (MAE, smaller = better): moving average ' || l_ma_mae || ' | linear trend ' || l_lin_mae);
    DBMS_OUTPUT.PUT_LINE('Best method: ' || l_best);
    DBMS_OUTPUT.PUT_LINE(RPAD('AIRPORT', 18) || RPAD('MOV.AVG', 9) || RPAD('TREND', 9) || RPAD('USUAL', 9) || 'WARNING');
    FOR r IN (SELECT a.city_name,
                     MAX(CASE WHEN f.method = 'MOVING_AVG'   THEN f.predicted_items END) AS ma,
                     MAX(CASE WHEN f.method = 'LINEAR_TREND' THEN f.predicted_items END) AS lin,
                     MAX(CASE WHEN f.is_best = 'Y' THEN f.predicted_items END)           AS best,
                     ROUND(MAX(av.avg_items), 1)                                         AS usual
                FROM item_forecasts f
                JOIN airports a ON a.airport_id = f.airport_id
                JOIN (SELECT airport_id, AVG(items) AS avg_items FROM v_weekly_items GROUP BY airport_id) av
                  ON av.airport_id = f.airport_id
               WHERE f.week_start = l_next
               GROUP BY a.city_name ORDER BY MAX(CASE WHEN f.is_best = 'Y' THEN f.predicted_items END) DESC) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.city_name, 18) || RPAD(r.ma, 9) || RPAD(r.lin, 9) || RPAD(r.usual, 9) ||
                           CASE WHEN r.usual > 0 AND r.best > r.usual * pkg_items.c_forecast_alert_factor
                                THEN '*** busier than usual - add staff' END);
    END LOOP;
  END run_forecast;
END pkg_admin;
/
SHOW ERRORS

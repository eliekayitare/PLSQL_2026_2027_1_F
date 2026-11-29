-- 19_forecast.sql 
INSERT INTO rule_parameters VALUES ('FORECAST_EXCLUDE_DATASET','4fa7b334-ce0d-4e88-aaae-2e0c138d049e',
  'Dataset left out of the forecast: no records after 2025-12-31');
INSERT INTO rule_parameters VALUES ('FORECAST_FROM','2023-01-01','First month used by the forecast');
INSERT INTO rule_parameters VALUES ('WARN_LOW_PCT','50','Warn if the last month is below this % of its forecast');
INSERT INTO rule_parameters VALUES ('WARN_HIGH_PCT','150','Warn if the last month is above this % of its forecast');
COMMIT;

-- Complete months only (the latest month is partial), without the excluded dataset
CREATE OR REPLACE VIEW v_monthly_series AS
SELECT TRUNC(s.event_date,'MM') month_start, COUNT(*) sightings
  FROM sightings s JOIN datasets d ON d.dataset_id = s.dataset_id
 WHERE d.dataset_key NOT IN (SELECT param_value FROM rule_parameters
                              WHERE param_name = 'FORECAST_EXCLUDE_DATASET')
   AND s.event_date >= (SELECT TO_DATE(param_value,'YYYY-MM-DD') FROM rule_parameters
                         WHERE param_name = 'FORECAST_FROM')
   AND TRUNC(s.event_date,'MM') < (SELECT TRUNC(MAX(event_date),'MM') FROM sightings)
 GROUP BY TRUNC(s.event_date,'MM');

-- Each month predicted from EARLIER months only; the last row is the month to come (actual NULL)
CREATE OR REPLACE VIEW v_forecast AS
WITH s AS (
  SELECT month_start, sightings FROM v_monthly_series
  UNION ALL
  SELECT ADD_MONTHS(MAX(month_start),1), NULL FROM v_monthly_series),
t AS (SELECT month_start, sightings, ROW_NUMBER() OVER (ORDER BY month_start) n FROM s)
SELECT month_start, sightings AS actual,
       ROUND(AVG(sightings) OVER (ORDER BY month_start ROWS BETWEEN 3 PRECEDING AND 1 PRECEDING)) AS f_moving_avg,
       GREATEST(0, ROUND(
         REGR_INTERCEPT(sightings, n) OVER (ORDER BY month_start ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING)
       + REGR_SLOPE(sightings, n)     OVER (ORDER BY month_start ROWS BETWEEN 24 PRECEDING AND 1 PRECEDING) * n)) AS f_trend
  FROM t;

-- Backtest over the last 6 complete months: mean absolute error per method
CREATE OR REPLACE VIEW v_forecast_accuracy AS
SELECT 'MOVING_AVG_3' method, ROUND(AVG(ABS(actual - f_moving_avg)),1) mae, COUNT(*) months
  FROM v_forecast
 WHERE actual IS NOT NULL AND f_moving_avg IS NOT NULL
   AND month_start > ADD_MONTHS((SELECT MAX(month_start) FROM v_monthly_series), -6)
UNION ALL
SELECT 'TREND_24', ROUND(AVG(ABS(actual - f_trend)),1), COUNT(*)
  FROM v_forecast
 WHERE actual IS NOT NULL AND f_trend IS NOT NULL
   AND month_start > ADD_MONTHS((SELECT MAX(month_start) FROM v_monthly_series), -6);

CREATE OR REPLACE PACKAGE pkg_forecast AS
  PROCEDURE show_forecast(p_username IN VARCHAR2);
END pkg_forecast;
/
CREATE OR REPLACE PACKAGE BODY pkg_forecast AS
  -- show_forecast: any ACTIVE user. Read-only. Prints next month's forecast from both methods,
  -- the backtest error of each, the better method, and a warning when the latest complete
  -- month is far from what that method predicted.
  PROCEDURE show_forecast(p_username IN VARCHAR2) IS
    l_role roles.role_name%TYPE;
    l_next DATE; l_n_ma NUMBER; l_n_tr NUMBER;
    l_last DATE; l_act NUMBER; l_l_ma NUMBER; l_l_tr NUMBER;
    l_mae_ma NUMBER; l_mae_tr NUMBER;
    l_best VARCHAR2(20); l_fc NUMBER; l_pct NUMBER; l_low NUMBER; l_high NUMBER;
  BEGIN
    l_role := pkg_security.get_role(p_username);
    SELECT month_start, f_moving_avg, f_trend INTO l_next, l_n_ma, l_n_tr
      FROM v_forecast WHERE actual IS NULL;
    SELECT month_start, actual, f_moving_avg, f_trend INTO l_last, l_act, l_l_ma, l_l_tr
      FROM v_forecast WHERE month_start = (SELECT MAX(month_start) FROM v_monthly_series);
    SELECT MAX(CASE WHEN method = 'MOVING_AVG_3' THEN mae END),
           MAX(CASE WHEN method = 'TREND_24'     THEN mae END)
      INTO l_mae_ma, l_mae_tr FROM v_forecast_accuracy;
    SELECT TO_NUMBER(MAX(CASE param_name WHEN 'WARN_LOW_PCT'  THEN param_value END)),
           TO_NUMBER(MAX(CASE param_name WHEN 'WARN_HIGH_PCT' THEN param_value END))
      INTO l_low, l_high FROM rule_parameters;

    IF l_mae_ma <= l_mae_tr THEN l_best := 'MOVING_AVG_3'; l_fc := l_l_ma;
    ELSE l_best := 'TREND_24'; l_fc := l_l_tr; END IF;

    DBMS_OUTPUT.PUT_LINE('=== FORECAST: monthly sightings (one dataset excluded, see rule_parameters) ===');
    DBMS_OUTPUT.PUT_LINE('Next month ' || TO_CHAR(l_next,'YYYY-MM') || ': moving average = ' || l_n_ma
                         || ', trend = ' || l_n_tr);
    DBMS_OUTPUT.PUT_LINE('Backtest error (6 months): moving average ' || l_mae_ma || ', trend ' || l_mae_tr);
    DBMS_OUTPUT.PUT_LINE('Better method: ' || l_best);
    l_pct := ROUND(100 * l_act / NULLIF(l_fc, 0));
    DBMS_OUTPUT.PUT_LINE('Last complete month ' || TO_CHAR(l_last,'YYYY-MM') || ': actual ' || l_act
                         || ', predicted ' || l_fc || ' (' || l_pct || '%)');
    IF l_pct < l_low OR l_pct > l_high THEN
      DBMS_OUTPUT.PUT_LINE('WARNING: sightings are outside ' || l_low || '-' || l_high
                           || '% of the forecast. Check data feeds and recent uploads.');
    ELSE
      DBMS_OUTPUT.PUT_LINE('OK: last month is within the expected range.');
    END IF;
  END show_forecast;
END pkg_forecast;
/
SELECT name, type, line, text FROM user_errors;   -- must be no rows
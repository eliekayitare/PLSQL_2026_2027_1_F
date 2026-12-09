-- 06_views.sql   RUN AS: lf_app  (after the data is loaded)
-- Views answer the 5 questions, feed the charts and the forecast, and are the ONLY
-- thing the AI user (ai_reader) is allowed to read.

-- Base view: one row per item with readable names (no personal data in it).
CREATE OR REPLACE VIEW v_found_items_info AS
SELECT f.item_code,
       f.date_found,
       TO_CHAR(f.date_found, 'YYYY-MM')                              AS found_month,
       TO_CHAR(f.date_found, 'DY', 'NLS_DATE_LANGUAGE=ENGLISH')      AS weekday,
       TRUNC(f.date_found) - TRUNC(f.date_found, 'IW') + 1           AS weekday_no,   -- 1=Mon ... 7=Sun
       a.city_name                                                   AS city,
       NVL(f.terminal, 'Unknown')                                    AS terminal,
       c.category_name                                               AS category,
       f.description,
       f.status,
       pkg_items.is_costly(f.category_id, f.description)             AS is_costly
  FROM found_items f
  JOIN airports a        ON a.airport_id  = f.airport_id
  JOIN item_categories c ON c.category_id = f.category_id;

-- Q1  Which airports find the most items, and in which terminal?
CREATE OR REPLACE VIEW v_items_by_airport AS
SELECT city, terminal, COUNT(*) AS item_count
  FROM v_found_items_info GROUP BY city, terminal;

-- Q2  Which categories are lost most, and what share of all items is each?
CREATE OR REPLACE VIEW v_items_by_category AS
SELECT category, COUNT(*) AS item_count,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS pct_of_all
  FROM v_found_items_info GROUP BY category;

-- Q3  When are most items found? (by month and by weekday)
CREATE OR REPLACE VIEW v_items_by_month AS
SELECT found_month, COUNT(*) AS item_count FROM v_found_items_info GROUP BY found_month;

CREATE OR REPLACE VIEW v_items_by_weekday AS
SELECT weekday_no, weekday, COUNT(*) AS item_count
  FROM v_found_items_info GROUP BY weekday_no, weekday;

-- Q4  Where and when are costly items (phones, gold, cash...) found?
CREATE OR REPLACE VIEW v_costly_items AS
SELECT city, found_month, category, COUNT(*) AS costly_count
  FROM v_found_items_info WHERE is_costly = 'Y'
 GROUP BY city, found_month, category;

-- Q5  Which categories are found more in International than Domestic terminals?
CREATE OR REPLACE VIEW v_terminal_compare AS
SELECT category,
       SUM(CASE WHEN terminal = 'Domestic'      THEN 1 ELSE 0 END) AS domestic_count,
       SUM(CASE WHEN terminal = 'International' THEN 1 ELSE 0 END) AS international_count,
       SUM(CASE WHEN terminal = 'International' THEN 1 ELSE 0 END)
     - SUM(CASE WHEN terminal = 'Domestic'      THEN 1 ELSE 0 END) AS difference,
       CASE WHEN SUM(CASE WHEN terminal = 'International' THEN 1 ELSE 0 END)
               > SUM(CASE WHEN terminal = 'Domestic'      THEN 1 ELSE 0 END) THEN 'International'
            WHEN SUM(CASE WHEN terminal = 'International' THEN 1 ELSE 0 END)
               < SUM(CASE WHEN terminal = 'Domestic'      THEN 1 ELSE 0 END) THEN 'Domestic'
            ELSE 'Equal' END AS more_found_at
  FROM v_found_items_info WHERE terminal IN ('Domestic', 'International')
 GROUP BY category;

-- PREDICTION data: items per airport per COMPLETE week (zero weeks included).
-- Only rows loaded from the AAI file are used, so demo items do not disturb the history.
CREATE OR REPLACE VIEW v_weekly_items AS
WITH b AS (
  SELECT TRUNC(MIN(date_found), 'IW') AS min_w, MIN(date_found) AS min_d, MAX(date_found) AS max_d
    FROM found_items WHERE recorded_by IS NULL),
w AS (
  SELECT b.min_w + 7 * (LEVEL - 1) AS week_start, b.min_d, b.max_d
    FROM b CONNECT BY LEVEL <= TRUNC((b.max_d - b.min_w) / 7) + 1),
cw AS (SELECT week_start FROM w WHERE week_start >= min_d AND week_start + 6 <= max_d),
ap AS (SELECT DISTINCT airport_id FROM found_items WHERE recorded_by IS NULL),
cnt AS (
  SELECT airport_id, TRUNC(date_found, 'IW') AS week_start, COUNT(*) AS items
    FROM found_items WHERE recorded_by IS NULL
   GROUP BY airport_id, TRUNC(date_found, 'IW'))
SELECT ap.airport_id, ai.city_name AS city, cw.week_start,
       NVL(cnt.items, 0) AS items,
       ROW_NUMBER() OVER (PARTITION BY ap.airport_id ORDER BY cw.week_start) AS week_no
  FROM ap
 CROSS JOIN cw
  JOIN airports ai ON ai.airport_id = ap.airport_id
  LEFT JOIN cnt ON cnt.airport_id = ap.airport_id AND cnt.week_start = cw.week_start;

-- BACK-TEST: for each of the last 4 weeks, predict it using ONLY earlier weeks, with 2 methods:
--   MOVING_AVG   = average of the previous 4 weeks
--   LINEAR_TREND = straight line fitted on the previous 12 weeks
CREATE OR REPLACE VIEW v_forecast_backtest AS
SELECT airport_id, city, week_start, items AS actual,
       ROUND(ma_pred, 1)                 AS ma_pred,
       ROUND(GREATEST(lin_raw, 0), 1)    AS lin_pred
  FROM (
    SELECT w.airport_id, w.city, w.week_start, w.items, w.week_no,
           AVG(w.items) OVER (PARTITION BY w.airport_id ORDER BY w.week_no
                              ROWS BETWEEN 4 PRECEDING AND 1 PRECEDING) AS ma_pred,
           REGR_INTERCEPT(w.items, w.week_no) OVER (PARTITION BY w.airport_id ORDER BY w.week_no
                              ROWS BETWEEN 12 PRECEDING AND 1 PRECEDING)
         + REGR_SLOPE(w.items, w.week_no) OVER (PARTITION BY w.airport_id ORDER BY w.week_no
                              ROWS BETWEEN 12 PRECEDING AND 1 PRECEDING) * w.week_no AS lin_raw,
           MAX(w.week_no) OVER (PARTITION BY w.airport_id) AS last_no
      FROM v_weekly_items w)
 WHERE week_no > last_no - 4 AND ma_pred IS NOT NULL AND lin_raw IS NOT NULL;

-- Accuracy = mean absolute error (MAE): smaller is better.
CREATE OR REPLACE VIEW v_forecast_accuracy AS
SELECT 'MOVING_AVG' AS method, ROUND(AVG(ABS(actual - ma_pred)), 2) AS mae, COUNT(*) AS n_tests
  FROM v_forecast_backtest
UNION ALL
SELECT 'LINEAR_TREND', ROUND(AVG(ABS(actual - lin_pred)), 2), COUNT(*)
  FROM v_forecast_backtest;

CREATE OR REPLACE VIEW v_forecasts AS
SELECT a.city_name AS city, f.week_start, f.method, f.predicted_items, f.is_best, f.created_at
  FROM item_forecasts f JOIN airports a ON a.airport_id = f.airport_id;

-- The AI user may read these views and NOTHING else.
GRANT SELECT ON v_found_items_info   TO ai_reader;
GRANT SELECT ON v_items_by_airport   TO ai_reader;
GRANT SELECT ON v_items_by_category  TO ai_reader;
GRANT SELECT ON v_items_by_month     TO ai_reader;
GRANT SELECT ON v_items_by_weekday   TO ai_reader;
GRANT SELECT ON v_costly_items       TO ai_reader;
GRANT SELECT ON v_terminal_compare   TO ai_reader;
GRANT SELECT ON v_weekly_items       TO ai_reader;
GRANT SELECT ON v_forecast_backtest  TO ai_reader;
GRANT SELECT ON v_forecast_accuracy  TO ai_reader;
GRANT SELECT ON v_forecasts          TO ai_reader;

-- Quick check
SELECT * FROM v_items_by_category ORDER BY item_count DESC FETCH FIRST 5 ROWS ONLY;

/* =====================================================================
   AgriTrack Rwanda - 21_pkg_forecast.sql
   Package PKG_FORECAST: predictions (requirement 11).

   1. Milk forecast - a straight-line trend (linear regression) through
      the 12 months of milk, continued for the next months.
        litres = a + b * month_number
        b = REGR_SLOPE (litres per month up or down)
        a = REGR_INTERCEPT
        R2 = REGR_R2: how well the straight line fits (0 = not at all, 1 = perfectly)

   2. Harvest estimate - "if a farmer in district X plants crop Y on
      Z m2, how much will they harvest?" from the yields of checked
      harvests (APPROVED or LOCKED): the middle value (median) and a
      usual range (25% - 75% of farmers). Uses the district when it has
      at least 10 harvests of that crop, otherwise all of Rwanda.

   3. Machine learning (needs 23_ml_tables.sql and web/ml/train_model.py)
      - model_scores        : both models' MAE, RMSE, R2 on train and test
      - actual_vs_predicted : test-set harvests, real kg vs predicted kg
      - harvest_features    : the model's input for one harvest (website)
      - save_prediction     : stores a prediction with MERGE (update or
                              insert, never a duplicate) and raises an
                              alert when the real kg is far from it

   Run as: AGRITRACK on XEPDB1  (F5) - after 12 and 23
   ===================================================================== */

CREATE OR REPLACE PACKAGE pkg_forecast AS

  -- actual months + trend + forecast for the next p_months
  FUNCTION milk_forecast (p_months IN NUMBER DEFAULT 6) RETURN SYS_REFCURSOR;

  -- one row: low / expected / high kg for a crop on an area
  FUNCTION harvest_estimate (p_district_id IN NUMBER,
                             p_crop_id     IN NUMBER,
                             p_area_sqm    IN NUMBER) RETURN SYS_REFCURSOR;

  -- ---------- machine learning ----------
  FUNCTION model_scores RETURN SYS_REFCURSOR;
  FUNCTION actual_vs_predicted RETURN SYS_REFCURSOR;
  FUNCTION harvest_features (p_harvest_id IN NUMBER) RETURN SYS_REFCURSOR;
  -- returns 'OK', 'TOO_HIGH' or 'TOO_LOW' (an alert is raised for the last two)
  FUNCTION save_prediction (p_harvest_id IN NUMBER, p_predicted_kg IN NUMBER) RETURN VARCHAR2;

END pkg_forecast;
/

CREATE OR REPLACE PACKAGE BODY pkg_forecast AS

  c_far CONSTANT NUMBER := 3;   -- "far" = more than 3 times, or less than a third of, the prediction

  c_readers CONSTANT VARCHAR2(40) := 'ADMIN,SUPERVISOR,ANALYST';

  -- ------------------------------------------------------------------
  FUNCTION milk_forecast (p_months IN NUMBER DEFAULT 6) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'see predictions');
    IF p_months NOT BETWEEN 1 AND 12 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'forecast between 1 and 12 months');
    END IF;

    OPEN c FOR
      WITH months AS (                       -- the real data, month by month
        SELECT milk_month,
               SUM(litres_month)                      AS litres,
               SUM(litres_sold)                       AS sold,
               ROW_NUMBER() OVER (ORDER BY milk_month) AS x
        FROM   milk_production
        GROUP  BY milk_month
      ),
      line AS (                              -- the straight line through them
        SELECT REGR_SLOPE(litres, x)     AS b,
               REGR_INTERCEPT(litres, x) AS a,
               REGR_R2(litres, x)        AS r2,
               REGR_SLOPE(sold, x)       AS b_sold,
               REGR_INTERCEPT(sold, x)   AS a_sold,
               MAX(x)                    AS last_x,
               MAX(milk_month)           AS last_month
        FROM   months
      ),
      ahead AS (                             -- 1, 2, ... p_months
        SELECT LEVEL AS k FROM dual CONNECT BY LEVEL <= p_months
      )
      SELECT m.milk_month                       AS month_date,
             TO_CHAR(m.milk_month, 'Mon YYYY')  AS month_label,
             'ACTUAL'                           AS kind,
             ROUND(m.litres)                    AS litres,
             ROUND(m.sold)                      AS litres_sold,
             ROUND(l.a + l.b * m.x)             AS trend,
             ROUND(l.b)                         AS litres_per_month,
             ROUND(l.r2, 2)                     AS r2
      FROM   months m CROSS JOIN line l
      UNION ALL
      SELECT ADD_MONTHS(l.last_month, f.k),
             TO_CHAR(ADD_MONTHS(l.last_month, f.k), 'Mon YYYY'),
             'FORECAST',
             ROUND(GREATEST(l.a + l.b * (l.last_x + f.k), 0)),
             ROUND(GREATEST(l.a_sold + l.b_sold * (l.last_x + f.k), 0)),
             ROUND(GREATEST(l.a + l.b * (l.last_x + f.k), 0)),
             ROUND(l.b),
             ROUND(l.r2, 2)
      FROM   line l CROSS JOIN ahead f
      ORDER  BY 1;
    RETURN c;
  END milk_forecast;

  -- ------------------------------------------------------------------
  FUNCTION harvest_estimate (p_district_id IN NUMBER,
                             p_crop_id     IN NUMBER,
                             p_area_sqm    IN NUMBER) RETURN SYS_REFCURSOR IS
    c           SYS_REFCURSOR;
    v_in_dist   NUMBER;
    v_use_dist  NUMBER;          -- NULL = use all of Rwanda
  BEGIN
    pkg_security.require_role(c_readers, 'see predictions');
    IF p_area_sqm IS NULL OR p_area_sqm <= 0 THEN
      pkg_errors.raise_error(pkg_errors.c_invalid_value, 'the area must be more than 0 m2');
    END IF;

    -- enough harvests of this crop in this district?
    SELECT COUNT(*) INTO v_in_dist
    FROM   harvest h
    JOIN   farm_plot p ON p.farm_plot_id = h.farm_plot_id
    JOIN   farmer    f ON f.farmer_id    = p.farmer_id
    JOIN   segment   s ON s.segment_id   = f.segment_id
    WHERE  h.crop_id = p_crop_id AND s.district_id = p_district_id
    AND    h.yield_t_ha > 0 AND h.status IN ('APPROVED', 'LOCKED');
    v_use_dist := CASE WHEN v_in_dist >= 10 THEN p_district_id END;

    -- the counts and percentiles in an inner query, the names added outside
    -- (names next to aggregates in one SELECT = ORA-00937)
    OPEN c FOR
      SELECT CASE WHEN v_use_dist IS NULL THEN 'all of Rwanda'
                  ELSE (SELECT district_name FROM district WHERE district_id = v_use_dist) END AS based_on,
             (SELECT crop_name FROM crop WHERE crop_id = p_crop_id)                          AS crop_name,
             a.harvests, a.median_yield_t_ha, a.low_kg, a.expected_kg, a.high_kg
      FROM  (SELECT COUNT(*)                                                                          AS harvests,
                    ROUND(PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY h.yield_t_ha), 2)             AS median_yield_t_ha,
                    -- kg = t/ha * m2 / 10
                    ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY h.yield_t_ha) * p_area_sqm / 10) AS low_kg,
                    ROUND(PERCENTILE_CONT(0.5)  WITHIN GROUP (ORDER BY h.yield_t_ha) * p_area_sqm / 10) AS expected_kg,
                    ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY h.yield_t_ha) * p_area_sqm / 10) AS high_kg
             FROM   harvest h
             JOIN   farm_plot p ON p.farm_plot_id = h.farm_plot_id
             JOIN   farmer    f ON f.farmer_id    = p.farmer_id
             JOIN   segment   s ON s.segment_id   = f.segment_id
             WHERE  h.crop_id = p_crop_id
             AND    (v_use_dist IS NULL OR s.district_id = v_use_dist)
             AND    h.yield_t_ha > 0
             AND    h.status IN ('APPROVED', 'LOCKED')) a;
    RETURN c;
  END harvest_estimate;

  -- ------------------------------------------------------------------
  -- MACHINE LEARNING
  -- ------------------------------------------------------------------
  FUNCTION model_scores RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'see predictions');
    OPEN c FOR
      SELECT model_id, model_name, chosen, train_rows, test_rows,
             mae_train, mae_test, rmse_train, rmse_test, r2_train, r2_test,
             TO_CHAR(trained_at, 'YYYY-MM-DD HH24:MI') AS trained
      FROM   model_run
      WHERE  model_id IN (SELECT MAX(model_id) FROM model_run GROUP BY model_name)  -- latest run of each model
      ORDER  BY chosen DESC, mae_test;
    RETURN c;
  END model_scores;

  FUNCTION actual_vs_predicted RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_role(c_readers, 'see predictions');
    OPEN c FOR
      SELECT * FROM (
        SELECT h.harvest_id, cr.crop_name, h.qty_kg AS actual_kg, p.predicted_kg
        FROM   harvest_prediction p
        JOIN   harvest h  ON h.harvest_id = p.harvest_id
        JOIN   crop    cr ON cr.crop_id   = h.crop_id
        WHERE  p.in_test_set = 'Y' AND h.qty_kg > 0
        ORDER  BY ORA_HASH(h.harvest_id)          -- a fixed sample of the test set
      )
      FETCH FIRST 400 ROWS ONLY;
    RETURN c;
  END actual_vs_predicted;

  FUNCTION harvest_features (p_harvest_id IN NUMBER) RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR SELECT * FROM v_ml_harvest WHERE harvest_id = p_harvest_id;
    RETURN c;
  END harvest_features;

  FUNCTION save_prediction (p_harvest_id IN NUMBER, p_predicted_kg IN NUMBER) RETURN VARCHAR2 IS
    v_model  model_run.model_id%TYPE;
    v_actual harvest.qty_kg%TYPE;
    v_result VARCHAR2(10) := 'OK';
  BEGIN
    pkg_security.require_login;
    SELECT MAX(model_id) INTO v_model FROM model_run WHERE chosen = 'Y';
    IF v_model IS NULL THEN
      pkg_errors.raise_error(pkg_errors.c_not_found, 'no trained model yet: run web/ml/train_model.py');
    END IF;

    -- idempotent: run it twice, still one prediction per harvest
    MERGE INTO harvest_prediction t
    USING (SELECT p_harvest_id AS harvest_id FROM dual) s
    ON (t.harvest_id = s.harvest_id)
    WHEN MATCHED THEN
      UPDATE SET t.predicted_kg = ROUND(p_predicted_kg, 2), t.model_id = v_model,
                 t.in_test_set = 'N', t.predicted_at = SYSTIMESTAMP
    WHEN NOT MATCHED THEN
      INSERT (harvest_id, model_id, predicted_kg, in_test_set)
      VALUES (p_harvest_id, v_model, ROUND(p_predicted_kg, 2), 'N');

    -- the model in use: warn when the real kg is far from the prediction
    SELECT qty_kg INTO v_actual FROM harvest WHERE harvest_id = p_harvest_id;
    IF v_actual IS NOT NULL AND p_predicted_kg >= 10 THEN
      IF v_actual > p_predicted_kg * c_far THEN
        v_result := 'TOO_HIGH';
      ELSIF v_actual < p_predicted_kg / c_far THEN
        v_result := 'TOO_LOW';
      END IF;
      IF v_result <> 'OK' THEN
        pkg_etl.add_alert('HARVEST', 'harvest_id=' || p_harvest_id, 'P1',
                          'Real harvest ' || TO_CHAR(v_actual, 'FM999,999,990') || ' kg vs predicted ' ||
                          TO_CHAR(p_predicted_kg, 'FM999,999,990') || ' kg (' ||
                          CASE v_result WHEN 'TOO_HIGH' THEN 'more than 3 times' ELSE 'less than a third' END ||
                          ') - please check');
      END IF;
    END IF;
    COMMIT;
    RETURN v_result;
  END save_prediction;

END pkg_forecast;
/

SHOW ERRORS PACKAGE BODY pkg_forecast

GRANT EXECUTE ON pkg_forecast TO agritrack_web;

-- ---------------------------------------------------------------------
-- Quick test: the milk forecast, as aline (ANALYST) would see it
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  c SYS_REFCURSOR;
  v_d DATE; v_lab VARCHAR2(20); v_kind VARCHAR2(10); v_l NUMBER; v_s NUMBER; v_t NUMBER; v_b NUMBER; v_r2 NUMBER;
BEGIN
  pkg_security.login('aline', 'Analyst#2026');
  c := pkg_forecast.milk_forecast(6);
  LOOP
    FETCH c INTO v_d, v_lab, v_kind, v_l, v_s, v_t, v_b, v_r2;
    EXIT WHEN c%NOTFOUND;
    DBMS_OUTPUT.PUT_LINE(RPAD(v_lab, 10) || RPAD(v_kind, 10) || LPAD(v_l, 10) || ' L');
  END LOOP;
  CLOSE c;
  DBMS_OUTPUT.PUT_LINE('Trend: ' || v_b || ' litres per month, R2 = ' || v_r2);
  pkg_security.logout;
END;
/
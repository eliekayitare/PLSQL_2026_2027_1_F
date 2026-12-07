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

   Run as: AGRITRACK on XEPDB1  (F5) - after 12
   ===================================================================== */

CREATE OR REPLACE PACKAGE pkg_forecast AS

  -- actual months + trend + forecast for the next p_months
  FUNCTION milk_forecast (p_months IN NUMBER DEFAULT 6) RETURN SYS_REFCURSOR;

  -- one row: low / expected / high kg for a crop on an area
  FUNCTION harvest_estimate (p_district_id IN NUMBER,
                             p_crop_id     IN NUMBER,
                             p_area_sqm    IN NUMBER) RETURN SYS_REFCURSOR;

END pkg_forecast;
/

CREATE OR REPLACE PACKAGE BODY pkg_forecast AS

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

    OPEN c FOR
      SELECT CASE WHEN v_use_dist IS NULL THEN 'all of Rwanda'
                  ELSE (SELECT district_name FROM district WHERE district_id = v_use_dist) END AS based_on,
             (SELECT crop_name FROM crop WHERE crop_id = p_crop_id)                          AS crop_name,
             COUNT(*)                                                                         AS harvests,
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
      AND    h.status IN ('APPROVED', 'LOCKED');
    RETURN c;
  END harvest_estimate;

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
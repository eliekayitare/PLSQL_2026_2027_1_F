/* =====================================================================
   AgriTrack Rwanda - 17_pkg_reports.sql
   Package PKG_REPORTS: the numbers behind the graphs (requirement 10).
   Each function returns a SYS_REFCURSOR (a "result set") that the
   website reads and draws as a graph. Every report first checks that
   someone is logged in; any role may read reports.
   Note: these are totals of the SURVEYED farms and households
   (sample data), not national totals.
   ===================================================================== */

CREATE OR REPLACE PACKAGE pkg_reports AS

  -- headline numbers for the top of the page
  FUNCTION summary              RETURN SYS_REFCURSOR;
  -- crops: harvest, farmers and yield per crop (top 10 by tonnes)
  FUNCTION top_crops            RETURN SYS_REFCURSOR;
  -- districts: harvest per district (all 30)
  FUNCTION harvest_by_district  RETURN SYS_REFCURSOR;
  -- what farmers do with their harvest: sold, eaten, stored, lost ...
  FUNCTION harvest_use_shares   RETURN SYS_REFCURSOR;
  -- crops that lose the biggest share of their harvest
  FUNCTION loss_by_crop         RETURN SYS_REFCURSOR;
  -- women and men farmers compared
  FUNCTION farmers_by_sex       RETURN SYS_REFCURSOR;
  -- animals kept, per species
  FUNCTION livestock_by_species RETURN SYS_REFCURSOR;
  -- milk produced and sold, month by month
  FUNCTION milk_by_month        RETURN SYS_REFCURSOR;

END pkg_reports;
/

CREATE OR REPLACE PACKAGE BODY pkg_reports AS

  -- ------------------------------------------------------------------
  FUNCTION summary RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT (SELECT COUNT(*) FROM farmer)                          AS farmers,
             (SELECT COUNT(*) FROM farm_plot)                       AS plots,
             (SELECT ROUND(SUM(qty_kg) / 1000) FROM harvest)        AS harvest_tonnes,
             (SELECT COUNT(DISTINCT crop_id) FROM harvest)          AS crops,
             (SELECT COUNT(*) FROM household)                       AS households,
             (SELECT SUM(males + females) FROM livestock)           AS animals,
             (SELECT ROUND(SUM(litres_month)) FROM milk_production) AS milk_litres,
             (SELECT COUNT(*) FROM data_alert WHERE status = 'OPEN') AS open_alerts
      FROM   dual;
    RETURN c;
  END summary;

  -- ------------------------------------------------------------------
  FUNCTION top_crops RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT c.crop_name,
             ROUND(SUM(h.qty_kg) / 1000, 1)         AS tonnes,
             COUNT(DISTINCT p.farmer_id)            AS farmers,
             ROUND(MEDIAN(h.yield_t_ha), 2)         AS median_yield_t_ha
      FROM   harvest   h
      JOIN   crop      c ON c.crop_id      = h.crop_id
      JOIN   farm_plot p ON p.farm_plot_id = h.farm_plot_id
      WHERE  h.qty_kg IS NOT NULL
      GROUP  BY c.crop_name
      ORDER  BY tonnes DESC
      FETCH  FIRST 10 ROWS ONLY;
    RETURN c;
  END top_crops;

  -- ------------------------------------------------------------------
  FUNCTION harvest_by_district RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT d.district_name,
             pr.province_name,
             COUNT(DISTINCT f.farmer_id)            AS farmers,
             ROUND(NVL(SUM(h.qty_kg), 0) / 1000, 1) AS tonnes
      FROM   district  d
      JOIN   province  pr ON pr.province_id = d.province_id
      LEFT   JOIN segment   s ON s.district_id  = d.district_id
      LEFT   JOIN farmer    f ON f.segment_id   = s.segment_id
      LEFT   JOIN farm_plot p ON p.farmer_id    = f.farmer_id
      LEFT   JOIN harvest   h ON h.farm_plot_id = p.farm_plot_id
      GROUP  BY d.district_name, pr.province_name
      ORDER  BY tonnes DESC;
    RETURN c;
  END harvest_by_district;

  -- ------------------------------------------------------------------
  FUNCTION harvest_use_shares RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT use_name, ROUND(kg / NULLIF(SUM(kg) OVER (), 0) * 100, 1) AS pct, ROUND(kg / 1000) AS tonnes
      FROM  (SELECT SUM(sold_kg)      AS sold,
                    SUM(consumed_kg)  AS eaten,
                    SUM(stored_kg)    AS stored,
                    SUM(seed_kg)      AS seed,
                    SUM(fodder_kg)    AS fodder,
                    SUM(lost_kg)      AS lost,
                    SUM(gift_kg + exchanged_kg + wage_kg + rent_kg + other_use_kg) AS other
             FROM   harvest_use)
      UNPIVOT (kg FOR use_name IN (sold   AS 'Sold',
                                   eaten  AS 'Eaten at home',
                                   stored AS 'Stored',
                                   seed   AS 'Kept as seed',
                                   fodder AS 'Animal fodder',
                                   lost   AS 'Lost',
                                   other  AS 'Gifts, wages and other'))
      ORDER  BY kg DESC;
    RETURN c;
  END harvest_use_shares;

  -- ------------------------------------------------------------------
  FUNCTION loss_by_crop RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT c.crop_name,
             ROUND(SUM(u.lost_kg) / NULLIF(SUM(u.total_kg), 0) * 100, 1) AS loss_pct,
             COUNT(*)                                                   AS farmers
      FROM   harvest_use u
      JOIN   crop        c ON c.crop_id = u.crop_id
      GROUP  BY c.crop_name
      HAVING COUNT(*) >= 100                 -- only crops grown by many farmers
      ORDER  BY loss_pct DESC
      FETCH  FIRST 10 ROWS ONLY;
    RETURN c;
  END loss_by_crop;

  -- ------------------------------------------------------------------
  FUNCTION farmers_by_sex RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT CASE f.sex WHEN 'F' THEN 'Women' ELSE 'Men' END        AS sex,
             COUNT(DISTINCT f.farmer_id)                            AS farmers,
             ROUND(AVG(f.total_harvest_kg))                         AS avg_harvest_kg,
             ROUND(SUM(u.sold_kg) / NULLIF(SUM(u.total_kg), 0) * 100, 1) AS sold_pct
      FROM   farmer f
      LEFT   JOIN harvest_use u ON u.farmer_id = f.farmer_id
      WHERE  f.sex IS NOT NULL
      AND    f.farmer_type = 'Small scale - individual'   -- compare like with like
      GROUP  BY f.sex
      ORDER  BY 1 DESC;
    RETURN c;
  END farmers_by_sex;

  -- ------------------------------------------------------------------
  FUNCTION livestock_by_species RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT a.species,
             SUM(l.males + l.females)        AS animals,
             COUNT(DISTINCT l.household_id)  AS households
      FROM   livestock   l
      JOIN   animal_type a ON a.animal_type_id = l.animal_type_id
      GROUP  BY a.species
      HAVING SUM(l.males + l.females) > 0
      ORDER  BY animals DESC;
    RETURN c;
  END livestock_by_species;

  -- ------------------------------------------------------------------
  FUNCTION milk_by_month RETURN SYS_REFCURSOR IS
    c SYS_REFCURSOR;
  BEGIN
    pkg_security.require_login;
    OPEN c FOR
      SELECT TO_CHAR(milk_month, 'Mon YYYY')  AS month_label,
             ROUND(SUM(litres_month))         AS litres,
             ROUND(SUM(litres_sold))          AS litres_sold,
             COUNT(DISTINCT household_id)     AS households
      FROM   milk_production
      GROUP  BY milk_month
      ORDER  BY milk_month;
    RETURN c;
  END milk_by_month;

END pkg_reports;
/

SHOW ERRORS PACKAGE BODY pkg_reports

-- the website account may run the reports (the owner can give this right)
GRANT EXECUTE ON pkg_reports TO agritrack_web;

-- ---------------------------------------------------------------------
-- Quick test: log in, read one report, log out
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
DECLARE
  c       SYS_REFCURSOR;
  v_crop  VARCHAR2(80);
  v_t     NUMBER;
  v_f     NUMBER;
  v_y     NUMBER;
BEGIN
  pkg_security.login('aline', 'Analyst#2026');
  c := pkg_reports.top_crops;
  DBMS_OUTPUT.PUT_LINE('Top crops (tonnes, farmers, median yield t/ha):');
  LOOP
    FETCH c INTO v_crop, v_t, v_f, v_y;
    EXIT WHEN c%NOTFOUND;
    DBMS_OUTPUT.PUT_LINE('  ' || RPAD(v_crop, 28) || LPAD(v_t, 10) || LPAD(v_f, 8) || LPAD(v_y, 8));
  END LOOP;
  CLOSE c;
  pkg_security.logout;
END;
/
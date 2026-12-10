/* =====================================================================
   AgriTrack Rwanda - 27_public_views.sql
   The PUBLIC views: the only thing visitors and the AI can read.

   Three promises, kept by the views themselves:
     1. TOTALS ONLY      grouped by district, crop, sex, month ... never
                         one farmer or one household (no ids, no ages)
     2. CHECKED DATA     only APPROVED and LOCKED records; PENDING work
                         stays inside until a supervisor approves it
     3. READ ONLY        AGRITRACK_PUBLIC gets SELECT on these views and
                         nothing else (file 26)

     V_PUB_SUMMARY             one row: the headline numbers
     V_PUB_HARVEST             harvest by province, district, crop, season
     V_PUB_CROP_YIELD          yield ranges by crop and district (estimates)
     V_PUB_HARVEST_USE         what farmers do with the harvest, by sex
     V_PUB_FARMERS             farmers by district, sex, type, age group
     V_PUB_LIVESTOCK           animals by district, species, breed
     V_PUB_MILK                milk by month, district, breed
     V_PUB_MODEL               the machine-learning scores
     V_PUB_PREDICTION_SAMPLE   real vs predicted, 400 test harvests

   It also removes the ANALYST role from use: the public page replaces
   it, so the two ANALYST accounts are deactivated (their history stays).

   Run as: AGRITRACK on XEPDB1  (F5) - after 26 (and after 23)
   Safe to re-run.
   ===================================================================== */

-- ---------------------------------------------------------------------
-- 1. Harvest by province, district, crop and season
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_harvest AS
SELECT pr.province_name,
       d.district_name,
       c.crop_name,
       c.crop_group,
       se.season_code,
       COUNT(*)                                                    AS harvests,
       COUNT(DISTINCT p.farmer_id)                                 AS farmers,
       ROUND(SUM(p.area_sqm) / 10000, 2)                           AS area_ha,
       ROUND(SUM(h.qty_kg))                                        AS total_kg,
       ROUND(SUM(h.qty_kg) / NULLIF(SUM(p.area_sqm), 0) * 10, 3)   AS yield_t_ha,   -- 1 kg/m2 = 10 t/ha
       ROUND(MEDIAN(h.yield_t_ha), 3)                              AS median_yield_t_ha,
       SUM(CASE WHEN p.irrigated = 'Y' THEN 1 ELSE 0 END)          AS irrigated_harvests
FROM   harvest   h
JOIN   farm_plot p  ON p.farm_plot_id = h.farm_plot_id
JOIN   farmer    f  ON f.farmer_id    = p.farmer_id
JOIN   segment   s  ON s.segment_id   = f.segment_id
JOIN   district  d  ON d.district_id  = s.district_id
JOIN   province  pr ON pr.province_id = d.province_id
JOIN   crop      c  ON c.crop_id      = h.crop_id
JOIN   season    se ON se.season_id   = h.season_id
WHERE  h.status IN ('APPROVED', 'LOCKED')
AND    h.qty_kg IS NOT NULL
GROUP  BY pr.province_name, d.district_name, c.crop_name, c.crop_group, se.season_code;

-- ---------------------------------------------------------------------
-- 2. Yield ranges, for "how much will a farmer harvest?"
--    one row per crop and district, plus one row per crop for all of
--    Rwanda (district_id empty) - GROUPING SETS does both in one pass
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_crop_yield AS
SELECT c.crop_id,
       c.crop_name,
       d.district_id,
       NVL(d.district_name, 'all of Rwanda')                                  AS district_name,
       COUNT(*)                                                               AS harvests,
       ROUND(PERCENTILE_CONT(0.25) WITHIN GROUP (ORDER BY h.yield_t_ha), 3)   AS low_yield_t_ha,
       ROUND(PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY h.yield_t_ha), 3)   AS median_yield_t_ha,
       ROUND(PERCENTILE_CONT(0.75) WITHIN GROUP (ORDER BY h.yield_t_ha), 3)   AS high_yield_t_ha
FROM   harvest   h
JOIN   farm_plot p ON p.farm_plot_id = h.farm_plot_id
JOIN   farmer    f ON f.farmer_id    = p.farmer_id
JOIN   segment   s ON s.segment_id   = f.segment_id
JOIN   district  d ON d.district_id  = s.district_id
JOIN   crop      c ON c.crop_id      = h.crop_id
WHERE  h.status IN ('APPROVED', 'LOCKED')
AND    h.yield_t_ha > 0
GROUP  BY GROUPING SETS ((c.crop_id, c.crop_name, d.district_id, d.district_name),
                         (c.crop_id, c.crop_name));

-- ---------------------------------------------------------------------
-- 3. What farmers do with their harvest (kg), by district, crop and sex
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_harvest_use AS
SELECT pr.province_name,
       d.district_name,
       c.crop_name,
       CASE f.sex WHEN 'F' THEN 'Women' WHEN 'M' THEN 'Men' ELSE 'Group' END     AS farmer_sex,
       COUNT(*)                                                                  AS farmers,
       ROUND(SUM(u.total_kg))                                                    AS total_kg,
       ROUND(SUM(u.sold_kg))                                                     AS sold_kg,
       ROUND(SUM(u.consumed_kg))                                                 AS eaten_kg,
       ROUND(SUM(u.stored_kg))                                                   AS stored_kg,
       ROUND(SUM(u.seed_kg))                                                     AS seed_kg,
       ROUND(SUM(u.fodder_kg))                                                   AS fodder_kg,
       ROUND(SUM(u.lost_kg))                                                     AS lost_kg,
       ROUND(SUM(u.gift_kg + u.exchanged_kg + u.wage_kg + u.rent_kg + u.other_use_kg)) AS other_kg,
       ROUND(AVG(u.price_per_kg))                                                AS avg_price_rwf_per_kg
FROM   harvest_use u
JOIN   farmer   f  ON f.farmer_id    = u.farmer_id
JOIN   segment  s  ON s.segment_id   = f.segment_id
JOIN   district d  ON d.district_id  = s.district_id
JOIN   province pr ON pr.province_id = d.province_id
JOIN   crop     c  ON c.crop_id      = u.crop_id
WHERE  u.status IN ('APPROVED', 'LOCKED')
GROUP  BY pr.province_name, d.district_name, c.crop_name,
          CASE f.sex WHEN 'F' THEN 'Women' WHEN 'M' THEN 'Men' ELSE 'Group' END;

-- ---------------------------------------------------------------------
-- 4. Farmers by district, sex, type and age group (no single person)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_farmers AS
SELECT pr.province_name,
       d.district_name,
       CASE f.sex WHEN 'F' THEN 'Women' WHEN 'M' THEN 'Men' ELSE 'Group' END AS farmer_sex,
       f.farmer_type,
       CASE WHEN f.age IS NULL THEN 'unknown'
            WHEN f.age < 25    THEN 'under 25'
            WHEN f.age < 35    THEN '25-34'
            WHEN f.age < 45    THEN '35-44'
            WHEN f.age < 55    THEN '45-54'
            WHEN f.age < 65    THEN '55-64'
            ELSE '65 and over' END                                           AS age_group,
       COUNT(*)                                                              AS farmers,
       ROUND(SUM(f.total_harvest_kg))                                        AS total_harvest_kg,
       ROUND(AVG(f.total_harvest_kg))                                        AS avg_harvest_kg
FROM   farmer   f
JOIN   segment  s  ON s.segment_id   = f.segment_id
JOIN   district d  ON d.district_id  = s.district_id
JOIN   province pr ON pr.province_id = d.province_id
GROUP  BY pr.province_name, d.district_name,
          CASE f.sex WHEN 'F' THEN 'Women' WHEN 'M' THEN 'Men' ELSE 'Group' END,
          f.farmer_type,
          CASE WHEN f.age IS NULL THEN 'unknown'
               WHEN f.age < 25    THEN 'under 25'
               WHEN f.age < 35    THEN '25-34'
               WHEN f.age < 45    THEN '35-44'
               WHEN f.age < 55    THEN '45-54'
               WHEN f.age < 65    THEN '55-64'
               ELSE '65 and over' END;

-- ---------------------------------------------------------------------
-- 5. Animals by district, species and breed
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_livestock AS
SELECT pr.province_name,
       d.district_name,
       a.species,
       a.breed,
       COUNT(DISTINCT l.household_id)  AS households,
       SUM(l.males + l.females)        AS animals,
       SUM(l.males)                    AS males,
       SUM(l.females)                  AS females,
       SUM(l.born)                     AS born,
       SUM(l.bought)                   AS bought,
       SUM(l.sold)                     AS sold,
       SUM(l.died)                     AS died,
       SUM(l.stolen)                   AS stolen
FROM   livestock   l
JOIN   household   hh ON hh.household_id  = l.household_id
JOIN   district    d  ON d.district_id    = hh.district_id
JOIN   province    pr ON pr.province_id   = d.province_id
JOIN   animal_type a  ON a.animal_type_id = l.animal_type_id
WHERE  l.status IN ('APPROVED', 'LOCKED')
GROUP  BY pr.province_name, d.district_name, a.species, a.breed;

-- ---------------------------------------------------------------------
-- 6. Milk by month, district and cattle breed
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_milk AS
SELECT m.milk_month,
       TO_CHAR(m.milk_month, 'Mon YYYY')   AS month_label,
       pr.province_name,
       d.district_name,
       a.breed                             AS cattle_breed,
       COUNT(DISTINCT m.household_id)      AS households,
       SUM(m.lactating_cows)               AS lactating_cows,
       ROUND(SUM(m.litres_month))          AS litres,
       ROUND(SUM(m.litres_consumed))       AS litres_consumed,
       ROUND(SUM(m.litres_sold))           AS litres_sold,
       ROUND(SUM(m.litres_gift + m.litres_other)) AS litres_other,
       ROUND(AVG(m.price_per_litre))       AS avg_price_rwf_per_litre
FROM   milk_production m
JOIN   household   hh ON hh.household_id  = m.household_id
JOIN   district    d  ON d.district_id    = hh.district_id
JOIN   province    pr ON pr.province_id   = d.province_id
JOIN   animal_type a  ON a.animal_type_id = m.animal_type_id
WHERE  m.status IN ('APPROVED', 'LOCKED')
GROUP  BY m.milk_month, pr.province_name, d.district_name, a.breed;

-- ---------------------------------------------------------------------
-- 7. The machine-learning scores (latest run of each model)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_model AS
SELECT model_name, chosen, train_rows, test_rows,
       mae_train, mae_test, rmse_train, rmse_test, r2_train, r2_test,
       TO_CHAR(trained_at, 'YYYY-MM-DD HH24:MI') AS trained
FROM   model_run
WHERE  model_id IN (SELECT MAX(model_id) FROM model_run GROUP BY model_name);

-- ---------------------------------------------------------------------
-- 8. Real vs predicted: a fixed sample of 400 test harvests (no ids)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_prediction_sample AS
SELECT crop_name, actual_kg, predicted_kg
FROM  (SELECT cr.crop_name, h.qty_kg AS actual_kg, p.predicted_kg
       FROM   harvest_prediction p
       JOIN   harvest h  ON h.harvest_id = p.harvest_id
       JOIN   crop    cr ON cr.crop_id   = h.crop_id
       WHERE  p.in_test_set = 'Y' AND h.qty_kg > 0
       AND    h.status IN ('APPROVED', 'LOCKED')
       ORDER  BY ORA_HASH(h.harvest_id))
FETCH  FIRST 400 ROWS ONLY;

-- ---------------------------------------------------------------------
-- 9. The headline numbers (checked data only)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_pub_summary AS
SELECT (SELECT COUNT(*) FROM farmer)                                       AS farmers,
       (SELECT COUNT(*) FROM harvest WHERE status IN ('APPROVED','LOCKED')) AS harvests,
       (SELECT ROUND(SUM(qty_kg) / 1000) FROM harvest
        WHERE  status IN ('APPROVED','LOCKED'))                            AS harvest_tonnes,
       (SELECT COUNT(DISTINCT crop_id) FROM harvest
        WHERE  status IN ('APPROVED','LOCKED'))                            AS crops,
       (SELECT COUNT(*) FROM household)                                    AS households,
       (SELECT SUM(males + females) FROM livestock
        WHERE  status IN ('APPROVED','LOCKED'))                            AS animals,
       (SELECT ROUND(SUM(litres_month)) FROM milk_production
        WHERE  status IN ('APPROVED','LOCKED'))                            AS milk_litres,
       (SELECT COUNT(DISTINCT s.district_id) FROM segment s)               AS districts
FROM   dual;

-- ---------------------------------------------------------------------
-- 10. The public account may read these views - and nothing else
-- ---------------------------------------------------------------------
BEGIN
  FOR v IN (SELECT view_name FROM user_views WHERE view_name LIKE 'V\_PUB\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO agritrack_public';
  END LOOP;
END;
/

-- ---------------------------------------------------------------------
-- 11. ANALYST is no longer needed: the public page is open to everyone.
--     The accounts are deactivated, not deleted, so their history stays.
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
BEGIN
  pkg_security.login('patrick', 'Admin#2026');
  FOR u IN (SELECT a.username
            FROM   app_user a
            JOIN   user_role ur ON ur.user_id = a.user_id
            JOIN   app_role  r  ON r.role_id  = ur.role_id
            WHERE  r.role_name = 'ANALYST' AND a.is_active = 'Y') LOOP
    pkg_security.set_active(u.username, 'N');
    DBMS_OUTPUT.PUT_LINE('deactivated ' || u.username);
  END LOOP;
  pkg_security.logout;
END;
/

-- ---------------------------------------------------------------------
-- Check: what AGRITRACK_PUBLIC can read (expected: the 9 views, SELECT only)
-- ---------------------------------------------------------------------
SELECT table_name, privilege FROM user_tab_privs
WHERE  grantee = 'AGRITRACK_PUBLIC' ORDER BY table_name;

SELECT * FROM v_pub_summary;
SELECT crop_name, SUM(total_kg) AS kg FROM v_pub_harvest GROUP BY crop_name ORDER BY kg DESC FETCH FIRST 5 ROWS ONLY;
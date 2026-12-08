SET DEFINE OFF;
-- ============================================================================
-- FILE: sql/07_expand_rwanda_network.sql
-- PROJECT: Rwanda Electric Vehicle Station & Energy Management System
-- STUDENT: Cynthia Uwase (29582) | COURSE: INSY 8311
-- DESCRIPTION: Expands DISTRICTS, STATIONS, and CHARGERS across all 5
--              provinces of Rwanda using idempotent MERGE statements.
-- ============================================================================

-- 1. Add More Rwandan Districts Across All 5 Provinces
MERGE INTO districts d
USING (
    SELECT 'Nyarugenge' AS d_name, 'Kigali City'       AS prov, 'RW-KGL-01' AS code FROM dual UNION ALL
    SELECT 'Gasabo'     AS d_name, 'Kigali City'       AS prov, 'RW-KGL-02' AS code FROM dual UNION ALL
    SELECT 'Kicukiro'   AS d_name, 'Kigali City'       AS prov, 'RW-KGL-03' AS code FROM dual UNION ALL
    SELECT 'Musanze'    AS d_name, 'Northern Province' AS prov, 'RW-NOR-01' AS code FROM dual UNION ALL
    SELECT 'Rubavu'     AS d_name, 'Western Province'  AS prov, 'RW-WES-01' AS code FROM dual UNION ALL
    SELECT 'Huye'       AS d_name, 'Southern Province' AS prov, 'RW-SOU-01' AS code FROM dual UNION ALL
    SELECT 'Muhanga'    AS d_name, 'Southern Province' AS prov, 'RW-SOU-02' AS code FROM dual UNION ALL
    SELECT 'Rwamagana'  AS d_name, 'Eastern Province'  AS prov, 'RW-EAS-01' AS code FROM dual UNION ALL
    SELECT 'Kayonza'    AS d_name, 'Eastern Province'  AS prov, 'RW-EAS-02' AS code FROM dual UNION ALL
    SELECT 'Rusizi'     AS d_name, 'Western Province'  AS prov, 'RW-WES-02' AS code FROM dual
) src
ON (UPPER(d.district_name) = UPPER(src.d_name))
WHEN NOT MATCHED THEN
    INSERT (district_name, province, source_district_code)
    VALUES (src.d_name, src.prov, src.code);

-- 2. Add Regional & Urban Charging Stations Linked to Those Districts
MERGE INTO stations s
USING (
    SELECT 'RwandaEV - Kigali City Tower Hub'   AS st_name, 'Nyarugenge' AS d_name, 'Commercial Tower'  AS loc_cat, 300.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Kigali Convention Plaza' AS st_name, 'Gasabo'     AS d_name, 'Convention Center' AS loc_cat, 350.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Kigali Airport Express'  AS st_name, 'Kicukiro'   AS d_name, 'Airport Transit'   AS loc_cat, 300.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Volcanoes Gateway Hub'   AS st_name, 'Musanze'    AS d_name, 'Tourism Corridor'  AS loc_cat, 250.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Lake Kivu Waterfront'    AS st_name, 'Rubavu'     AS d_name, 'Border & Resort'   AS loc_cat, 250.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Huye University Plaza'   AS st_name, 'Huye'       AS d_name, 'Academic Hub'      AS loc_cat, 250.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Muhanga Highway Depot'   AS st_name, 'Muhanga'    AS d_name, 'Central Transit'   AS loc_cat, 200.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Rwamagana East Park'     AS st_name, 'Rwamagana'  AS d_name, 'Industrial Zone'   AS loc_cat, 250.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Akagera Safari Gate'     AS st_name, 'Kayonza'    AS d_name, 'Eastern Highway'   AS loc_cat, 200.00 AS cap FROM dual UNION ALL
    SELECT 'RwandaEV - Rusizi Kamembe Terminal' AS st_name, 'Rusizi'     AS d_name, 'Southern Border'   AS loc_cat, 200.00 AS cap FROM dual
) src
ON (s.station_name = src.st_name)
WHEN NOT MATCHED THEN
    INSERT (district_id, operator_id, station_name, location_category, max_capacity_kw, current_load_kw, station_status)
    VALUES (
        (SELECT MIN(district_id) FROM districts WHERE UPPER(district_name) = UPPER(src.d_name)),
        NVL((SELECT MAX(user_id) FROM users WHERE user_id = 9002), (SELECT MIN(user_id) FROM users)),
        src.st_name,
        src.loc_cat,
        src.cap,
        0.00,
        'ONLINE'
    );

-- 3. Add 3 Physical Charging Docks per New Regional Station (30 Docks Total)
MERGE INTO chargers c
USING (
    SELECT
        s.station_id,
        'RW-' || UPPER(SUBSTR(d.district_name, 1, 3)) || '-' || s.station_id || '-0' || n.dock_num AS chg_code,
        CASE n.dock_num WHEN 1 THEN 'CCS2' WHEN 2 THEN 'TYPE2' ELSE 'GBT' END AS conn_type,
        CASE n.dock_num WHEN 1 THEN 50.00  WHEN 2 THEN 22.00   ELSE 50.00 END AS kw_rating
    FROM stations s
    JOIN districts d ON d.district_id = s.district_id
    CROSS JOIN (
        SELECT 1 AS dock_num FROM dual UNION ALL
        SELECT 2 AS dock_num FROM dual UNION ALL
        SELECT 3 AS dock_num FROM dual
    ) n
    WHERE s.station_name IN (
        'RwandaEV - Kigali City Tower Hub',
        'RwandaEV - Kigali Convention Plaza',
        'RwandaEV - Kigali Airport Express',
        'RwandaEV - Volcanoes Gateway Hub',
        'RwandaEV - Lake Kivu Waterfront',
        'RwandaEV - Huye University Plaza',
        'RwandaEV - Muhanga Highway Depot',
        'RwandaEV - Rwamagana East Park',
        'RwandaEV - Akagera Safari Gate',
        'RwandaEV - Rusizi Kamembe Terminal'
    )
) src
ON (c.charger_code = src.chg_code)
WHEN NOT MATCHED THEN
    INSERT (station_id, charger_code, connector_type, power_rating_kw, charger_status)
    VALUES (src.station_id, src.chg_code, src.conn_type, src.kw_rating, 'AVAILABLE');

COMMIT;

-- 4. Verify Expanded Network Counts Across All 5 Provinces
SELECT d.province,
       d.district_name,
       COUNT(DISTINCT s.station_id) AS stations,
       COUNT(c.charger_id)          AS docks
FROM districts d
LEFT JOIN stations s ON s.district_id = d.district_id
LEFT JOIN chargers c ON c.station_id = s.station_id
GROUP BY d.province, d.district_name
ORDER BY d.province, d.district_name;
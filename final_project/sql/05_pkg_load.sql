-- =====================================================================
-- 05_pkg_load.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Loader, part 1: sites. (Part 2 adds the weather rows.)
-- Live demo command:   BEGIN pkg_load.run_load(p_user_id => 1); END;
--
-- CLEANING DECISIONS for the sites file (what we do, and why):
--   * Extra spaces, odd capitals ("  kamonyi ", "NYARUGURU", "coffee ", "Tea")
--       -> TRIM and fix the case. The meaning is obvious, so nothing is lost.
--   * Decimal comma in a coordinate ("-2,08")
--       -> replace the comma by a point. Same number, different notation.
--   * Missing or unreadable coordinate
--       -> repair it from the weather file for that site (Open-Meteo returns the
--          centre of its grid cell, which is within about 10 km). We count these
--          repairs in the output so the decision is visible. We never guess.
--   * Same site_code twice
--       -> keep the first, reject the second WITH the reason (never silently drop).
--   * Anything else wrong (unknown crop, coordinates outside Rwanda, ...)
--       -> reject with the reason. Rejected rows are kept in rejected_rows.
-- =====================================================================

CREATE OR REPLACE PACKAGE pkg_load AS
  -- Loads everything. Only an active ADMIN may run it.
  -- p_reset TRUE (default) wipes previously loaded weather/sites first, so the demo can be repeated.
  PROCEDURE run_load(p_user_id IN NUMBER, p_reset IN BOOLEAN DEFAULT TRUE);

  -- Wipes loaded sites, weather and everything that depends on them. Only an ADMIN.
  PROCEDURE reset_loaded_data(p_user_id IN NUMBER);
END pkg_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS

  -- ---------- small private helpers ----------

  -- Text -> number. Accepts a decimal comma. Returns NULL when it is empty or not a number.
  FUNCTION to_num(p IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    RETURN TO_NUMBER(REPLACE(TRIM(p), ',', '.'));
  EXCEPTION
    WHEN VALUE_ERROR OR INVALID_NUMBER THEN RETURN NULL;
  END to_num;

  -- Keep a bad row, with the reason it was refused.
  PROCEDURE log_reject(p_load_id IN NUMBER, p_source IN VARCHAR2,
                       p_raw IN VARCHAR2, p_reason IN VARCHAR2) IS
  BEGIN
    INSERT INTO rejected_rows (load_id, source_name, raw_data, reason)
    VALUES (p_load_id, p_source, SUBSTR(p_raw, 1, 1000), SUBSTR(p_reason, 1, 300));
  END log_reject;

  FUNCTION start_report(p_source IN VARCHAR2) RETURN NUMBER IS
    v_id NUMBER;
  BEGIN
    INSERT INTO load_report (source_name) VALUES (p_source) RETURNING load_id INTO v_id;
    RETURN v_id;
  END start_report;

  PROCEDURE finish_report(p_id IN NUMBER, p_source IN VARCHAR2,
                          p_read IN NUMBER, p_loaded IN NUMBER, p_rejected IN NUMBER) IS
  BEGIN
    UPDATE load_report
    SET    finished_at = SYSTIMESTAMP, rows_read = p_read,
           rows_loaded = p_loaded, rows_rejected = p_rejected
    WHERE  load_id = p_id;
    DBMS_OUTPUT.PUT_LINE(RPAD(p_source, 22) || ' read=' || LPAD(p_read, 6) ||
                         '  loaded=' || LPAD(p_loaded, 6) || '  rejected=' || LPAD(p_rejected, 6));
  END finish_report;

  -- ---------- step A: copy each raw JSON file into stg_weather_json, untouched ----------
  PROCEDURE stage_json IS
    v_load_id NUMBER := start_report('WEATHER_JSON_FILES');
    v_read NUMBER := 0;  v_loaded NUMBER := 0;  v_rej NUMBER := 0;
    v_clob CLOB;
    v_file BFILE;
    v_dest INTEGER;  v_src INTEGER;  v_lang INTEGER;  v_warn INTEGER;
  BEGIN
    -- one file per distinct site code mentioned in the sites CSV
    FOR s IN (SELECT DISTINCT UPPER(TRIM(site_code)) AS code
              FROM   ext_sites_raw
              WHERE  TRIM(site_code) IS NOT NULL
              ORDER  BY 1) LOOP
      v_read := v_read + 1;
      BEGIN
        v_file := BFILENAME('CLIMATE_DIR', s.code || '.json');
        v_dest := 1;  v_src := 1;  v_lang := DBMS_LOB.DEFAULT_LANG_CTX;
        DBMS_LOB.CREATETEMPORARY(v_clob, TRUE);
        DBMS_LOB.FILEOPEN(v_file, DBMS_LOB.FILE_READONLY);
        DBMS_LOB.LOADCLOBFROMFILE(v_clob, v_file, DBMS_LOB.LOBMAXSIZE, v_dest, v_src,
                                  DBMS_LOB.DEFAULT_CSID, v_lang, v_warn);
        DBMS_LOB.FILECLOSE(v_file);
        INSERT INTO stg_weather_json (file_name, doc) VALUES (s.code || '.json', v_clob);
        DBMS_LOB.FREETEMPORARY(v_clob);
        v_loaded := v_loaded + 1;
      EXCEPTION
        WHEN OTHERS THEN
          v_rej := v_rej + 1;
          log_reject(v_load_id, 'WEATHER_JSON_FILES', s.code || '.json',
                     'File could not be read: ' || SQLERRM);
      END;
    END LOOP;
    finish_report(v_load_id, 'WEATHER_JSON_FILES', v_read, v_loaded, v_rej);
  END stage_json;

  -- ---------- step B: clean and load districts, cooperatives and sites ----------
  PROCEDURE load_sites IS
    v_load_id NUMBER := start_report('SITES_CSV');
    v_read NUMBER := 0;  v_loaded NUMBER := 0;  v_rej NUMBER := 0;  v_repaired NUMBER := 0;
    v_code VARCHAR2(100);  v_dist VARCHAR2(200);  v_crop VARCHAR2(100);  v_coop VARCHAR2(300);
    v_lat NUMBER;  v_lon NUMBER;  v_jlat NUMBER;  v_jlon NUMBER;
    v_district_id NUMBER;  v_coop_id NUMBER;  v_crop_id NUMBER;  v_n NUMBER;
    v_reason VARCHAR2(300);
    v_raw VARCHAR2(1000);
  BEGIN
    FOR r IN (SELECT site_code, site_name, district, crop, cooperative_name, latitude, longitude
              FROM   ext_sites_raw) LOOP
      v_read := v_read + 1;
      v_raw  := r.site_code || '|' || r.site_name || '|' || r.district || '|' || r.crop || '|' ||
                r.cooperative_name || '|' || r.latitude || '|' || r.longitude;
      v_reason := NULL;

      BEGIN
        -- 1. tidy the text values
        v_code := UPPER(TRIM(r.site_code));
        v_dist := INITCAP(TRIM(r.district));
        v_crop := UPPER(TRIM(r.crop));
        v_coop := TRIM(r.cooperative_name);
        v_lat  := to_num(r.latitude);
        v_lon  := to_num(r.longitude);

        -- 2. rules that make a row unusable
        IF v_code IS NULL THEN
          v_reason := 'Missing site_code';
        ELSIF v_dist IS NULL THEN
          v_reason := 'Missing district';
        ELSIF v_coop IS NULL THEN
          v_reason := 'Missing cooperative name';
        ELSIF v_crop IS NULL OR v_crop NOT IN ('COFFEE', 'TEA') THEN
          v_reason := 'Unknown crop: ' || NVL(v_crop, '(empty)');
        ELSE
          SELECT COUNT(*) INTO v_n FROM sites WHERE site_code = v_code;
          IF v_n > 0 THEN
            v_reason := 'Duplicate site_code ' || v_code || ' (first row kept)';
          END IF;
        END IF;

        -- 3. repair a missing coordinate from that site's weather file
        IF v_reason IS NULL AND (v_lat IS NULL OR v_lon IS NULL) THEN
          BEGIN
            SELECT JSON_VALUE(doc, '$.latitude'  RETURNING NUMBER),
                   JSON_VALUE(doc, '$.longitude' RETURNING NUMBER)
            INTO   v_jlat, v_jlon
            FROM   stg_weather_json
            WHERE  file_name = v_code || '.json';
            v_lat := NVL(v_lat, v_jlat);
            v_lon := NVL(v_lon, v_jlon);
            IF v_lat IS NULL OR v_lon IS NULL THEN
              v_reason := 'Coordinate missing and not found in the weather file';
            ELSE
              v_repaired := v_repaired + 1;
            END IF;
          EXCEPTION
            WHEN NO_DATA_FOUND THEN
              v_reason := 'Coordinate missing and no weather file to repair it from';
          END;
        END IF;

        -- 4. good row: find or create district and cooperative, then insert the site
        IF v_reason IS NULL THEN
          BEGIN
            SELECT district_id INTO v_district_id FROM districts WHERE district_name = v_dist;
          EXCEPTION
            WHEN NO_DATA_FOUND THEN
              INSERT INTO districts (district_name) VALUES (v_dist)
              RETURNING district_id INTO v_district_id;
          END;

          BEGIN
            SELECT cooperative_id INTO v_coop_id FROM cooperatives WHERE cooperative_name = v_coop;
          EXCEPTION
            WHEN NO_DATA_FOUND THEN
              INSERT INTO cooperatives (district_id, cooperative_name)
              VALUES (v_district_id, v_coop)
              RETURNING cooperative_id INTO v_coop_id;
          END;

          SELECT crop_id INTO v_crop_id FROM crops WHERE crop_name = v_crop;

          INSERT INTO sites (site_code, site_name, cooperative_id, crop_id, latitude, longitude)
          VALUES (v_code, NVL(TRIM(r.site_name), v_code), v_coop_id, v_crop_id,
                  ROUND(v_lat, 5), ROUND(v_lon, 5));
          v_loaded := v_loaded + 1;
        END IF;

      EXCEPTION
        WHEN OTHERS THEN
          -- a database rule refused the row (for example coordinates outside Rwanda)
          v_reason := 'Database rule: ' || SQLERRM;
      END;

      IF v_reason IS NOT NULL THEN
        v_rej := v_rej + 1;
        log_reject(v_load_id, 'SITES_CSV', v_raw, v_reason);
      END IF;
    END LOOP;

    finish_report(v_load_id, 'SITES_CSV', v_read, v_loaded, v_rej);
    DBMS_OUTPUT.PUT_LINE('  coordinates repaired from the weather file: ' || v_repaired);
  END load_sites;

  -- ---------- public procedures ----------

  PROCEDURE reset_loaded_data(p_user_id IN NUMBER) IS
  BEGIN
    pkg_security.require_role(p_user_id, 'ADMIN');
    -- children first, then parents, so no foreign key complains
    DELETE FROM contact_tasks;
    DELETE FROM alert_actions;
    DELETE FROM advisories;
    DELETE FROM alerts;
    DELETE FROM predictions;
    DELETE FROM weather_daily;
    DELETE FROM sites;
    DELETE FROM stg_weather_raw;
    DELETE FROM stg_weather_json;
    COMMIT;
  END reset_loaded_data;

  PROCEDURE run_load(p_user_id IN NUMBER, p_reset IN BOOLEAN DEFAULT TRUE) IS
  BEGIN
    pkg_security.require_role(p_user_id, 'ADMIN');          -- rule 1: active admin only
    -- make sure numbers use a decimal point in this session, whatever the PC language is
    EXECUTE IMMEDIATE 'ALTER SESSION SET NLS_NUMERIC_CHARACTERS = ''.,''';

    DBMS_OUTPUT.PUT_LINE('=== LOAD STARTED by user ' || p_user_id || ' ===');
    IF p_reset THEN
      reset_loaded_data(p_user_id);
    END IF;
    stage_json;
    load_sites;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('=== LOAD FINISHED ===');
  END run_load;

END pkg_load;
/

-- CHECK 1: compile errors. An EMPTY result means the package compiled cleanly.
SELECT name, type, line, text FROM user_errors ORDER BY name, type, sequence;

-- THE LOAD (the live-demo command). Shows its report if DBMS_OUTPUT is enabled in your editor.
SET SERVEROUTPUT ON
BEGIN
  pkg_load.run_load(p_user_id => 1);
END;
/

-- CHECK 2: the load report (always works, no DBMS_OUTPUT needed).
-- Expected: WEATHER_JSON_FILES read 20 loaded 20 rejected 0 / SITES_CSV read 21 loaded 20 rejected 1
SELECT load_id, source_name, rows_read, rows_loaded, rows_rejected
FROM   load_report ORDER BY load_id;

-- CHECK 3: the rejected row, with its reason. Expected: 1 row, the duplicate HUY-C1.
SELECT source_name, raw_data, reason FROM rejected_rows ORDER BY reject_id;

-- CHECK 4: what is now in the tables. Expected: 18 districts, 20 cooperatives, 20 sites, 20 json files.
SELECT (SELECT COUNT(*) FROM districts)        AS districts,
       (SELECT COUNT(*) FROM cooperatives)     AS cooperatives,
       (SELECT COUNT(*) FROM sites)            AS sites,
       (SELECT COUNT(*) FROM stg_weather_json) AS json_files
FROM dual;

-- CHECK 5: cleaned values. Expected: NYR-C1 district shows as Nyaruguru and KAM-C1 as Kamonyi
-- (capitals and spaces fixed); MUH-C1 latitude is -2.08 (was "-2,08"); RUT-C1 and NYB-T1 crops
-- show COFFEE and TEA (were "coffee " and "Tea"); NGO-C1 has a longitude repaired from its weather file.
SELECT s.site_code, d.district_name, c.crop_name, s.latitude, s.longitude
FROM   sites s
JOIN   cooperatives co ON co.cooperative_id = s.cooperative_id
JOIN   districts d     ON d.district_id = co.district_id
JOIN   crops c         ON c.crop_id = s.crop_id
WHERE  s.site_code IN ('NYR-C1', 'KAM-C1', 'MUH-C1', 'RUT-C1', 'NYB-T1', 'NGO-C1')
ORDER  BY s.site_code;

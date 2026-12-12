-- =====================================================
-- FILE   : 04_cleaning_package.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: PL/SQL package PKG_CLEANING to validate, clean, and load
--          raw staging rows from STG_OWID_CO2 into COUNTRIES, REGIONS,
--          COUNTRY_YEARLY_DATA, REGION_YEARLY_DATA, REJECTED_ROWS,
--          OUTLIER_FLAGS, and ALERTS using cursors, BULK COLLECT, and FORALL.
-- Run as : LECTURER (after 03_staging_table.sql)
-- =====================================================
set define off;
CREATE OR REPLACE PACKAGE pkg_cleaning AS
    -- Custom exceptions
    e_no_staging_data   EXCEPTION;
    e_invalid_threshold EXCEPTION;
    PRAGMA EXCEPTION_INIT(e_no_staging_data, -20101);
    PRAGMA EXCEPTION_INIT(e_invalid_threshold, -20102);

    -- Check if an ISO code belongs to Rwanda or East Africa focus group
    FUNCTION fn_is_east_africa(p_iso_code IN VARCHAR2) RETURN CHAR;

    -- Clean and load staging rows into normalized target tables
    PROCEDURE run_cleaning(
        p_loaded_countries OUT NUMBER,
        p_loaded_regions   OUT NUMBER,
        p_rejected_count   OUT NUMBER,
        p_outliers_flagged OUT NUMBER,
        p_alerts_created   OUT NUMBER
    );

    -- Convenience wrapper that prints the full load & rejection report
    PROCEDURE run_cleaning_with_report;

    -- Print summary report of current loaded & rejected data
    PROCEDURE print_cleaning_report;
END pkg_cleaning;
/

CREATE OR REPLACE PACKAGE BODY pkg_cleaning AS

    TYPE t_str100_tab IS TABLE OF VARCHAR2(100) INDEX BY PLS_INTEGER;
    TYPE t_str20_tab  IS TABLE OF VARCHAR2(20)  INDEX BY PLS_INTEGER;
    TYPE t_str50_tab  IS TABLE OF VARCHAR2(50)  INDEX BY PLS_INTEGER;
    TYPE t_str200_tab IS TABLE OF VARCHAR2(200) INDEX BY PLS_INTEGER;
    TYPE t_str10_tab  IS TABLE OF VARCHAR2(10)  INDEX BY PLS_INTEGER;
    TYPE t_str3_tab   IS TABLE OF VARCHAR2(3)   INDEX BY PLS_INTEGER;
    TYPE t_num_tab    IS TABLE OF NUMBER        INDEX BY PLS_INTEGER;
    TYPE t_seen_map   IS TABLE OF BOOLEAN       INDEX BY VARCHAR2(150);
    TYPE t_id_map     IS TABLE OF NUMBER        INDEX BY VARCHAR2(150);

    FUNCTION fn_clean_txt(p_val IN VARCHAR2) RETURN VARCHAR2 IS
    BEGIN
        RETURN TRIM(REPLACE(REPLACE(p_val, CHR(13), ''), CHR(10), ''));
    END fn_clean_txt;

    FUNCTION fn_parse_num(p_val IN VARCHAR2) RETURN NUMBER IS
        v_txt VARCHAR2(100);
    BEGIN
        v_txt := fn_clean_txt(p_val);
        IF v_txt IS NULL THEN
            RETURN NULL;
        END IF;
        IF VALIDATE_CONVERSION(v_txt AS NUMBER) = 1 THEN
            RETURN TO_NUMBER(v_txt);
        END IF;
        RETURN NULL;
    EXCEPTION
        WHEN OTHERS THEN
            RETURN NULL;
    END fn_parse_num;

    FUNCTION fn_is_east_africa(p_iso_code IN VARCHAR2) RETURN CHAR IS
    BEGIN
        IF UPPER(TRIM(p_iso_code)) IN ('RWA', 'UGA', 'KEN', 'TZA', 'BDI') THEN
            RETURN 'Y';
        END IF;
        RETURN 'N';
    END fn_is_east_africa;

    PROCEDURE run_cleaning(
        p_loaded_countries OUT NUMBER,
        p_loaded_regions   OUT NUMBER,
        p_rejected_count   OUT NUMBER,
        p_outliers_flagged OUT NUMBER,
        p_alerts_created   OUT NUMBER
    ) IS
        -- Explicit cursor over staging table
        CURSOR c_stg IS
            SELECT stg_id, country, data_year, iso_code, population, gdp,
                   co2, co2_per_capita, oil_co2, gas_co2, cement_co2, methane, total_ghg
            FROM stg_owid_co2
            ORDER BY stg_id;

        -- Batch fetch buffers (parallel scalar arrays for FORALL compatibility)
        b_stg_id     t_num_tab;
        b_country    t_str100_tab;
        b_year_txt   t_str20_tab;
        b_iso_txt    t_str20_tab;
        b_pop_txt    t_str50_tab;
        b_gdp_txt    t_str50_tab;
        b_co2_txt    t_str50_tab;
        b_pc_txt     t_str50_tab;
        b_oil_txt    t_str50_tab;
        b_gas_txt    t_str50_tab;
        b_cem_txt    t_str50_tab;
        b_ch4_txt    t_str50_tab;
        b_ghg_txt    t_str50_tab;

        -- Valid country batch buffers
        c_iso        t_str3_tab;
        c_year       t_num_tab;
        c_pop        t_num_tab;
        c_gdp        t_num_tab;
        c_co2        t_num_tab;
        c_pc         t_num_tab;
        c_oil        t_num_tab;
        c_gas        t_num_tab;
        c_cem        t_num_tab;
        c_ch4        t_num_tab;
        c_ghg        t_num_tab;
        c_status     t_str10_tab;

        -- Valid region batch buffers
        r_reg_id     t_num_tab;
        r_year       t_num_tab;
        r_pop        t_num_tab;
        r_gdp        t_num_tab;
        r_co2        t_num_tab;
        r_pc         t_num_tab;
        r_oil        t_num_tab;
        r_gas        t_num_tab;
        r_cem        t_num_tab;
        r_ch4        t_num_tab;
        r_ghg        t_num_tab;

        -- Rejected row batch buffers
        rej_country  t_str100_tab;
        rej_iso      t_str20_tab;
        rej_year     t_str20_tab;
        rej_co2      t_str50_tab;
        rej_code     t_str20_tab;
        rej_reason   t_str200_tab;

        v_stg_total       NUMBER := 0;
        v_already         NUMBER := 0;     -- how many country rows are already loaded
        v_outlier_limit   NUMBER := 100;
        v_alert_limit     NUMBER := 20;
        v_c_idx           PLS_INTEGER;
        v_r_idx           PLS_INTEGER;
        v_rej_idx         PLS_INTEGER;

        v_country_clean   VARCHAR2(100);
        v_iso_clean       VARCHAR2(20);
        v_year_clean      VARCHAR2(20);
        v_co2_clean       VARCHAR2(50);
        v_year_num        NUMBER;
        v_co2_num         NUMBER;
        v_pc_num          NUMBER;
        v_region_id       NUMBER;
        v_key             VARCHAR2(150);

        v_seen_country_yr t_seen_map;
        v_seen_region_yr  t_seen_map;
        v_known_countries t_seen_map;
        v_known_regions   t_id_map;

        PROCEDURE add_reject(
            p_country IN VARCHAR2,
            p_iso     IN VARCHAR2,
            p_year    IN VARCHAR2,
            p_co2     IN VARCHAR2,
            p_code    IN VARCHAR2,
            p_reason  IN VARCHAR2
        ) IS
        BEGIN
            v_rej_idx := v_rej_idx + 1;
            rej_country(v_rej_idx) := SUBSTR(p_country, 1, 100);
            rej_iso(v_rej_idx)     := SUBSTR(p_iso, 1, 20);
            rej_year(v_rej_idx)    := SUBSTR(p_year, 1, 20);
            rej_co2(v_rej_idx)     := SUBSTR(p_co2, 1, 50);
            rej_code(v_rej_idx)    := p_code;
            rej_reason(v_rej_idx)  := SUBSTR(p_reason, 1, 200);
            p_rejected_count := p_rejected_count + 1;
        END add_reject;

    BEGIN
        p_loaded_countries := 0;
        p_loaded_regions   := 0;
        p_rejected_count   := 0;
        p_outliers_flagged := 0;
        p_alerts_created   := 0;

        -- Guard: if country data is already loaded, stop. A second run would reject every
        -- loaded row as a duplicate and fill REJECTED_ROWS with wrong rows.
        SELECT COUNT(*) INTO v_already FROM country_yearly_data;
        IF v_already > 0 THEN
            DBMS_OUTPUT.PUT_LINE('Data is already loaded (' || v_already ||
                                 ' country rows). Cleaning skipped.');
            RETURN;
        END IF;

        SELECT COUNT(*) INTO v_stg_total FROM stg_owid_co2;
        IF v_stg_total = 0 THEN
            RAISE_APPLICATION_ERROR(-20101, 'STG_OWID_CO2 is empty. Run 03_staging_table.sql before cleaning.');
        END IF;

        -- Read configurable thresholds from SETTINGS
        BEGIN
            SELECT setting_value INTO v_outlier_limit
            FROM settings WHERE setting_name = 'OUTLIER_LIMIT_PER_CAPITA';
        EXCEPTION
            WHEN NO_DATA_FOUND THEN v_outlier_limit := 100;
        END;

        BEGIN
            SELECT setting_value INTO v_alert_limit
            FROM settings WHERE setting_name = 'ALERT_LIMIT_PERCENT';
        EXCEPTION
            WHEN NO_DATA_FOUND THEN v_alert_limit := 20;
        END;

        IF v_outlier_limit <= 0 OR v_alert_limit <= 0 THEN
            RAISE_APPLICATION_ERROR(-20102, 'Threshold settings must be positive numbers.');
        END IF;

        -- Pre-load master lookup caches and existing year keys
        FOR rec IN (SELECT iso_code FROM countries) LOOP
            v_known_countries(rec.iso_code) := TRUE;
        END LOOP;

        FOR rec IN (SELECT region_id, region_name FROM regions) LOOP
            v_known_regions(rec.region_name) := rec.region_id;
        END LOOP;

        FOR rec IN (SELECT iso_code, data_year FROM country_yearly_data) LOOP
            v_seen_country_yr(rec.iso_code || '|' || rec.data_year) := TRUE;
        END LOOP;

        FOR rec IN (
            SELECT r.region_name, ryd.data_year
            FROM region_yearly_data ryd
            JOIN regions r ON r.region_id = ryd.region_id
        ) LOOP
            v_seen_region_yr(rec.region_name || '|' || rec.data_year) := TRUE;
        END LOOP;

        OPEN c_stg;
        LOOP
            FETCH c_stg BULK COLLECT INTO
                b_stg_id, b_country, b_year_txt, b_iso_txt, b_pop_txt, b_gdp_txt,
                b_co2_txt, b_pc_txt, b_oil_txt, b_gas_txt, b_cem_txt, b_ch4_txt, b_ghg_txt
            LIMIT 1000;

            EXIT WHEN b_stg_id.COUNT = 0;

            c_iso.DELETE; c_year.DELETE; c_pop.DELETE; c_gdp.DELETE; c_co2.DELETE;
            c_pc.DELETE; c_oil.DELETE; c_gas.DELETE; c_cem.DELETE; c_ch4.DELETE;
            c_ghg.DELETE; c_status.DELETE;

            r_reg_id.DELETE; r_year.DELETE; r_pop.DELETE; r_gdp.DELETE; r_co2.DELETE;
            r_pc.DELETE; r_oil.DELETE; r_gas.DELETE; r_cem.DELETE; r_ch4.DELETE; r_ghg.DELETE;

            rej_country.DELETE; rej_iso.DELETE; rej_year.DELETE;
            rej_co2.DELETE; rej_code.DELETE; rej_reason.DELETE;

            v_c_idx   := 0;
            v_r_idx   := 0;
            v_rej_idx := 0;

            FOR i IN 1 .. b_stg_id.COUNT LOOP
                v_country_clean := fn_clean_txt(b_country(i));
                v_iso_clean     := UPPER(fn_clean_txt(b_iso_txt(i)));
                v_year_clean    := fn_clean_txt(b_year_txt(i));
                v_co2_clean     := fn_clean_txt(b_co2_txt(i));

                -- Rule 1: Country name must exist
                IF v_country_clean IS NULL THEN
                    add_reject(v_country_clean, v_iso_clean, v_year_clean, v_co2_clean,
                               'OTHER', 'Missing country or region name.');
                    CONTINUE;
                END IF;

                -- Rule 2: Year must be numeric and between 1750 and 2100
                IF v_year_clean IS NULL OR VALIDATE_CONVERSION(v_year_clean AS NUMBER) = 0 THEN
                    add_reject(v_country_clean, v_iso_clean, v_year_clean, v_co2_clean,
                               'BAD_YEAR', 'Year is missing or not a valid integer.');
                    CONTINUE;
                END IF;

                v_year_num := TRUNC(TO_NUMBER(v_year_clean));
                IF v_year_num < 1750 OR v_year_num > 2100 THEN
                    add_reject(v_country_clean, v_iso_clean, v_year_clean, v_co2_clean,
                               'BAD_YEAR', 'Year ' || v_year_num || ' is outside valid range 1750-2100.');
                    CONTINUE;
                END IF;

                -- Rule 3: CO2 must be present, numeric, and >= 0
                IF v_co2_clean IS NULL THEN
                    add_reject(v_country_clean, v_iso_clean, v_year_clean, v_co2_clean,
                               'MISSING_CO2', 'CO2 value is NULL in source dataset.');
                    CONTINUE;
                END IF;

                IF VALIDATE_CONVERSION(v_co2_clean AS NUMBER) = 0 THEN
                    add_reject(v_country_clean, v_iso_clean, v_year_clean, v_co2_clean,
                               'OTHER', 'CO2 value "' || v_co2_clean || '" is not numeric.');
                    CONTINUE;
                END IF;

                v_co2_num := TO_NUMBER(v_co2_clean);
                IF v_co2_num < 0 THEN
                    add_reject(v_country_clean, v_iso_clean, v_year_clean, v_co2_clean,
                               'NEGATIVE_CO2', 'Negative CO2 value (' || v_co2_num || ') is not allowed.');
                    CONTINUE;
                END IF;

                -- Branch A: Country record (ISO code present)
                IF v_iso_clean IS NOT NULL THEN
                    IF LENGTH(v_iso_clean) <> 3 THEN
                        add_reject(v_country_clean, v_iso_clean, v_year_clean, v_co2_clean,
                                   'OTHER', 'ISO code "' || v_iso_clean || '" is not 3 characters.');
                        CONTINUE;
                    END IF;

                    v_key := v_iso_clean || '|' || v_year_num;
                    IF v_seen_country_yr.EXISTS(v_key) THEN
                        add_reject(v_country_clean, v_iso_clean, v_year_clean, v_co2_clean,
                                   'DUPLICATE_CO2', 'Duplicate record for country ' || v_iso_clean || ' and year ' || v_year_num || '.');
                        CONTINUE;
                    END IF;
                    v_seen_country_yr(v_key) := TRUE;

                    -- Ensure country exists in COUNTRIES master table (cached)
                    IF NOT v_known_countries.EXISTS(v_iso_clean) THEN
                        MERGE INTO countries c
                        USING (SELECT v_iso_clean AS iso_code,
                                      v_country_clean AS country_name,
                                      fn_is_east_africa(v_iso_clean) AS is_ea
                               FROM dual) s
                        ON (c.iso_code = s.iso_code)
                        WHEN NOT MATCHED THEN
                            INSERT (iso_code, country_name, is_east_africa)
                            VALUES (s.iso_code, s.country_name, s.is_ea);
                        v_known_countries(v_iso_clean) := TRUE;
                    END IF;

                    v_pc_num := fn_parse_num(b_pc_txt(i));

                    v_c_idx := v_c_idx + 1;
                    c_iso(v_c_idx)    := v_iso_clean;
                    c_year(v_c_idx)   := v_year_num;
                    c_pop(v_c_idx)    := fn_parse_num(b_pop_txt(i));
                    c_gdp(v_c_idx)    := fn_parse_num(b_gdp_txt(i));
                    c_co2(v_c_idx)    := v_co2_num;
                    c_pc(v_c_idx)     := v_pc_num;
                    c_oil(v_c_idx)    := fn_parse_num(b_oil_txt(i));
                    c_gas(v_c_idx)    := fn_parse_num(b_gas_txt(i));
                    c_cem(v_c_idx)    := fn_parse_num(b_cem_txt(i));
                    c_ch4(v_c_idx)    := fn_parse_num(b_ch4_txt(i));
                    c_ghg(v_c_idx)    := fn_parse_num(b_ghg_txt(i));
                    IF v_pc_num IS NOT NULL AND v_pc_num > v_outlier_limit THEN
                        c_status(v_c_idx) := 'PENDING';
                    ELSE
                        c_status(v_c_idx) := 'VALID';
                    END IF;

                -- Branch B: Aggregate Region record (ISO code is NULL)
                ELSE
                    v_key := v_country_clean || '|' || v_year_num;
                    IF v_seen_region_yr.EXISTS(v_key) THEN
                        add_reject(v_country_clean, NULL, v_year_clean, v_co2_clean,
                                   'DUPLICATE_CO2', 'Duplicate record for region ' || v_country_clean || ' and year ' || v_year_num || '.');
                        CONTINUE;
                    END IF;
                    v_seen_region_yr(v_key) := TRUE;

                    IF NOT v_known_regions.EXISTS(v_country_clean) THEN
                        MERGE INTO regions r
                        USING (SELECT v_country_clean AS region_name FROM dual) s
                        ON (r.region_name = s.region_name)
                        WHEN NOT MATCHED THEN
                            INSERT (region_name) VALUES (s.region_name);

                        SELECT region_id INTO v_region_id
                        FROM regions
                        WHERE region_name = v_country_clean;
                        v_known_regions(v_country_clean) := v_region_id;
                    ELSE
                        v_region_id := v_known_regions(v_country_clean);
                    END IF;

                    v_r_idx := v_r_idx + 1;
                    r_reg_id(v_r_idx) := v_region_id;
                    r_year(v_r_idx)   := v_year_num;
                    r_pop(v_r_idx)    := fn_parse_num(b_pop_txt(i));
                    r_gdp(v_r_idx)    := fn_parse_num(b_gdp_txt(i));
                    r_co2(v_r_idx)    := v_co2_num;
                    r_pc(v_r_idx)     := fn_parse_num(b_pc_txt(i));
                    r_oil(v_r_idx)    := fn_parse_num(b_oil_txt(i));
                    r_gas(v_r_idx)    := fn_parse_num(b_gas_txt(i));
                    r_cem(v_r_idx)    := fn_parse_num(b_cem_txt(i));
                    r_ch4(v_r_idx)    := fn_parse_num(b_ch4_txt(i));
                    r_ghg(v_r_idx)    := fn_parse_num(b_ghg_txt(i));
                END IF;
            END LOOP;

            -- Bulk insert clean country records via FORALL
            IF v_c_idx > 0 THEN
                FORALL j IN 1 .. v_c_idx
                    INSERT INTO country_yearly_data (
                        iso_code, data_year, population, gdp, co2, co2_per_capita,
                        oil_co2, gas_co2, cement_co2, methane, total_ghg, data_status
                    ) VALUES (
                        c_iso(j), c_year(j), c_pop(j), c_gdp(j), c_co2(j), c_pc(j),
                        c_oil(j), c_gas(j), c_cem(j), c_ch4(j), c_ghg(j), c_status(j)
                    );
                p_loaded_countries := p_loaded_countries + v_c_idx;
            END IF;

            -- Bulk insert clean region records via FORALL
            IF v_r_idx > 0 THEN
                FORALL j IN 1 .. v_r_idx
                    INSERT INTO region_yearly_data (
                        region_id, data_year, population, gdp, co2, co2_per_capita,
                        oil_co2, gas_co2, cement_co2, methane, total_ghg
                    ) VALUES (
                        r_reg_id(j), r_year(j), r_pop(j), r_gdp(j), r_co2(j), r_pc(j),
                        r_oil(j), r_gas(j), r_cem(j), r_ch4(j), r_ghg(j)
                    );
                p_loaded_regions := p_loaded_regions + v_r_idx;
            END IF;

            -- Bulk insert rejected rows via FORALL (never lose bad rows)
            IF v_rej_idx > 0 THEN
                FORALL j IN 1 .. v_rej_idx
                    INSERT INTO rejected_rows (
                        source_country, source_iso_code, source_year, source_co2,
                        reason_code, reject_reason
                    ) VALUES (
                        rej_country(j), rej_iso(j), rej_year(j), rej_co2(j),
                        rej_code(j), rej_reason(j)
                    );
            END IF;
        END LOOP;
        CLOSE c_stg;

        -- Sync outlier_flags for any PENDING rows not yet flagged
        MERGE INTO outlier_flags f
        USING (
            SELECT data_id, co2_per_capita, v_outlier_limit AS limit_used
            FROM country_yearly_data
            WHERE data_status = 'PENDING'
              AND co2_per_capita IS NOT NULL
        ) s
        ON (f.data_id = s.data_id)
        WHEN NOT MATCHED THEN
            INSERT (data_id, co2_per_capita, limit_used, review_status)
            VALUES (s.data_id, s.co2_per_capita, s.limit_used, 'PENDING');
        p_outliers_flagged := SQL%ROWCOUNT;

        -- Sync YoY CO2 per-capita spike alerts (> ALERT_LIMIT_PERCENT)
        MERGE INTO alerts a
        USING (
            SELECT iso_code,
                   data_year,
                   prev_pc AS previous_value,
                   co2_per_capita AS current_value,
                   ROUND(((co2_per_capita - prev_pc) / prev_pc) * 100, 2) AS change_percent,
                   v_alert_limit AS limit_used
            FROM (
                SELECT iso_code,
                       data_year,
                       co2_per_capita,
                       LAG(co2_per_capita) OVER (PARTITION BY iso_code ORDER BY data_year) AS prev_pc,
                       LAG(data_year) OVER (PARTITION BY iso_code ORDER BY data_year) AS prev_yr
                FROM country_yearly_data
                WHERE co2_per_capita IS NOT NULL
            )
            WHERE prev_yr = data_year - 1
              AND prev_pc > 0
              AND ((co2_per_capita - prev_pc) / prev_pc) * 100 > v_alert_limit
        ) s
        ON (a.iso_code = s.iso_code AND a.data_year = s.data_year)
        WHEN NOT MATCHED THEN
            INSERT (iso_code, data_year, previous_value, current_value, change_percent, limit_used)
            VALUES (s.iso_code, s.data_year, s.previous_value, s.current_value, s.change_percent, s.limit_used);
        p_alerts_created := SQL%ROWCOUNT;

        -- Record summary in audit_log
        INSERT INTO audit_log (table_name, action_type, record_id, old_value, new_value, done_by)
        VALUES (
            'STG_OWID_CO2',
            'INSERT',
            'CLEANING_RUN',
            'STAGING_ROWS=' || v_stg_total,
            'COUNTRIES=' || p_loaded_countries || ',REGIONS=' || p_loaded_regions ||
            ',REJECTED=' || p_rejected_count || ',OUTLIERS=' || p_outliers_flagged ||
            ',ALERTS=' || p_alerts_created,
            USER
        );

        COMMIT;
    END run_cleaning;

    PROCEDURE print_cleaning_report IS
        v_stg      NUMBER;
        v_cyd      NUMBER;
        v_ryd      NUMBER;
        v_rej      NUMBER;
        v_out      NUMBER;
        v_alt      NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_stg FROM stg_owid_co2;
        SELECT COUNT(*) INTO v_cyd FROM country_yearly_data;
        SELECT COUNT(*) INTO v_ryd FROM region_yearly_data;
        SELECT COUNT(*) INTO v_rej FROM rejected_rows;
        SELECT COUNT(*) INTO v_out FROM outlier_flags;
        SELECT COUNT(*) INTO v_alt FROM alerts;

        DBMS_OUTPUT.PUT_LINE('=====================================================');
        DBMS_OUTPUT.PUT_LINE('       CARBONWATCH RW - DATA CLEANING REPORT         ');
        DBMS_OUTPUT.PUT_LINE('=====================================================');
        DBMS_OUTPUT.PUT_LINE('Raw staging rows (STG_OWID_CO2)  : ' || v_stg);
        DBMS_OUTPUT.PUT_LINE('Clean country rows loaded        : ' || v_cyd);
        DBMS_OUTPUT.PUT_LINE('Clean region rows loaded         : ' || v_ryd);
        DBMS_OUTPUT.PUT_LINE('Total rejected rows preserved    : ' || v_rej);
        DBMS_OUTPUT.PUT_LINE('Outlier flags recorded           : ' || v_out);
        DBMS_OUTPUT.PUT_LINE('CO2 spike alerts generated       : ' || v_alt);
        DBMS_OUTPUT.PUT_LINE('-----------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('Rejected Rows Breakdown:');
        FOR rec IN (
            SELECT reason_code, COUNT(*) AS cnt
            FROM rejected_rows
            GROUP BY reason_code
            ORDER BY cnt DESC
        ) LOOP
            DBMS_OUTPUT.PUT_LINE('  - ' || RPAD(rec.reason_code, 16) || ': ' || rec.cnt);
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('=====================================================');
    END print_cleaning_report;

    PROCEDURE run_cleaning_with_report IS
        v_c NUMBER;
        v_r NUMBER;
        v_j NUMBER;
        v_o NUMBER;
        v_a NUMBER;
    BEGIN
        run_cleaning(v_c, v_r, v_j, v_o, v_a);
        DBMS_OUTPUT.PUT_LINE('Run completed: +' || v_c || ' country rows, +' ||
                             v_r || ' region rows, +' || v_j || ' rejected, +' ||
                             v_o || ' outliers, +' || v_a || ' alerts.');
        print_cleaning_report;
    END run_cleaning_with_report;

END pkg_cleaning;
/

-- The cleaning is NOT started automatically when this file is run.
-- To run it on purpose (only on empty target tables):
--   SET SERVEROUTPUT ON
--   EXEC pkg_cleaning.run_cleaning_with_report;
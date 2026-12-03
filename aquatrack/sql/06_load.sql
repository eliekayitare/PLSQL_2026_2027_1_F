SET SERVEROUTPUT ON
/*
 * File:      06_load.sql
 * Purpose:   Create pkg_load to manage staging runs and validate/load STG_WPDX_RAW
 *            into WATER_POINT and REJECTED_ROWS using cursor + BULK COLLECT (LIMIT 1000) + FORALL.
 * Run Order: 06 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

CREATE OR REPLACE PACKAGE pkg_load AS
    FUNCTION is_loading RETURN BOOLEAN;

    FUNCTION start_staging_run(
        p_sha256 IN VARCHAR2 DEFAULT NULL
    ) RETURN NUMBER;

    PROCEDURE finish_staging_run(
        p_load_run_id IN NUMBER,
        p_rows_read   IN NUMBER
    );

    PROCEDURE run_load(
        p_load_run_id IN NUMBER
    );
END pkg_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_load AS
    g_is_loading BOOLEAN := FALSE;

    TYPE t_num_map IS TABLE OF NUMBER INDEX BY VARCHAR2(200);
    TYPE t_bool_map IS TABLE OF BOOLEAN INDEX BY VARCHAR2(100);

    TYPE t_num_arr IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    TYPE t_str60_arr IS TABLE OF VARCHAR2(60) INDEX BY PLS_INTEGER;
    TYPE t_str150_arr IS TABLE OF VARCHAR2(150) INDEX BY PLS_INTEGER;
    TYPE t_date_arr IS TABLE OF DATE INDEX BY PLS_INTEGER;
    TYPE t_str50_arr IS TABLE OF VARCHAR2(50) INDEX BY PLS_INTEGER;
    TYPE t_str500_arr IS TABLE OF VARCHAR2(500) INDEX BY PLS_INTEGER;
    TYPE t_str4000_arr IS TABLE OF VARCHAR2(4000) INDEX BY PLS_INTEGER;

    FUNCTION is_loading RETURN BOOLEAN IS
    BEGIN
        RETURN g_is_loading;
    END is_loading;

    FUNCTION start_staging_run(p_sha256 IN VARCHAR2 DEFAULT NULL) RETURN NUMBER IS
        v_source_id   data_source.source_id%TYPE;
        v_load_run_id load_run.load_run_id%TYPE;
    BEGIN
        IF p_sha256 IS NOT NULL AND TRIM(p_sha256) IS NOT NULL THEN
            SELECT source_id
              INTO v_source_id
              FROM data_source
             WHERE LOWER(sha256) = LOWER(TRIM(p_sha256));
        ELSE
            SELECT source_id
              INTO v_source_id
              FROM data_source
             ORDER BY source_id DESC
             FETCH FIRST 1 ROW ONLY;
        END IF;

        INSERT INTO load_run (source_id, started_at, rows_read, rows_loaded, rows_rejected, status)
        VALUES (v_source_id, SYSTIMESTAMP, 0, 0, 0, 'STAGED')
        RETURNING load_run_id INTO v_load_run_id;

        COMMIT;
        RETURN v_load_run_id;
    END start_staging_run;

    PROCEDURE finish_staging_run(p_load_run_id IN NUMBER, p_rows_read IN NUMBER) IS
    BEGIN
        UPDATE load_run
           SET rows_read = p_rows_read
         WHERE load_run_id = p_load_run_id;
        COMMIT;
    END finish_staging_run;

    FUNCTION parse_number_safe(p_str IN VARCHAR2) RETURN NUMBER IS
        v_trimmed VARCHAR2(255);
    BEGIN
        v_trimmed := TRIM(p_str);
        IF v_trimmed IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN TO_NUMBER(v_trimmed);
    EXCEPTION
        WHEN VALUE_ERROR THEN
            RETURN NULL;
    END parse_number_safe;

    FUNCTION parse_date_safe(p_str IN VARCHAR2) RETURN DATE IS
        v_trimmed VARCHAR2(255);
    BEGIN
        v_trimmed := SUBSTR(TRIM(p_str), 1, 10);
        IF v_trimmed IS NULL THEN
            RETURN NULL;
        END IF;
        BEGIN
            RETURN TO_DATE(v_trimmed, 'YYYY-MM-DD');
        EXCEPTION
            WHEN OTHERS THEN
                BEGIN
                    RETURN TO_DATE(v_trimmed, 'MM/DD/YYYY');
                EXCEPTION
                    WHEN OTHERS THEN
                        RETURN NULL;
                END;
        END;
    END parse_date_safe;

    FUNCTION normalize_status_code(p_status_clean IN VARCHAR2) RETURN VARCHAR2 IS
        v_norm VARCHAR2(120);
    BEGIN
        v_norm := UPPER(TRIM(NVL(p_status_clean, '')));
        IF v_norm = 'FUNCTIONAL' THEN
            RETURN 'FUNCTIONAL';
        ELSIF v_norm = 'FUNCTIONAL, NEEDS REPAIR' THEN
            RETURN 'PARTIAL';
        ELSIF v_norm = 'NON-FUNCTIONAL' THEN
            RETURN 'NON_FUNCTIONAL';
        ELSE
            RETURN 'UNKNOWN';
        END IF;
    END normalize_status_code;

    PROCEDURE run_load(p_load_run_id IN NUMBER) IS
        CURSOR c_staged IS
            SELECT staging_row_no,
                   lat_deg,
                   lon_deg,
                   report_date,
                   water_source_clean,
                   clean_country_name,
                   clean_adm1,
                   clean_adm2,
                   scheme_id,
                   wpdx_id,
                   install_year,
                   status_clean
              FROM stg_wpdx_raw
             WHERE load_run_id = p_load_run_id
             ORDER BY staging_row_no;

        TYPE t_stg_tab IS TABLE OF c_staged%ROWTYPE;
        v_batch t_stg_tab;

        v_source_id     load_run.source_id%TYPE;
        v_run_status    load_run.status%TYPE;
        v_curr_year     NUMBER(4) := EXTRACT(YEAR FROM SYSDATE);

        v_dist_map      t_num_map;
        v_dist_prov_map t_num_map;
        v_prov_map      t_num_map;
        v_type_map      t_num_map;
        v_status_map    t_num_map;
        v_seen_codes    t_bool_map;

        v_unknown_type_id NUMBER;
        v_unknown_stat_id NUMBER;

        v_rows_read     NUMBER := 0;
        v_rows_loaded   NUMBER := 0;
        v_rows_rejected NUMBER := 0;

        -- Valid batch arrays for FORALL
        a_source_code   t_str60_arr;
        a_source_id     t_num_arr;
        a_district_id   t_num_arr;
        a_type_id       t_num_arr;
        a_imp_stat_id   t_num_arr;
        a_point_name    t_str150_arr;
        a_install_year  t_num_arr;
        a_latitude      t_num_arr;
        a_longitude     t_num_arr;
        a_data_origin   t_str50_arr;
        a_report_date   t_date_arr;

        -- Rejected batch arrays for FORALL
        r_load_run_id   t_num_arr;
        r_row_no        t_num_arr;
        r_reason_code   t_str50_arr;
        r_reason_text   t_str500_arr;
        r_raw_payload   t_str4000_arr;

        v_valid_idx     PLS_INTEGER;
        v_rej_idx       PLS_INTEGER;

        v_code          VARCHAR2(60);
        v_lat           NUMBER;
        v_lon           NUMBER;
        v_yr_num        NUMBER;
        v_yr_clean      NUMBER(4);
        v_dist_key      VARCHAR2(200);
        v_prov_key      VARCHAR2(200);
        v_dist_id       NUMBER;
        v_type_key      VARCHAR2(200);
        v_type_id       NUMBER;
        v_stat_code     VARCHAR2(30);
        v_stat_id       NUMBER;
        v_reject_code   VARCHAR2(50);
        v_reject_text   VARCHAR2(500);
        v_payload       VARCHAR2(4000);
    BEGIN
        BEGIN
            SELECT source_id, status
              INTO v_source_id, v_run_status
              FROM load_run
             WHERE load_run_id = p_load_run_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pkg_errors.raise_error(pkg_errors.c_load_already_processed, 'Load run ID not found');
        END;

        IF v_run_status = 'COMPLETED' THEN
            pkg_errors.raise_error(pkg_errors.c_load_already_processed);
        END IF;

        UPDATE load_run
           SET status = 'RUNNING'
         WHERE load_run_id = p_load_run_id;

        -- Load lookup maps
        FOR rec IN (SELECT province_id, province_name, alt_name FROM province) LOOP
            v_prov_map(UPPER(TRIM(rec.province_name))) := rec.province_id;
            IF rec.alt_name IS NOT NULL THEN
                v_prov_map(UPPER(TRIM(rec.alt_name))) := rec.province_id;
            END IF;
        END LOOP;

        FOR rec IN (SELECT district_id, province_id, district_name, alt_name FROM district) LOOP
            v_dist_map(UPPER(TRIM(rec.district_name))) := rec.district_id;
            v_dist_prov_map(UPPER(TRIM(rec.district_name))) := rec.province_id;
            IF rec.alt_name IS NOT NULL THEN
                v_dist_map(UPPER(TRIM(rec.alt_name))) := rec.district_id;
                v_dist_prov_map(UPPER(TRIM(rec.alt_name))) := rec.province_id;
            END IF;
        END LOOP;

        FOR rec IN (SELECT type_id, type_code, label FROM water_source_type) LOOP
            v_type_map(UPPER(TRIM(rec.label))) := rec.type_id;
            v_type_map(UPPER(TRIM(rec.type_code))) := rec.type_id;
        END LOOP;
        v_unknown_type_id := v_type_map('UNKNOWN');

        FOR rec IN (SELECT status_id, code, label FROM functionality_status) LOOP
            v_status_map(UPPER(TRIM(rec.code))) := rec.status_id;
            v_status_map(UPPER(TRIM(rec.label))) := rec.status_id;
        END LOOP;
        v_unknown_stat_id := v_status_map('UNKNOWN');

        FOR rec IN (SELECT source_code FROM water_point) LOOP
            v_seen_codes(UPPER(TRIM(rec.source_code))) := TRUE;
        END LOOP;

        g_is_loading := TRUE;
        pkg_security.set_current_user(NULL);

        OPEN c_staged;
        LOOP
            FETCH c_staged BULK COLLECT INTO v_batch LIMIT 1000;
            EXIT WHEN v_batch.COUNT = 0;

            a_source_code.DELETE;
            a_source_id.DELETE;
            a_district_id.DELETE;
            a_type_id.DELETE;
            a_imp_stat_id.DELETE;
            a_point_name.DELETE;
            a_install_year.DELETE;
            a_latitude.DELETE;
            a_longitude.DELETE;
            a_data_origin.DELETE;
            a_report_date.DELETE;

            r_load_run_id.DELETE;
            r_row_no.DELETE;
            r_reason_code.DELETE;
            r_reason_text.DELETE;
            r_raw_payload.DELETE;

            v_valid_idx := 0;
            v_rej_idx   := 0;

            FOR i IN 1 .. v_batch.COUNT LOOP
                v_rows_read   := v_rows_read + 1;
                v_reject_code := NULL;
                v_reject_text := NULL;

                v_code     := SUBSTR(TRIM(v_batch(i).wpdx_id), 1, 60);
                v_lat      := parse_number_safe(v_batch(i).lat_deg);
                v_lon      := parse_number_safe(v_batch(i).lon_deg);
                v_dist_key := UPPER(TRIM(NVL(v_batch(i).clean_adm2, '')));
                v_prov_key := UPPER(TRIM(NVL(v_batch(i).clean_adm1, '')));

                -- Build compact raw payload for potential rejection archive
                v_payload := SUBSTR(
                    'row=' || v_batch(i).staging_row_no ||
                    '|wpdx_id=' || NVL(v_batch(i).wpdx_id, '') ||
                    '|adm1=' || NVL(v_batch(i).clean_adm1, '') ||
                    '|adm2=' || NVL(v_batch(i).clean_adm2, '') ||
                    '|lat=' || NVL(v_batch(i).lat_deg, '') ||
                    '|lon=' || NVL(v_batch(i).lon_deg, '') ||
                    '|install_year=' || NVL(v_batch(i).install_year, '') ||
                    '|water_source=' || NVL(v_batch(i).water_source_clean, '') ||
                    '|status_clean=' || NVL(v_batch(i).status_clean, ''),
                    1,
                    3900
                );

                -- Validation Rule 1: Source code present and unique
                IF v_code IS NULL THEN
                    v_reject_code := 'MISSING_SOURCE_CODE';
                    v_reject_text := 'WPdx ID (wpdx_id) is blank.';
                ELSIF v_seen_codes.EXISTS(UPPER(v_code)) THEN
                    v_reject_code := 'DUPLICATE_SOURCE_CODE';
                    v_reject_text := 'Duplicate wpdx_id encountered: ' || v_code;
                END IF;

                -- Validation Rule 2: Rwanda bounding box coordinates
                IF v_reject_code IS NULL THEN
                    IF v_lat IS NULL OR v_lon IS NULL THEN
                        v_reject_code := 'INVALID_COORDINATES';
                        v_reject_text := 'Missing or non-numeric latitude/longitude (' ||
                                         NVL(v_batch(i).lat_deg, 'NULL') || ', ' ||
                                         NVL(v_batch(i).lon_deg, 'NULL') || ').';
                    ELSIF pkg_points.f_is_valid_coordinate(v_lat, v_lon) <> 'Y' THEN
                        v_reject_code := 'INVALID_COORDINATES';
                        v_reject_text := 'Coordinates outside Rwanda bounding box: (' ||
                                         v_batch(i).lat_deg || ', ' || v_batch(i).lon_deg || ').';
                    END IF;
                END IF;

                -- Validation Rule 3: Install year (NULL allowed for WPdx gaps; non-NULL must be 1950..current year)
                v_yr_clean := NULL;
                IF v_reject_code IS NULL AND TRIM(v_batch(i).install_year) IS NOT NULL THEN
                    v_yr_num := parse_number_safe(v_batch(i).install_year);
                    IF v_yr_num IS NULL OR v_yr_num <> TRUNC(v_yr_num) OR v_yr_num < 1950 OR v_yr_num > v_curr_year THEN
                        v_reject_code := 'INVALID_INSTALL_YEAR';
                        v_reject_text := 'Install year out of range [1950..' || v_curr_year || '] or non-integer: ' ||
                                         v_batch(i).install_year;
                    ELSE
                        v_yr_clean := v_yr_num;
                    END IF;
                END IF;

                -- Validation Rule 4: District & province normalization
                v_dist_id := NULL;
                IF v_reject_code IS NULL THEN
                    IF v_dist_key IS NULL OR NOT v_dist_map.EXISTS(v_dist_key) THEN
                        v_reject_code := 'UNKNOWN_DISTRICT';
                        v_reject_text := 'District not found in DISTRICT lookup: ' || NVL(v_batch(i).clean_adm2, 'NULL');
                    ELSE
                        v_dist_id := v_dist_map(v_dist_key);
                        IF v_prov_key IS NOT NULL AND v_prov_map.EXISTS(v_prov_key) THEN
                            IF v_prov_map(v_prov_key) <> v_dist_prov_map(v_dist_key) THEN
                                v_reject_code := 'PROVINCE_MISMATCH';
                                v_reject_text := 'Province "' || v_batch(i).clean_adm1 ||
                                                 '" does not match district "' || v_batch(i).clean_adm2 || '".';
                            END IF;
                        END IF;
                    END IF;
                END IF;

                IF v_reject_code IS NOT NULL THEN
                    v_rej_idx := v_rej_idx + 1;
                    r_load_run_id(v_rej_idx) := p_load_run_id;
                    r_row_no(v_rej_idx)      := v_batch(i).staging_row_no;
                    r_reason_code(v_rej_idx) := v_reject_code;
                    r_reason_text(v_rej_idx) := v_reject_text;
                    r_raw_payload(v_rej_idx) := v_payload;
                    v_rows_rejected          := v_rows_rejected + 1;
                ELSE
                    v_seen_codes(UPPER(v_code)) := TRUE;

                    v_type_key := UPPER(TRIM(NVL(v_batch(i).water_source_clean, '')));
                    IF v_type_key IS NOT NULL AND v_type_map.EXISTS(v_type_key) THEN
                        v_type_id := v_type_map(v_type_key);
                    ELSE
                        v_type_id := v_unknown_type_id;
                    END IF;

                    v_stat_code := normalize_status_code(v_batch(i).status_clean);
                    IF v_status_map.EXISTS(v_stat_code) THEN
                        v_stat_id := v_status_map(v_stat_code);
                    ELSE
                        v_stat_id := v_unknown_stat_id;
                    END IF;

                    v_valid_idx := v_valid_idx + 1;
                    a_source_code(v_valid_idx)  := v_code;
                    a_source_id(v_valid_idx)    := v_source_id;
                    a_district_id(v_valid_idx)  := v_dist_id;
                    a_type_id(v_valid_idx)      := v_type_id;
                    a_imp_stat_id(v_valid_idx)  := v_stat_id;
                    a_point_name(v_valid_idx)   := SUBSTR(
                        NVL(NULLIF(TRIM(v_batch(i).scheme_id), ''), TRIM(v_batch(i).clean_adm2) || ' - ' || v_code),
                        1,
                        150
                    );
                    a_install_year(v_valid_idx) := v_yr_clean;
                    a_latitude(v_valid_idx)     := ROUND(v_lat, 6);
                    a_longitude(v_valid_idx)    := ROUND(v_lon, 6);
                    a_data_origin(v_valid_idx)  := 'WPDX_IMPORT';
                    a_report_date(v_valid_idx)  := parse_date_safe(v_batch(i).report_date);
                    v_rows_loaded               := v_rows_loaded + 1;
                END IF;
            END LOOP;

            IF v_valid_idx > 0 THEN
                FORALL k IN 1 .. v_valid_idx
                    INSERT INTO water_point (
                        source_code, source_id, district_id, type_id,
                        imported_status_id, reported_status_id,
                        point_name, install_year, latitude, longitude,
                        data_origin, report_date
                    ) VALUES (
                        a_source_code(k), a_source_id(k), a_district_id(k), a_type_id(k),
                        a_imp_stat_id(k), NULL,
                        a_point_name(k), a_install_year(k), a_latitude(k), a_longitude(k),
                        a_data_origin(k), a_report_date(k)
                    );
            END IF;

            IF v_rej_idx > 0 THEN
                FORALL m IN 1 .. v_rej_idx
                    INSERT INTO rejected_rows (
                        load_run_id, staging_row_no, reason_code, reason_text, raw_payload
                    ) VALUES (
                        r_load_run_id(m), r_row_no(m), r_reason_code(m), r_reason_text(m), r_raw_payload(m)
                    );
            END IF;
        END LOOP;
        CLOSE c_staged;

        g_is_loading := FALSE;

        UPDATE load_run
           SET rows_read     = v_rows_read,
               rows_loaded   = v_rows_loaded,
               rows_rejected = v_rows_rejected,
               finished_at   = SYSTIMESTAMP,
               status        = 'COMPLETED'
         WHERE load_run_id = p_load_run_id;

        COMMIT;

        DBMS_OUTPUT.PUT_LINE(
            'Load run ' || p_load_run_id || ' COMPLETED: read=' || v_rows_read ||
            ', loaded=' || v_rows_loaded || ', rejected=' || v_rows_rejected
        );
    EXCEPTION
        WHEN OTHERS THEN
            g_is_loading := FALSE;
            IF c_staged%ISOPEN THEN
                CLOSE c_staged;
            END IF;
            ROLLBACK;
            UPDATE load_run
               SET finished_at = SYSTIMESTAMP,
                   status      = 'FAILED'
             WHERE load_run_id = p_load_run_id;
            COMMIT;
            RAISE;
    END run_load;
END pkg_load;
/

GRANT EXECUTE ON pkg_load TO aquatrack_app;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name = 'PKG_LOAD'
ORDER BY object_type;

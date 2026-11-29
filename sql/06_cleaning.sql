-- =====================================================================
-- 06_cleaning.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR (after 05_staging.sql has staged the raw rows)
-- Only a Ministry analyst may clean/load data; the load report can be
-- read by an analyst or an admin (checked by CM_SECURITY_PKG).
--
-- Creates package CM_CLEAN_PKG. For each source it reads the staging
-- rows (BULK COLLECT), checks every row, and then:
--   * good rows  -> the real tables (FORALL MERGE)
--   * bad rows   -> REJECTED_ROWS, with the raw text and the reason
--                   (FORALL INSERT). Bad rows are never lost.
-- At the end the batch in LOAD_BATCHES gets its loaded/rejected counts,
-- and PRINT_LOAD_REPORT prints what was loaded and why rows were rejected.
--
-- Cleaning decisions (also explained in the report):
--   GBD
--     * country names matched through COUNTRY_ALIASES (GBD spellings)
--     * only Female rows, the 2 measures, and the 3 expected
--       metric/age combinations are accepted
--     * values rounded: numbers to 2 decimals, rates to 4 decimals
--     * the 6 values for one country/cancer/year are combined into
--       one CANCER_STATS row
--     * business rule: deaths may not exceed new cases
--   WORLD BANK
--     * blank lines and the file's footer notes are rejected
--     * country code must be one of the 54, and agree with the name
--     * Time Code must match the year (e.g. YR2020 for 2020)
--     * ".." means "no value": skipped and counted, not loaded as 0
--     * the wide file (7 indicator columns) is turned into one row
--       per country, indicator and year
--   GLOBOCAN
--     * country matched on the ISO number code; "France, La Reunion"
--       is not one of the 54 countries, so its rows are rejected
--     * the 2024 projection must equal the 2024 base value
--
-- Safe to re-run: MERGE updates rows that already exist.
-- =====================================================================

CREATE OR REPLACE PACKAGE cm_clean_pkg AS

  -- Raised when there is nothing in staging for a source
  e_nothing_staged EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_nothing_staged, -20110);

  PROCEDURE clean_gbd       (p_username IN VARCHAR2);
  PROCEDURE clean_worldbank (p_username IN VARCHAR2);
  PROCEDURE clean_globocan  (p_username IN VARCHAR2);

  -- Cleans all three sources and prints a report for each
  PROCEDURE clean_all (p_username IN VARCHAR2);

  -- Prints what was read, loaded and rejected for one batch, with reasons
  PROCEDURE print_load_report (p_username IN VARCHAR2, p_batch_id IN NUMBER);

END cm_clean_pkg;
/

CREATE OR REPLACE PACKAGE BODY cm_clean_pkg AS

  c_fetch_limit CONSTANT PLS_INTEGER := 1000;

  -- Lookup list: text -> code (e.g. 'United Republic of Tanzania' -> 'TZA')
  TYPE t_map IS TABLE OF VARCHAR2(10) INDEX BY VARCHAR2(200);
  -- "Have I seen this key before?" list, used to find duplicates
  TYPE t_seen IS TABLE OF BOOLEAN INDEX BY VARCHAR2(200);

  -- Rejected rows waiting to be written (flushed with FORALL)
  TYPE t_reject IS RECORD (
    batch_id NUMBER,
    row_no   NUMBER,
    raw_data VARCHAR2(4000),
    reason   VARCHAR2(400));
  TYPE t_rejects IS TABLE OF t_reject INDEX BY PLS_INTEGER;
  g_rejects t_rejects;

  -- ===================================================================
  -- Small helpers
  -- ===================================================================

  -- Remember a rejected row
  PROCEDURE add_reject (p_batch_id IN NUMBER, p_row_no IN NUMBER,
                        p_raw IN VARCHAR2, p_reason IN VARCHAR2) IS
    i PLS_INTEGER := g_rejects.COUNT + 1;
  BEGIN
    g_rejects(i).batch_id := p_batch_id;
    g_rejects(i).row_no   := p_row_no;
    g_rejects(i).raw_data := SUBSTR(p_raw, 1, 4000);
    g_rejects(i).reason   := SUBSTR(p_reason, 1, 400);
  END add_reject;

  -- Write all remembered rejected rows in one go
  PROCEDURE flush_rejects IS
  BEGIN
    IF g_rejects.COUNT > 0 THEN
      FORALL i IN 1 .. g_rejects.COUNT
        INSERT INTO rejected_rows (batch_id, source_row_no, raw_data, reason)
        VALUES (g_rejects(i).batch_id, g_rejects(i).row_no,
                g_rejects(i).raw_data, g_rejects(i).reason);
      g_rejects.DELETE;
    END IF;
  END flush_rejects;

  -- Is this raw value empty / the World Bank's ".." (no data)?
  FUNCTION is_missing (p_text IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    RETURN p_text IS NULL OR TRIM(p_text) IS NULL OR TRIM(p_text) = '..';
  END is_missing;

  -- Turn text into a number; p_ok = FALSE if the text is not a number
  FUNCTION parse_num (p_text IN VARCHAR2, p_ok OUT BOOLEAN) RETURN NUMBER IS
  BEGIN
    p_ok := TRUE;
    RETURN TO_NUMBER(TRIM(p_text));
  EXCEPTION
    WHEN VALUE_ERROR OR INVALID_NUMBER THEN
      p_ok := FALSE;
      RETURN NULL;
  END parse_num;

  -- Is this text a whole-number year inside the allowed range?
  FUNCTION valid_year (p_text IN VARCHAR2, p_from IN NUMBER, p_to IN NUMBER,
                       p_year OUT NUMBER) RETURN BOOLEAN IS
    v_ok BOOLEAN;
  BEGIN
    IF is_missing(p_text) THEN RETURN FALSE; END IF;
    p_year := parse_num(p_text, v_ok);
    IF NOT v_ok OR p_year IS NULL THEN RETURN FALSE; END IF;
    RETURN p_year = TRUNC(p_year) AND p_year BETWEEN p_from AND p_to;
  END valid_year;

  -- Use "." as the decimal point whatever the PC's regional settings are
  PROCEDURE set_number_format IS
  BEGIN
    EXECUTE IMMEDIATE q'[ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,']';
  END set_number_format;

  -- The batch currently in a staging table
  FUNCTION staged_batch (p_source IN VARCHAR2) RETURN NUMBER IS
    v_batch_id NUMBER;
  BEGIN
    CASE p_source
      WHEN 'GBD'      THEN SELECT MAX(batch_id) INTO v_batch_id FROM stg_gbd;
      WHEN 'WB'       THEN SELECT MAX(batch_id) INTO v_batch_id FROM stg_worldbank;
      WHEN 'GLOBOCAN' THEN SELECT MAX(batch_id) INTO v_batch_id FROM stg_globocan;
    END CASE;
    IF v_batch_id IS NULL THEN
      RAISE_APPLICATION_ERROR(-20110, 'Nothing staged for ' || p_source
        || '. Run cm_staging_pkg first.');
    END IF;
    RETURN v_batch_id;
  END staged_batch;

  -- Close a batch with its counts
  PROCEDURE finish_batch (p_batch_id IN NUMBER, p_loaded IN NUMBER, p_rejected IN NUMBER) IS
  BEGIN
    UPDATE load_batches
    SET    rows_loaded   = p_loaded,
           rows_rejected = p_rejected,
           status        = 'LOADED',
           finished_at   = SYSTIMESTAMP
    WHERE  batch_id = p_batch_id;
  END finish_batch;

  -- Mark a batch as failed (used when something unexpected goes wrong)
  PROCEDURE fail_batch (p_batch_id IN NUMBER) IS
  BEGIN
    IF p_batch_id IS NOT NULL THEN
      UPDATE load_batches SET status = 'FAILED', finished_at = SYSTIMESTAMP
      WHERE  batch_id = p_batch_id;
      COMMIT;
    END IF;
  END fail_batch;

  -- ===================================================================
  -- GBD
  -- ===================================================================
  PROCEDURE clean_gbd (p_username IN VARCHAR2) IS
    CURSOR c_stg (p_batch_id NUMBER) IS
      SELECT * FROM stg_gbd WHERE batch_id = p_batch_id ORDER BY row_no;
    TYPE t_rows IS TABLE OF stg_gbd%ROWTYPE;
    v_rows t_rows;

    -- One CANCER_STATS row being built from up to 6 raw rows
    TYPE t_stat IS RECORD (
      country_code   VARCHAR2(3),  cancer_code    VARCHAR2(10), stat_year NUMBER,
      deaths_num     NUMBER, deaths_rate    NUMBER, deaths_asr    NUMBER,
      incidence_num  NUMBER, incidence_rate NUMBER, incidence_asr NUMBER,
      raw_rows       PLS_INTEGER);
    TYPE t_stat_map  IS TABLE OF t_stat INDEX BY VARCHAR2(30);
    TYPE t_stat_list IS TABLE OF t_stat INDEX BY PLS_INTEGER;
    v_stats  t_stat_map;
    v_list   t_stat_list;

    v_country t_map;
    v_cancer  t_map;
    v_seen    t_seen;

    v_batch_id NUMBER;
    v_reason   VARCHAR2(400);
    v_raw      VARCHAR2(4000);
    v_year     NUMBER;
    v_val      NUMBER;
    v_ok       BOOLEAN;
    v_key      VARCHAR2(30);
    v_dup_key  VARCHAR2(200);
    v_loaded   PLS_INTEGER := 0;
    v_rejected PLS_INTEGER := 0;
    v_user     app_users%ROWTYPE;
  BEGIN
    -- Only an active Ministry analyst may load data
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);
    set_number_format;
    v_batch_id := staged_batch('GBD');
    g_rejects.DELETE;

    -- Lookup lists
    FOR r IN (SELECT alias_name, country_code FROM country_aliases WHERE source_code = 'GBD') LOOP
      v_country(r.alias_name) := r.country_code;
    END LOOP;
    FOR r IN (SELECT gbd_name, cancer_code FROM cancer_types) LOOP
      v_cancer(r.gbd_name) := r.cancer_code;
    END LOOP;

    OPEN c_stg(v_batch_id);
    LOOP
      FETCH c_stg BULK COLLECT INTO v_rows LIMIT c_fetch_limit;
      EXIT WHEN v_rows.COUNT = 0;

      FOR i IN 1 .. v_rows.COUNT LOOP
        v_reason := NULL;
        v_raw := v_rows(i).location_name || ',' || v_rows(i).cause_name || ','
              || v_rows(i).sex_name      || ',' || v_rows(i).measure_name || ','
              || v_rows(i).metric_name   || ',' || v_rows(i).age_name || ','
              || v_rows(i).gbd_year      || ',' || v_rows(i).val;

        -- Checks, in order; the first problem found is the reason
        IF v_rows(i).location_name IS NULL OR NOT v_country.EXISTS(v_rows(i).location_name) THEN
          v_reason := 'Unknown country name';
        ELSIF v_rows(i).cause_name IS NULL OR NOT v_cancer.EXISTS(v_rows(i).cause_name) THEN
          v_reason := 'Unknown cancer type';
        ELSIF NVL(v_rows(i).sex_name, '-') <> 'Female' THEN
          v_reason := 'Not data for women';
        ELSIF NVL(v_rows(i).measure_name, '-') NOT IN ('Deaths', 'Incidence') THEN
          v_reason := 'Unknown measure';
        ELSIF NOT (   (NVL(v_rows(i).metric_name, '-') = 'Number' AND NVL(v_rows(i).age_name, '-') = 'All ages')
                   OR (NVL(v_rows(i).metric_name, '-') = 'Rate'   AND NVL(v_rows(i).age_name, '-') IN ('All ages', 'Age-standardized'))) THEN
          v_reason := 'Unexpected metric/age combination';
        ELSIF NOT valid_year(v_rows(i).gbd_year, 1990, 2100, v_year) THEN
          v_reason := 'Invalid year';
        ELSIF is_missing(v_rows(i).val) THEN
          v_reason := 'Missing value';
        ELSE
          v_val := parse_num(v_rows(i).val, v_ok);
          IF NOT v_ok THEN
            v_reason := 'Value is not a number';
          ELSIF v_val < 0 THEN
            v_reason := 'Negative value';
          END IF;
        END IF;

        -- Duplicate check: same country, cancer, year, measure, metric and age
        IF v_reason IS NULL THEN
          v_dup_key := v_country(v_rows(i).location_name) || '|' || v_cancer(v_rows(i).cause_name)
                    || '|' || v_year || '|' || v_rows(i).measure_name
                    || '|' || v_rows(i).metric_name || '|' || v_rows(i).age_name;
          IF v_seen.EXISTS(v_dup_key) THEN
            v_reason := 'Duplicate row';
          ELSE
            v_seen(v_dup_key) := TRUE;
          END IF;
        END IF;

        IF v_reason IS NOT NULL THEN
          add_reject(v_batch_id, v_rows(i).row_no, v_raw, v_reason);
          v_rejected := v_rejected + 1;
        ELSE
          -- Put the value in the right column of its country/cancer/year row
          v_key := v_country(v_rows(i).location_name) || '|' || v_cancer(v_rows(i).cause_name) || '|' || v_year;
          IF NOT v_stats.EXISTS(v_key) THEN
            v_stats(v_key).country_code := v_country(v_rows(i).location_name);
            v_stats(v_key).cancer_code  := v_cancer(v_rows(i).cause_name);
            v_stats(v_key).stat_year    := v_year;
            v_stats(v_key).raw_rows     := 0;
          END IF;
          v_stats(v_key).raw_rows := v_stats(v_key).raw_rows + 1;

          IF v_rows(i).measure_name = 'Deaths' THEN
            IF    v_rows(i).metric_name = 'Number'        THEN v_stats(v_key).deaths_num  := ROUND(v_val, 2);
            ELSIF v_rows(i).age_name    = 'All ages'      THEN v_stats(v_key).deaths_rate := ROUND(v_val, 4);
            ELSE                                               v_stats(v_key).deaths_asr  := ROUND(v_val, 4);
            END IF;
          ELSE
            IF    v_rows(i).metric_name = 'Number'        THEN v_stats(v_key).incidence_num  := ROUND(v_val, 2);
            ELSIF v_rows(i).age_name    = 'All ages'      THEN v_stats(v_key).incidence_rate := ROUND(v_val, 4);
            ELSE                                               v_stats(v_key).incidence_asr  := ROUND(v_val, 4);
            END IF;
          END IF;
        END IF;
      END LOOP;

      flush_rejects;
    END LOOP;
    CLOSE c_stg;

    -- Business rule: deaths cannot exceed new cases.
    -- Combined rows that break it are rejected as a whole.
    v_key := v_stats.FIRST;
    WHILE v_key IS NOT NULL LOOP
      IF v_stats(v_key).deaths_num > v_stats(v_key).incidence_num THEN
        add_reject(v_batch_id, NULL,
                   v_key || ' deaths=' || v_stats(v_key).deaths_num
                         || ' cases=' || v_stats(v_key).incidence_num,
                   'Deaths exceed new cases');
        v_rejected := v_rejected + v_stats(v_key).raw_rows;
      ELSE
        v_list(v_list.COUNT + 1) := v_stats(v_key);
        v_loaded := v_loaded + v_stats(v_key).raw_rows;
      END IF;
      v_key := v_stats.NEXT(v_key);
    END LOOP;
    flush_rejects;

    -- Save the good rows (insert new, update existing)
    FORALL i IN 1 .. v_list.COUNT
      MERGE INTO cancer_stats t
      USING (SELECT v_list(i).country_code  AS country_code,
                    v_list(i).cancer_code   AS cancer_code,
                    v_list(i).stat_year     AS stat_year,
                    v_list(i).deaths_num    AS deaths_num,
                    v_list(i).deaths_rate   AS deaths_rate,
                    v_list(i).deaths_asr    AS deaths_asr,
                    v_list(i).incidence_num AS incidence_num,
                    v_list(i).incidence_rate AS incidence_rate,
                    v_list(i).incidence_asr AS incidence_asr
             FROM dual) s
      ON (t.country_code = s.country_code AND t.cancer_code = s.cancer_code AND t.stat_year = s.stat_year)
      WHEN MATCHED THEN UPDATE SET
        t.deaths_num = s.deaths_num, t.deaths_rate = s.deaths_rate, t.deaths_asr = s.deaths_asr,
        t.incidence_num = s.incidence_num, t.incidence_rate = s.incidence_rate,
        t.incidence_asr = s.incidence_asr, t.batch_id = v_batch_id
      WHEN NOT MATCHED THEN INSERT
        (country_code, cancer_code, stat_year, deaths_num, deaths_rate, deaths_asr,
         incidence_num, incidence_rate, incidence_asr, batch_id)
      VALUES
        (s.country_code, s.cancer_code, s.stat_year, s.deaths_num, s.deaths_rate, s.deaths_asr,
         s.incidence_num, s.incidence_rate, s.incidence_asr, v_batch_id);

    finish_batch(v_batch_id, v_loaded, v_rejected);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      fail_batch(v_batch_id);
      RAISE;
  END clean_gbd;

  -- ===================================================================
  -- WORLD BANK
  -- ===================================================================
  PROCEDURE clean_worldbank (p_username IN VARCHAR2) IS
    CURSOR c_stg (p_batch_id NUMBER) IS
      SELECT * FROM stg_worldbank WHERE batch_id = p_batch_id ORDER BY row_no;
    TYPE t_rows IS TABLE OF stg_worldbank%ROWTYPE;
    v_rows t_rows;

    -- One value to save
    TYPE t_value IS RECORD (
      country_code VARCHAR2(3), indicator_code VARCHAR2(30),
      value_year   NUMBER,      indicator_value NUMBER);
    TYPE t_values IS TABLE OF t_value INDEX BY PLS_INTEGER;
    v_values  t_values;      -- all good values
    v_row_val t_values;      -- values of the row being checked

    -- The 7 indicator columns, in file order
    TYPE t_codes IS VARRAY(7) OF VARCHAR2(30);
    v_codes t_codes := t_codes('SH.XPD.CHEX.PC.CD', 'SH.XPD.CHEX.GD.ZS', 'SP.DYN.LE00.IN',
                               'SP.DYN.LE00.FE.IN', 'SP.POP.TOTL', 'SH.DYN.MORT',
                               'SP.POP.TOTL.FE.IN');
    TYPE t_texts IS VARRAY(7) OF VARCHAR2(100);
    v_texts t_texts;

    v_codes_ok t_seen;       -- the 54 country codes
    v_name_map t_map;        -- World Bank name -> code
    v_seen     t_seen;

    v_batch_id NUMBER;
    v_reason   VARCHAR2(400);
    v_raw      VARCHAR2(4000);
    v_code     VARCHAR2(50);
    v_year     NUMBER;
    v_val      NUMBER;
    v_ok       BOOLEAN;
    v_loaded   PLS_INTEGER := 0;
    v_rejected PLS_INTEGER := 0;
    v_missing  PLS_INTEGER := 0;
    v_user     app_users%ROWTYPE;
  BEGIN
    -- Only an active Ministry analyst may load data
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);
    set_number_format;
    v_batch_id := staged_batch('WB');
    g_rejects.DELETE;

    FOR r IN (SELECT country_code FROM countries) LOOP
      v_codes_ok(r.country_code) := TRUE;
    END LOOP;
    FOR r IN (SELECT alias_name, country_code FROM country_aliases WHERE source_code = 'WB') LOOP
      v_name_map(r.alias_name) := r.country_code;
    END LOOP;

    OPEN c_stg(v_batch_id);
    LOOP
      FETCH c_stg BULK COLLECT INTO v_rows LIMIT c_fetch_limit;
      EXIT WHEN v_rows.COUNT = 0;

      FOR i IN 1 .. v_rows.COUNT LOOP
        v_reason := NULL;
        v_row_val.DELETE;
        v_code := TRIM(v_rows(i).country_code);
        v_texts := t_texts(v_rows(i).health_exp_pc, v_rows(i).health_exp_gdp,
                           v_rows(i).life_exp_total, v_rows(i).life_exp_female,
                           v_rows(i).pop_total, v_rows(i).under5_mort, v_rows(i).pop_female);
        v_raw := v_rows(i).time_year || ',' || v_rows(i).time_code || ',' || v_rows(i).country_name
              || ',' || v_rows(i).country_code || ',' || v_texts(1) || ',' || v_texts(2)
              || ',' || v_texts(3) || ',' || v_texts(4) || ',' || v_texts(5)
              || ',' || v_texts(6) || ',' || v_texts(7);

        IF v_code IS NULL OR LENGTH(v_code) <> 3 THEN
          v_reason := 'Not a data row (blank line or file footer note)';
        ELSIF NOT v_codes_ok.EXISTS(v_code) THEN
          v_reason := 'Country code is not one of the 54 countries';
        ELSIF v_rows(i).country_name IS NULL OR NOT v_name_map.EXISTS(v_rows(i).country_name) THEN
          v_reason := 'Unknown country name';
        ELSIF v_name_map(v_rows(i).country_name) <> v_code THEN
          v_reason := 'Country name and code disagree';
        ELSIF NOT valid_year(v_rows(i).time_year, 1960, 2100, v_year) THEN
          v_reason := 'Invalid year';
        ELSIF NVL(TRIM(v_rows(i).time_code), '-') <> 'YR' || v_year THEN
          v_reason := 'Time code does not match the year';
        ELSIF v_seen.EXISTS(v_code || '|' || v_year) THEN
          v_reason := 'Duplicate country-year row';
        ELSE
          v_seen(v_code || '|' || v_year) := TRUE;
          -- Check the 7 values; ".." is "no data" and is simply skipped
          FOR k IN 1 .. v_codes.COUNT LOOP
            IF is_missing(v_texts(k)) THEN
              v_missing := v_missing + 1;
            ELSE
              v_val := parse_num(v_texts(k), v_ok);
              IF NOT v_ok THEN
                v_reason := 'Value for ' || v_codes(k) || ' is not a number';
                EXIT;
              ELSIF v_val < 0 THEN
                v_reason := 'Negative value for ' || v_codes(k);
                EXIT;
              END IF;
              v_row_val(v_row_val.COUNT + 1).country_code := v_code;
              v_row_val(v_row_val.COUNT).indicator_code   := v_codes(k);
              v_row_val(v_row_val.COUNT).value_year       := v_year;
              v_row_val(v_row_val.COUNT).indicator_value  := ROUND(v_val, 4);
            END IF;
          END LOOP;
        END IF;

        IF v_reason IS NOT NULL THEN
          add_reject(v_batch_id, v_rows(i).row_no, v_raw, v_reason);
          v_rejected := v_rejected + 1;
        ELSE
          FOR k IN 1 .. v_row_val.COUNT LOOP
            v_values(v_values.COUNT + 1) := v_row_val(k);
          END LOOP;
          v_loaded := v_loaded + 1;
        END IF;
      END LOOP;

      flush_rejects;
    END LOOP;
    CLOSE c_stg;

    FORALL i IN 1 .. v_values.COUNT
      MERGE INTO health_indicator_values t
      USING (SELECT v_values(i).country_code    AS country_code,
                    v_values(i).indicator_code  AS indicator_code,
                    v_values(i).value_year      AS value_year,
                    v_values(i).indicator_value AS indicator_value
             FROM dual) s
      ON (t.country_code = s.country_code AND t.indicator_code = s.indicator_code
          AND t.value_year = s.value_year)
      WHEN MATCHED THEN UPDATE SET t.indicator_value = s.indicator_value, t.batch_id = v_batch_id
      WHEN NOT MATCHED THEN INSERT (country_code, indicator_code, value_year, indicator_value, batch_id)
      VALUES (s.country_code, s.indicator_code, s.value_year, s.indicator_value, v_batch_id);

    finish_batch(v_batch_id, v_loaded, v_rejected);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('World Bank: ' || v_values.COUNT || ' values loaded; '
                         || v_missing || ' cells were ".." (no data) and skipped.');
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      fail_batch(v_batch_id);
      RAISE;
  END clean_worldbank;

  -- ===================================================================
  -- GLOBOCAN
  -- ===================================================================
  PROCEDURE clean_globocan (p_username IN VARCHAR2) IS
    CURSOR c_stg (p_batch_id NUMBER) IS
      SELECT * FROM stg_globocan WHERE batch_id = p_batch_id ORDER BY row_no;
    TYPE t_rows IS TABLE OF stg_globocan%ROWTYPE;
    v_rows t_rows;

    TYPE t_proj IS RECORD (
      country_code VARCHAR2(3), cancer_code VARCHAR2(10), measure VARCHAR2(10),
      base_value   NUMBER,      proj_year   NUMBER,       predicted_value NUMBER);
    TYPE t_projs IS TABLE OF t_proj INDEX BY PLS_INTEGER;
    v_projs t_projs;

    v_iso_map  t_map;   -- ISO number (as text) -> country code
    v_name_map t_map;   -- GLOBOCAN name -> country code
    v_cancer   t_map;   -- GLOBOCAN cancer id (as text) -> cancer code
    v_seen     t_seen;

    v_batch_id NUMBER;
    v_reason   VARCHAR2(400);
    v_raw      VARCHAR2(4000);
    v_iso      NUMBER;
    v_year     NUMBER;
    v_base     NUMBER;
    v_pred     NUMBER;
    v_ok       BOOLEAN;
    v_ok2      BOOLEAN;
    v_country  VARCHAR2(3);
    v_measure  VARCHAR2(10);
    v_dup_key  VARCHAR2(200);
    v_loaded   PLS_INTEGER := 0;
    v_rejected PLS_INTEGER := 0;
    v_user     app_users%ROWTYPE;
  BEGIN
    -- Only an active Ministry analyst may load data
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);
    set_number_format;
    v_batch_id := staged_batch('GLOBOCAN');
    g_rejects.DELETE;

    FOR r IN (SELECT iso_num, country_code FROM countries) LOOP
      v_iso_map(TO_CHAR(r.iso_num)) := r.country_code;
    END LOOP;
    FOR r IN (SELECT alias_name, country_code FROM country_aliases WHERE source_code = 'GLOBOCAN') LOOP
      v_name_map(r.alias_name) := r.country_code;
    END LOOP;
    FOR r IN (SELECT globocan_id, cancer_code FROM cancer_types) LOOP
      v_cancer(TO_CHAR(r.globocan_id)) := r.cancer_code;
    END LOOP;

    OPEN c_stg(v_batch_id);
    LOOP
      FETCH c_stg BULK COLLECT INTO v_rows LIMIT c_fetch_limit;
      EXIT WHEN v_rows.COUNT = 0;

      FOR i IN 1 .. v_rows.COUNT LOOP
        v_reason := NULL;
        v_raw := v_rows(i).cancer_id || ',' || v_rows(i).cancer_label || ','
              || v_rows(i).population_id || ',' || v_rows(i).population || ','
              || v_rows(i).sex || ',' || v_rows(i).measure_type || ','
              || v_rows(i).cases_base_2024 || ',' || v_rows(i).proj_year || ','
              || v_rows(i).prediction;

        v_iso := parse_num(v_rows(i).population_id, v_ok);

        IF NOT v_ok OR v_iso IS NULL OR NOT v_iso_map.EXISTS(TO_CHAR(v_iso)) THEN
          v_reason := 'Not one of the 54 countries in scope';
        ELSE
          v_country := v_iso_map(TO_CHAR(v_iso));
          IF v_rows(i).population IS NULL OR NOT v_name_map.EXISTS(v_rows(i).population) THEN
            v_reason := 'Unknown country name';
          ELSIF v_name_map(v_rows(i).population) <> v_country THEN
            v_reason := 'Country name and code disagree';
          ELSIF v_rows(i).cancer_id IS NULL OR NOT v_cancer.EXISTS(TRIM(v_rows(i).cancer_id)) THEN
            v_reason := 'Unknown cancer type';
          ELSIF NVL(TRIM(v_rows(i).sex), '-') <> '2' THEN
            v_reason := 'Not data for women';
          ELSIF NVL(TRIM(v_rows(i).measure_type), '-') NOT IN ('0', '1') THEN
            v_reason := 'Unknown type (must be 0 = incidence or 1 = mortality)';
          ELSIF NOT valid_year(v_rows(i).proj_year, 2024, 2100, v_year) THEN
            v_reason := 'Invalid year';
          ELSE
            v_base := parse_num(v_rows(i).cases_base_2024, v_ok);
            v_pred := parse_num(v_rows(i).prediction, v_ok2);
            IF is_missing(v_rows(i).cases_base_2024) OR NOT v_ok OR v_base < 0 THEN
              v_reason := 'Invalid 2024 base value';
            ELSIF is_missing(v_rows(i).prediction) OR NOT v_ok2 OR v_pred < 0 THEN
              v_reason := 'Invalid predicted value';
            ELSIF v_year = 2024 AND v_pred <> v_base THEN
              v_reason := '2024 prediction differs from the 2024 base value';
            END IF;
          END IF;
        END IF;

        IF v_reason IS NULL THEN
          v_measure := CASE TRIM(v_rows(i).measure_type) WHEN '0' THEN 'INCIDENCE' ELSE 'MORTALITY' END;
          v_dup_key := v_country || '|' || v_cancer(TRIM(v_rows(i).cancer_id)) || '|' || v_measure || '|' || v_year;
          IF v_seen.EXISTS(v_dup_key) THEN
            v_reason := 'Duplicate row';
          ELSE
            v_seen(v_dup_key) := TRUE;
          END IF;
        END IF;

        IF v_reason IS NOT NULL THEN
          add_reject(v_batch_id, v_rows(i).row_no, v_raw, v_reason);
          v_rejected := v_rejected + 1;
        ELSE
          v_projs(v_projs.COUNT + 1).country_code := v_country;
          v_projs(v_projs.COUNT).cancer_code      := v_cancer(TRIM(v_rows(i).cancer_id));
          v_projs(v_projs.COUNT).measure          := v_measure;
          v_projs(v_projs.COUNT).base_value       := v_base;
          v_projs(v_projs.COUNT).proj_year        := v_year;
          v_projs(v_projs.COUNT).predicted_value  := v_pred;
          v_loaded := v_loaded + 1;
        END IF;
      END LOOP;

      flush_rejects;
    END LOOP;
    CLOSE c_stg;

    FORALL i IN 1 .. v_projs.COUNT
      MERGE INTO cancer_projections t
      USING (SELECT v_projs(i).country_code    AS country_code,
                    v_projs(i).cancer_code     AS cancer_code,
                    v_projs(i).measure         AS measure,
                    v_projs(i).base_value      AS base_value,
                    v_projs(i).proj_year       AS proj_year,
                    v_projs(i).predicted_value AS predicted_value
             FROM dual) s
      ON (t.country_code = s.country_code AND t.cancer_code = s.cancer_code
          AND t.measure = s.measure AND t.proj_year = s.proj_year)
      WHEN MATCHED THEN UPDATE SET
        t.base_value = s.base_value, t.predicted_value = s.predicted_value, t.batch_id = v_batch_id
      WHEN NOT MATCHED THEN INSERT
        (country_code, cancer_code, measure, base_year, base_value, proj_year, predicted_value, batch_id)
      VALUES
        (s.country_code, s.cancer_code, s.measure, 2024, s.base_value, s.proj_year, s.predicted_value, v_batch_id);

    finish_batch(v_batch_id, v_loaded, v_rejected);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      fail_batch(v_batch_id);
      RAISE;
  END clean_globocan;

  -- ===================================================================
  -- Report
  -- ===================================================================
  PROCEDURE print_load_report (p_username IN VARCHAR2, p_batch_id IN NUMBER) IS
    r        load_batches%ROWTYPE;
    v_loader app_users.username%TYPE;
    v_user   app_users%ROWTYPE;
  BEGIN
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst || ',' || cm_security_pkg.c_admin);
    SELECT * INTO r FROM load_batches WHERE batch_id = p_batch_id;
    SELECT username INTO v_loader FROM app_users WHERE user_id = r.loaded_by;

    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Batch ' || r.batch_id || ' | ' || r.source_code || ' | ' || r.file_name);
    DBMS_OUTPUT.PUT_LINE('Loaded by ' || v_loader || ' at '
                         || TO_CHAR(r.started_at, 'YYYY-MM-DD HH24:MI') || ' | status ' || r.status);
    DBMS_OUTPUT.PUT_LINE('Rows read: ' || r.rows_read || ' | loaded: ' || r.rows_loaded
                         || ' | rejected: ' || r.rows_rejected);
    FOR x IN (SELECT reason, COUNT(*) AS n
              FROM   rejected_rows
              WHERE  batch_id = p_batch_id
              GROUP  BY reason
              ORDER  BY n DESC, reason) LOOP
      DBMS_OUTPUT.PUT_LINE('   rejected ' || LPAD(x.n, 5) || '  ' || x.reason);
    END LOOP;
  END print_load_report;

  -- ===================================================================
  -- All three
  -- ===================================================================
  PROCEDURE clean_all (p_username IN VARCHAR2) IS
  BEGIN
    clean_gbd(p_username);
    clean_worldbank(p_username);
    clean_globocan(p_username);

    DBMS_OUTPUT.PUT_LINE('=== Load report ===');
    print_load_report(p_username, staged_batch('GBD'));
    print_load_report(p_username, staged_batch('WB'));
    print_load_report(p_username, staged_batch('GLOBOCAN'));
  END clean_all;

END cm_clean_pkg;
/

-- ---------------------------------------------------------------------
-- Run it and check
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC cm_clean_pkg.clean_all('analyst');

-- Expected: CANCER_STATS 3672 | HEALTH_INDICATOR_VALUES 19968 | CANCER_PROJECTIONS 2332
-- REJECTED_ROWS grows by 49 each time the data is loaded again (each load keeps its own history)
SELECT 'CANCER_STATS'            AS table_name, COUNT(*) AS row_count FROM cancer_stats            UNION ALL
SELECT 'HEALTH_INDICATOR_VALUES',                COUNT(*)              FROM health_indicator_values UNION ALL
SELECT 'CANCER_PROJECTIONS',                     COUNT(*)              FROM cancer_projections      UNION ALL
SELECT 'REJECTED_ROWS',                          COUNT(*)              FROM rejected_rows;

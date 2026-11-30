/* =====================================================================
   Rwanda Youth Employment & Labour Market Insights System
   Student : Rwigamba Irakoze Corban (20251SEN254)
   File    : 05_staging_pkg.sql
   Run as  : LFS_OWNER   (after 04_external_tables.sql)
   Purpose : 1. SOURCE_COLUMN_MAP - says, for each year, which CSV column holds
                each value we need (the column names change between years).
             2. STAGE_PKG - PL/SQL package that
                - copies every row of every external table into STG_LFS_RAW
                  as TEXT (no rule applied, nothing refused);
                - computes a SHA-256 fingerprint of each row (all columns
                  except the row id) so duplicates can be found in Step 3;
                - loads the unstructured documents (README text and codebook)
                  into CLOB columns and extracts code labels with REGEXP.
   ===================================================================== */

SET DEFINE OFF

BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE source_column_map PURGE';
EXCEPTION WHEN OTHERS THEN NULL;   -- first run: table does not exist yet
END;
/

-- Which source column feeds which staging column, per year
CREATE TABLE source_column_map (
  survey_year    NUMBER(4)     NOT NULL
                 CONSTRAINT fk_map_survey REFERENCES survey (survey_year),
  target_column  VARCHAR2(30)  NOT NULL,
  source_column  VARCHAR2(30)  NOT NULL,
  CONSTRAINT pk_source_column_map PRIMARY KEY (survey_year, target_column),
  CONSTRAINT ck_map_target CHECK (target_column IN (
     'SOURCE_ROW_ID','PERSON_REF','HOUSEHOLD_REF','ROUND_RAW','PROVINCE_RAW',
     'DISTRICT_RAW','AREA_RAW','SEX_RAW','AGE_RAW','EDU_ATTENDING_RAW',
     'EDU_YEARS_RAW','ATTAINED_RAW','STATUS_RAW','WEIGHT_RAW','CASH_RAW','SECTOR_RAW')),
  CONSTRAINT ck_map_upper CHECK (source_column = UPPER(source_column))
);
COMMENT ON TABLE source_column_map IS 'Which CSV column feeds which staging column, per survey year';

/* Mapping decisions (from the codebooks and documentation):
   - district: DISTRICT in 2017, 2018, 2020; CODE_DIS in the other years
   - urban/rural: UR (2017-18), CODE_UR (2020-25); 2019 has none
   - annual weight: WEIGHT2, except 2019 where WEIGHT is the annual weight
   - person id: PID; 2019 uses PKEY; 2025 has no PID so HHID is used
   - education completed (ATTAINED) is missing in 2017-18 -> derived in Step 3
   - income (CASH) is missing in 2019 and 2021
   - economic sector: INDD03 in every year                                     */
-- 2017
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'PERSON_REF', 'PID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'HOUSEHOLD_REF', 'PSU_NO');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'ROUND_RAW', 'PHASE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'PROVINCE_RAW', 'PROVINCE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'DISTRICT_RAW', 'DISTRICT');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'AREA_RAW', 'UR');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'EDU_ATTENDING_RAW', 'B02A');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'EDU_YEARS_RAW', 'B02B');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'WEIGHT_RAW', 'WEIGHT2');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'CASH_RAW', 'CASH');
-- 2018
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'PERSON_REF', 'PID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'HOUSEHOLD_REF', 'PSU_NO');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'ROUND_RAW', 'PHASE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'PROVINCE_RAW', 'PROVINCE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'DISTRICT_RAW', 'DISTRICT');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'AREA_RAW', 'UR');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'EDU_ATTENDING_RAW', 'B02A');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'EDU_YEARS_RAW', 'B02B');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'WEIGHT_RAW', 'WEIGHT2');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'CASH_RAW', 'CASH');
-- 2019
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'PERSON_REF', 'PKEY');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'PROVINCE_RAW', 'PROVINCE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'DISTRICT_RAW', 'CODE_DIS');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'EDU_ATTENDING_RAW', 'B02A');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'EDU_YEARS_RAW', 'B02B');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'ATTAINED_RAW', 'ATTAINED');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'WEIGHT_RAW', 'WEIGHT');
-- 2020
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'PERSON_REF', 'PID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'HOUSEHOLD_REF', 'PSU_NO');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'ROUND_RAW', 'LFS_ROUND');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'DISTRICT_RAW', 'DISTRICT');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'AREA_RAW', 'CODE_UR');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'ATTAINED_RAW', 'ATTAINED');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'WEIGHT_RAW', 'WEIGHT2');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'CASH_RAW', 'CASH');
-- 2021
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'PERSON_REF', 'PID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'HOUSEHOLD_REF', 'HHID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'ROUND_RAW', 'LFS_ROUND');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'PROVINCE_RAW', 'PROVINCE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'DISTRICT_RAW', 'CODE_DIS');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'AREA_RAW', 'CODE_UR');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'EDU_ATTENDING_RAW', 'B02A');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'EDU_YEARS_RAW', 'B02B');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'ATTAINED_RAW', 'ATTAINED');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'WEIGHT_RAW', 'WEIGHT2');
-- 2022
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'PERSON_REF', 'PID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'HOUSEHOLD_REF', 'HHID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'PROVINCE_RAW', 'PROVINCE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'DISTRICT_RAW', 'CODE_DIS');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'AREA_RAW', 'CODE_UR');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'EDU_ATTENDING_RAW', 'B02A');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'EDU_YEARS_RAW', 'B02B');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'ATTAINED_RAW', 'ATTAINED');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'WEIGHT_RAW', 'WEIGHT2');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'CASH_RAW', 'CASH');
-- 2023
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'PERSON_REF', 'PID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'HOUSEHOLD_REF', 'HHID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'PROVINCE_RAW', 'PROVINCE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'DISTRICT_RAW', 'CODE_DIS');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'AREA_RAW', 'CODE_UR');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'EDU_ATTENDING_RAW', 'B02A');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'EDU_YEARS_RAW', 'B02B');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'ATTAINED_RAW', 'ATTAINED');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'WEIGHT_RAW', 'WEIGHT2');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'CASH_RAW', 'CASH');
-- 2024
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'PERSON_REF', 'PID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'HOUSEHOLD_REF', 'HHID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'PROVINCE_RAW', 'PROVINCE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'DISTRICT_RAW', 'CODE_DIS');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'AREA_RAW', 'CODE_UR');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'EDU_ATTENDING_RAW', 'B02A');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'EDU_YEARS_RAW', 'B02B');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'ATTAINED_RAW', 'ATTAINED');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'WEIGHT_RAW', 'WEIGHT2');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'CASH_RAW', 'CASH');
-- 2025
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'SOURCE_ROW_ID', 'ID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'PERSON_REF', 'HHID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'HOUSEHOLD_REF', 'HHID');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'PROVINCE_RAW', 'PROVINCE');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'DISTRICT_RAW', 'CODE_DIS');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'AREA_RAW', 'CODE_UR');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'SEX_RAW', 'A01');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'AGE_RAW', 'A04');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'EDU_ATTENDING_RAW', 'B02A');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'EDU_YEARS_RAW', 'B02B');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'ATTAINED_RAW', 'ATTAINED');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'STATUS_RAW', 'STATUS1');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'WEIGHT_RAW', 'WEIGHT2');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'CASH_RAW', 'CASH');

-- economic sector of the job (ISIC section), same column name in every year
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2017, 'SECTOR_RAW', 'INDD03');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2018, 'SECTOR_RAW', 'INDD03');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2019, 'SECTOR_RAW', 'INDD03');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2020, 'SECTOR_RAW', 'INDD03');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2021, 'SECTOR_RAW', 'INDD03');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2022, 'SECTOR_RAW', 'INDD03');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2023, 'SECTOR_RAW', 'INDD03');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2024, 'SECTOR_RAW', 'INDD03');
INSERT INTO source_column_map (survey_year, target_column, source_column) VALUES (2025, 'SECTOR_RAW', 'INDD03');
COMMIT;

/* =====================================================================
   PACKAGE STAGE_PKG
   ===================================================================== */
CREATE OR REPLACE PACKAGE stage_pkg AS

  -- custom error codes used by this package
  c_err_no_ext_table  CONSTANT PLS_INTEGER := -20101;
  c_err_no_mapping    CONSTANT PLS_INTEGER := -20102;
  c_err_bad_mapping   CONSTANT PLS_INTEGER := -20103;
  c_err_no_file       CONSTANT PLS_INTEGER := -20104;

  -- copy one survey year from its external table into STG_LFS_RAW
  PROCEDURE stage_year (p_year IN survey.survey_year%TYPE,
                        p_rows OUT PLS_INTEGER);

  -- stage every year listed in SURVEY and print a summary
  PROCEDURE stage_all;

  -- read a text file from LFS_DATA_DIR into a CLOB
  FUNCTION file_to_clob (p_file_name IN VARCHAR2) RETURN CLOB;

  -- load README + codebook of one year and extract its code labels
  PROCEDURE load_documents (p_year IN survey.survey_year%TYPE);

  -- load documents for every year and print a summary
  PROCEDURE load_all_documents;

  -- extract "code = label" pairs from the codebook descriptions of one year
  FUNCTION parse_code_labels (p_year IN survey.survey_year%TYPE) RETURN PLS_INTEGER;

END stage_pkg;
/

CREATE OR REPLACE PACKAGE BODY stage_pkg AS

  -- -----------------------------------------------------------------
  PROCEDURE stage_year (p_year IN survey.survey_year%TYPE,
                        p_rows OUT PLS_INTEGER) IS
    v_ext       VARCHAR2(30) := 'EXT_LFS_' || p_year;
    v_targets   VARCHAR2(4000);       -- , PERSON_REF, SEX_RAW ...
    v_sources   VARCHAR2(4000);       -- , e."PID", e."A01" ...
    v_all_cols  CLOB;                 -- e."ID"||','||e."PSU_NO"||... (original line)
    v_no_id     CLOB;                 -- same without ID (duplicate fingerprint)
    v_first_all BOOLEAN := TRUE;
    v_first_nid BOOLEAN := TRUE;
    v_count     PLS_INTEGER;
    v_sql       CLOB;

    -- explicit cursor: the mapping rows of this year
    CURSOR c_map IS
      SELECT target_column, source_column
      FROM   source_column_map
      WHERE  survey_year = p_year
      ORDER  BY target_column;
  BEGIN
    -- 1. the external table must exist
    SELECT COUNT(*) INTO v_count
    FROM   user_external_tables
    WHERE  table_name = v_ext;
    IF v_count = 0 THEN
      RAISE_APPLICATION_ERROR(c_err_no_ext_table,
        'External table ' || v_ext || ' does not exist. Run 04_external_tables.sql first.');
    END IF;

    -- 2. build the column lists from the mapping table
    FOR m IN c_map LOOP
      SELECT COUNT(*) INTO v_count
      FROM   user_tab_columns
      WHERE  table_name = v_ext AND column_name = m.source_column;
      IF v_count = 0 THEN
        RAISE_APPLICATION_ERROR(c_err_bad_mapping,
          'Mapping for ' || p_year || ' says ' || m.target_column || ' comes from column '
          || m.source_column || ', but ' || v_ext || ' has no such column.');
      END IF;
      v_targets := v_targets || ', ' || m.target_column;
      v_sources := v_sources || ', e."' || m.source_column || '"';
    END LOOP;

    IF v_targets IS NULL THEN
      RAISE_APPLICATION_ERROR(c_err_no_mapping,
        'No column mapping found for survey year ' || p_year || ' in SOURCE_COLUMN_MAP.');
    END IF;

    -- 3. build the "original line" and the fingerprint from ALL columns
    FOR c IN (SELECT column_name
              FROM   user_tab_columns
              WHERE  table_name = v_ext
              ORDER  BY column_id) LOOP
      IF NOT v_first_all THEN
        v_all_cols := v_all_cols || q'[||','||]';
      END IF;
      v_all_cols  := v_all_cols || 'e."' || c.column_name || '"';
      v_first_all := FALSE;

      IF c.column_name <> 'ID' THEN
        IF NOT v_first_nid THEN
          v_no_id := v_no_id || q'[||'|'||]';
        END IF;
        v_no_id     := v_no_id || 'e."' || c.column_name || '"';
        v_first_nid := FALSE;
      END IF;
    END LOOP;

    -- 4. one set-based INSERT ... SELECT (fast for 100,000 rows)
    v_sql := 'INSERT INTO stg_lfs_raw (survey_year' || v_targets || ', row_hash, raw_record) '
          || 'SELECT ' || p_year || v_sources
          || ', RAWTOHEX(STANDARD_HASH(' || v_no_id || ', ''SHA256''))'
          || ', SUBSTR(' || v_all_cols || ', 1, 4000)'
          || ' FROM ' || v_ext || ' e';

    DELETE FROM stg_lfs_raw WHERE survey_year = p_year;   -- re-runnable
    EXECUTE IMMEDIATE v_sql;
    p_rows := SQL%ROWCOUNT;
    COMMIT;
  END stage_year;

  -- -----------------------------------------------------------------
  PROCEDURE stage_all IS
    v_rows  PLS_INTEGER;
    v_total PLS_INTEGER := 0;
    v_start NUMBER;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('STAGING: raw CSV rows -> STG_LFS_RAW');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 46, '-'));
    DBMS_OUTPUT.PUT_LINE(RPAD('Year', 8) || LPAD('Rows staged', 14) || LPAD('Seconds', 10));
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 46, '-'));
    FOR s IN (SELECT survey_year FROM survey ORDER BY survey_year) LOOP
      v_start := DBMS_UTILITY.GET_TIME;
      stage_year(s.survey_year, v_rows);
      v_total := v_total + v_rows;
      DBMS_OUTPUT.PUT_LINE(RPAD(s.survey_year, 8)
        || LPAD(TO_CHAR(v_rows, '999,999'), 14)
        || LPAD(TO_CHAR((DBMS_UTILITY.GET_TIME - v_start) / 100, '990.0'), 10));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 46, '-'));
    DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL', 8) || LPAD(TO_CHAR(v_total, '999,999'), 14));
  END stage_all;

  -- -----------------------------------------------------------------
  FUNCTION file_to_clob (p_file_name IN VARCHAR2) RETURN CLOB IS
    v_file     BFILE := BFILENAME('LFS_DATA_DIR', p_file_name);
    v_clob     CLOB;
    v_dest_off INTEGER := 1;
    v_src_off  INTEGER := 1;
    v_lang     INTEGER := DBMS_LOB.DEFAULT_LANG_CTX;
    v_warning  INTEGER;
  BEGIN
    IF DBMS_LOB.FILEEXISTS(v_file) = 0 THEN
      RAISE_APPLICATION_ERROR(c_err_no_file,
        'File ' || p_file_name || ' was not found in folder LFS_DATA_DIR.');
    END IF;
    DBMS_LOB.CREATETEMPORARY(v_clob, TRUE);
    DBMS_LOB.FILEOPEN(v_file, DBMS_LOB.FILE_READONLY);
    DBMS_LOB.LOADCLOBFROMFILE(v_clob, v_file, DBMS_LOB.LOBMAXSIZE,
                              v_dest_off, v_src_off,
                              NLS_CHARSET_ID('AL32UTF8'), v_lang, v_warning);
    DBMS_LOB.FILECLOSE(v_file);
    RETURN v_clob;
  EXCEPTION
    WHEN OTHERS THEN
      IF DBMS_LOB.FILEISOPEN(v_file) = 1 THEN
        DBMS_LOB.FILECLOSE(v_file);
      END IF;
      RAISE;
  END file_to_clob;

  -- -----------------------------------------------------------------
  FUNCTION parse_code_labels (p_year IN survey.survey_year%TYPE) RETURN PLS_INTEGER IS
    -- "11 = Nyarugenge, 12 = Gasabo" -> code (group 1) and label (group 2)
    c_pattern CONSTANT VARCHAR2(40) := '(\d+)\s*=\s*([^,;.]+)';
    v_matches PLS_INTEGER;
    v_code    VARCHAR2(10);
    v_text    VARCHAR2(200);
    v_added   PLS_INTEGER := 0;
  BEGIN
    DELETE FROM code_label WHERE survey_year = p_year;

    FOR e IN (SELECT variable_name, description
              FROM   codebook_entry
              WHERE  survey_year = p_year
              AND    REGEXP_LIKE(description, '\d+\s*=\s*')) LOOP
      v_matches := REGEXP_COUNT(e.description, c_pattern);
      FOR i IN 1 .. v_matches LOOP
        v_code := REGEXP_SUBSTR(e.description, c_pattern, 1, i, NULL, 1);
        v_text := SUBSTR(TRIM(REGEXP_SUBSTR(e.description, c_pattern, 1, i, NULL, 2)), 1, 200);
        BEGIN
          INSERT INTO code_label (survey_year, variable_name, code_value, code_text)
          VALUES (p_year, e.variable_name, v_code, v_text);
          v_added := v_added + 1;
        EXCEPTION
          WHEN DUP_VAL_ON_INDEX THEN NULL;   -- same code written twice in one description
        END;
      END LOOP;
    END LOOP;
    RETURN v_added;
  END parse_code_labels;

  -- -----------------------------------------------------------------
  PROCEDURE load_documents (p_year IN survey.survey_year%TYPE) IS
    v_readme   VARCHAR2(100) := 'readme_'   || p_year || '.txt';
    v_codebook VARCHAR2(100) := 'metadata_' || p_year || '.csv';
    v_labels   PLS_INTEGER;
  BEGIN
    -- point the codebook external table at this year's file (DDL, commits)
    EXECUTE IMMEDIATE 'ALTER TABLE ext_codebook LOCATION (''' || v_codebook || ''')';

    DELETE FROM code_label      WHERE survey_year = p_year;
    DELETE FROM codebook_entry  WHERE survey_year = p_year;
    DELETE FROM survey_document WHERE survey_year = p_year;

    -- unstructured documents, stored whole as CLOB
    INSERT INTO survey_document (survey_year, doc_type, file_name, content)
    VALUES (p_year, 'README', v_readme, file_to_clob(v_readme));

    INSERT INTO survey_document (survey_year, doc_type, file_name, content)
    VALUES (p_year, 'CODEBOOK', v_codebook, file_to_clob(v_codebook));

    -- semi-structured codebook: one row per variable.
    -- Dynamic SQL on purpose: we ALTER ext_codebook above, and a static
    -- reference would make Oracle invalidate this package while it runs.
    EXECUTE IMMEDIATE
      'INSERT INTO codebook_entry (survey_year, variable_name, data_type, description)
       SELECT :y, UPPER(TRIM("COLUMN_NAME")), TRIM("DATA_TYPE"), TRIM("DESCRIPTION")
       FROM   ext_codebook
       WHERE  "COLUMN_NAME" IS NOT NULL'
      USING p_year;

    v_labels := parse_code_labels(p_year);
    COMMIT;
  END load_documents;

  -- -----------------------------------------------------------------
  PROCEDURE load_all_documents IS
    v_vars   PLS_INTEGER;
    v_labels PLS_INTEGER;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('UNSTRUCTURED DOCUMENTS -> SURVEY_DOCUMENT / CODEBOOK_ENTRY / CODE_LABEL');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 50, '-'));
    DBMS_OUTPUT.PUT_LINE(RPAD('Year', 8) || LPAD('Documents', 12) || LPAD('Variables', 12) || LPAD('Labels', 10));
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 50, '-'));
    FOR s IN (SELECT survey_year FROM survey ORDER BY survey_year) LOOP
      load_documents(s.survey_year);
      SELECT COUNT(*) INTO v_vars   FROM codebook_entry WHERE survey_year = s.survey_year;
      SELECT COUNT(*) INTO v_labels FROM code_label     WHERE survey_year = s.survey_year;
      DBMS_OUTPUT.PUT_LINE(RPAD(s.survey_year, 8) || LPAD('2', 12)
        || LPAD(v_vars, 12) || LPAD(v_labels, 10));
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 50, '-'));
  END load_all_documents;

END stage_pkg;
/

SHOW ERRORS PACKAGE BODY stage_pkg

-- ---------- verification ----------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('STAGE_PKG', 'SOURCE_COLUMN_MAP')
ORDER  BY object_type;

SELECT survey_year, COUNT(*) AS mapped_columns
FROM   source_column_map
GROUP  BY survey_year
ORDER  BY survey_year;

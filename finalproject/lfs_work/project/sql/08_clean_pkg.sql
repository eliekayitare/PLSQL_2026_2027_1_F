/* =====================================================================
   File    : 08_clean_pkg.sql            Run as: LFS_OWNER
   Purpose : CLEAN_PKG moves rows from STG_LFS_RAW (text) to RESPONDENT
             (clean). A row that fails a rule goes to REJECTED_RECORD with
             its reason. So: staged = loaded + rejected + excluded.
   How     : 1. the cursor converts the text to numbers and looks up codes
             2. check_row() returns the reason a row is bad (or NULL if OK)
             3. BULK COLLECT reads 5,000 rows at a time,
                FORALL writes the good and the bad rows in bulk
             4. if the database still refuses a good row (a constraint),
                SAVE EXCEPTIONS turns it into a reject (DB_CONSTRAINT)
   ===================================================================== */

-- ---------- load report: one line per load, with a balance check ----------
CREATE OR REPLACE VIEW v_load_report AS
SELECT batch_id, survey_year, started_by, started_at, status,
       rows_staged, rows_loaded, rows_rejected, rows_excluded,
       ROUND(100 * rows_loaded / NULLIF(rows_staged, 0), 2) AS pct_loaded,
       CASE WHEN rows_staged = rows_loaded + rows_rejected + rows_excluded
            THEN 'OK' ELSE 'NOT BALANCED' END AS balance_check,
       error_message
FROM   load_batch;

-- ---------- rejected rows grouped by reason ----------
CREATE OR REPLACE VIEW v_reject_summary AS
SELECT survey_year, reject_category, reason_code,
       COUNT(*) AS rows_count, MIN(reason_text) AS example_reason
FROM   rejected_record
GROUP  BY survey_year, reject_category, reason_code;

CREATE OR REPLACE PACKAGE clean_pkg AS
  g_reloading BOOLEAN := FALSE;  -- TRUE while a year is reloaded (used by a Step 5 trigger)

  FUNCTION  clean_year (p_year IN NUMBER, p_username IN VARCHAR2 DEFAULT 'admin') RETURN NUMBER;
  PROCEDURE clean_all  (p_username IN VARCHAR2 DEFAULT 'admin');
END clean_pkg;
/

CREATE OR REPLACE PACKAGE BODY clean_pkg AS

  -- Staged rows of one year, already converted to numbers.
  -- TO_NUMBER(... DEFAULT NULL ON CONVERSION ERROR) gives NULL for text like 'twenty';
  -- bad_format = 'Y' remembers that a value was not a number.
  CURSOR c_stg (p_year NUMBER) IS
    SELECT s.source_row_id, s.person_ref, s.raw_record,
           TO_NUMBER(s.age_raw      DEFAULT NULL ON CONVERSION ERROR) AS age,
           TO_NUMBER(s.sex_raw      DEFAULT NULL ON CONVERSION ERROR) AS sex,
           TO_NUMBER(s.district_raw DEFAULT NULL ON CONVERSION ERROR) AS district,
           TO_NUMBER(s.province_raw DEFAULT NULL ON CONVERSION ERROR) AS province,
           TO_NUMBER(s.area_raw     DEFAULT NULL ON CONVERSION ERROR) AS area,
           TO_NUMBER(s.status_raw   DEFAULT NULL ON CONVERSION ERROR) AS status,
           TO_NUMBER(s.weight_raw   DEFAULT NULL ON CONVERSION ERROR) AS weight,
           TO_NUMBER(s.cash_raw     DEFAULT NULL ON CONVERSION ERROR) AS cash,
           TO_NUMBER(s.round_raw    DEFAULT NULL ON CONVERSION ERROR) AS survey_round,
           TO_NUMBER(s.attained_raw DEFAULT NULL ON CONVERSION ERROR) AS attained,
           TO_NUMBER(s.sector_raw   DEFAULT NULL ON CONVERSION ERROR) AS sector,
           util_pkg.derive_education(
             TO_NUMBER(s.edu_attending_raw DEFAULT NULL ON CONVERSION ERROR),
             TO_NUMBER(s.edu_years_raw     DEFAULT NULL ON CONVERSION ERROR)) AS edu_derived_value,
           CASE WHEN VALIDATE_CONVERSION(s.source_row_id AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.age_raw       AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.sex_raw       AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.district_raw  AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.status_raw    AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.weight_raw    AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.cash_raw      AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.province_raw  AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.area_raw      AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.attained_raw  AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.round_raw     AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.edu_attending_raw AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.edu_years_raw AS NUMBER) = 0
                  OR VALIDATE_CONVERSION(s.sector_raw    AS NUMBER) = 0
                THEN 'Y' ELSE 'N' END AS bad_format,
           NVL2(d.district_id, 'Y', 'N') AS district_exists,
           NVL2(l.status_id,   'Y', 'N') AS status_exists,
           NVL2(c.sector_id,   'Y', 'N') AS sector_exists,
           ROW_NUMBER()  OVER (PARTITION BY s.row_hash ORDER BY s.stg_id) AS copy_no,
           FIRST_VALUE(s.source_row_id) OVER (PARTITION BY s.row_hash ORDER BY s.stg_id) AS first_copy_id
    FROM   stg_lfs_raw s
    LEFT   JOIN district d      ON d.district_id = TO_NUMBER(s.district_raw DEFAULT NULL ON CONVERSION ERROR)
    LEFT   JOIN labour_status l ON l.status_id   = TO_NUMBER(s.status_raw   DEFAULT NULL ON CONVERSION ERROR)
    LEFT   JOIN sector c        ON c.sector_id   = TO_NUMBER(s.sector_raw   DEFAULT NULL ON CONVERSION ERROR)
    WHERE  s.survey_year = p_year
    ORDER  BY s.stg_id;

  TYPE t_rows IS TABLE OF c_stg%ROWTYPE;
  TYPE t_text IS TABLE OF VARCHAR2(500);

  e_rows_refused EXCEPTION;                     -- raised by FORALL ... SAVE EXCEPTIONS
  PRAGMA EXCEPTION_INIT(e_rows_refused, -24381);

  -- ---------------------------------------------------------------
  -- Returns WHY a row cannot be loaded, or NULL when the row is clean.
  -- The first rule that fails is the reason.
  FUNCTION check_row (r c_stg%ROWTYPE) RETURN VARCHAR2 IS
  BEGIN
    IF r.bad_format = 'Y'                         THEN RETURN 'FORMAT_ERROR';
    ELSIF r.age IS NULL OR r.sex IS NULL
       OR r.district IS NULL OR r.weight IS NULL  THEN RETURN 'MISSING_REQUIRED';
    ELSIF r.age < util_pkg.get_param('WORKING_AGE_MIN') THEN RETURN 'AGE_BELOW_WORKING_AGE';
    ELSIF r.copy_no > 1                           THEN RETURN 'EXACT_DUPLICATE';
    ELSIF r.status IS NULL                        THEN RETURN 'MISSING_STATUS';
    ELSIF r.sex NOT IN (1, 2)                     THEN RETURN 'INVALID_SEX';
    ELSIF r.age > 120 OR r.age <> TRUNC(r.age)    THEN RETURN 'INVALID_AGE';
    ELSIF r.district_exists = 'N'                 THEN RETURN 'INVALID_DISTRICT';
    ELSIF r.province <> TRUNC(r.district / 10)    THEN RETURN 'PROVINCE_MISMATCH';
    ELSIF r.status_exists = 'N'                   THEN RETURN 'INVALID_STATUS';
    ELSIF r.weight <= 0                           THEN RETURN 'INVALID_WEIGHT';
    ELSIF r.area NOT IN (1, 2)                    THEN RETURN 'INVALID_AREA';
    ELSIF r.attained NOT IN (1, 2, 3, 4, 5)       THEN RETURN 'INVALID_EDUCATION';
    ELSIF r.cash < 0                              THEN RETURN 'INVALID_CASH';
    ELSIF r.sector IS NOT NULL AND r.sector_exists = 'N' THEN RETURN 'INVALID_SECTOR';
    END IF;
    RETURN NULL;   -- all rules passed
  END check_row;

  -- readable text for each reason (stored with the rejected row)
  FUNCTION reason_text (p_code VARCHAR2, r c_stg%ROWTYPE) RETURN VARCHAR2 IS
  BEGIN
    RETURN CASE p_code
      WHEN 'FORMAT_ERROR'          THEN 'A value that must be a number is not a number'
      WHEN 'MISSING_REQUIRED'      THEN 'Age, sex, district or weight is empty'
      WHEN 'AGE_BELOW_WORKING_AGE' THEN 'Age ' || r.age || ' is below the working age ('
                                            || util_pkg.get_param('WORKING_AGE_MIN') || ')'
      WHEN 'EXACT_DUPLICATE'       THEN 'Same as row id ' || r.first_copy_id || ' (all columns except id equal)'
      WHEN 'MISSING_STATUS'        THEN 'No labour force status'
      WHEN 'INVALID_SEX'           THEN 'Sex code ' || r.sex || ' is not 1 or 2'
      WHEN 'INVALID_AGE'           THEN 'Age ' || r.age || ' is not a whole number up to 120'
      WHEN 'INVALID_DISTRICT'      THEN 'District code ' || r.district || ' does not exist'
      WHEN 'PROVINCE_MISMATCH'     THEN 'Province ' || r.province || ' does not contain district ' || r.district
      WHEN 'INVALID_STATUS'        THEN 'Labour status ' || r.status || ' is not a valid category'
      WHEN 'INVALID_WEIGHT'        THEN 'Survey weight ' || r.weight || ' must be above 0'
      WHEN 'INVALID_AREA'          THEN 'Urban/rural code ' || r.area || ' is not 1 or 2'
      WHEN 'INVALID_EDUCATION'     THEN 'Education code ' || r.attained || ' is not 1-5'
      WHEN 'INVALID_CASH'          THEN 'Monthly income ' || r.cash || ' is negative'
      WHEN 'INVALID_SECTOR'        THEN 'Sector code ' || r.sector || ' is not an ISIC section (1-21)'
    END;
  END reason_text;

  -- ---------------------------------------------------------------
  FUNCTION clean_year (p_year IN NUMBER, p_username IN VARCHAR2 DEFAULT 'admin') RETURN NUMBER IS
    v_batch   NUMBER;
    v_staged  NUMBER;
    v_code    VARCHAR2(30);
    l_rows    t_rows;                       -- 5,000 staged rows
    l_good    t_rows := t_rows();           -- rows to load
    l_bad     t_rows := t_rows();           -- rows to reject
    l_reason  t_text := t_text();           -- reason code of each bad row
    l_detail  t_text := t_text();           -- readable reason of each bad row
    v_error   VARCHAR2(4000);
  BEGIN
    EXECUTE IMMEDIATE q'[ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,']';  -- files use "." decimals
    util_pkg.reset_cache;

    -- 1. open a batch (committed at once so a failure is still recorded)
    SELECT COUNT(*) INTO v_staged FROM stg_lfs_raw WHERE survey_year = p_year;
    INSERT INTO load_batch (survey_year, started_by, rows_staged)
    VALUES (p_year, p_username, v_staged)
    RETURNING batch_id INTO v_batch;
    COMMIT;

    -- 2. remove the previous load of this year (re-runnable)
    g_reloading := TRUE;
    DELETE FROM respondent      WHERE survey_year = p_year;
    DELETE FROM rejected_record WHERE survey_year = p_year;
    g_reloading := FALSE;

    -- 3. read 5,000 rows, split them, write them
    OPEN c_stg(p_year);
    LOOP
      FETCH c_stg BULK COLLECT INTO l_rows LIMIT 5000;
      EXIT WHEN l_rows.COUNT = 0;

      l_good.DELETE; l_bad.DELETE; l_reason.DELETE; l_detail.DELETE;
      FOR i IN 1 .. l_rows.COUNT LOOP
        v_code := check_row(l_rows(i));
        IF v_code IS NULL THEN
          l_good.EXTEND;   l_good(l_good.COUNT) := l_rows(i);
        ELSE
          l_bad.EXTEND;    l_bad(l_bad.COUNT)   := l_rows(i);
          l_reason.EXTEND; l_reason(l_reason.COUNT) := v_code;
          l_detail.EXTEND; l_detail(l_detail.COUNT) := reason_text(v_code, l_rows(i));
        END IF;
      END LOOP;

      BEGIN
        FORALL i IN 1 .. l_good.COUNT SAVE EXCEPTIONS
          INSERT INTO respondent
                 (survey_year, source_row_id, batch_id, person_ref, survey_round, district_id,
                  area_type, sex, age, edu_level_id, edu_derived, status_id, survey_weight, monthly_cash_rwf,
                  sector_id)
          VALUES (p_year, l_good(i).source_row_id, v_batch, l_good(i).person_ref, l_good(i).survey_round,
                  l_good(i).district,
                  CASE l_good(i).area WHEN 1 THEN 'U' WHEN 2 THEN 'R' END,
                  CASE l_good(i).sex  WHEN 1 THEN 'M' ELSE 'F' END,
                  l_good(i).age,
                  NVL(l_good(i).attained, l_good(i).edu_derived_value),
                  CASE WHEN l_good(i).attained IS NULL AND l_good(i).edu_derived_value IS NOT NULL
                       THEN 'Y' ELSE 'N' END,
                  l_good(i).status, l_good(i).weight, ROUND(l_good(i).cash, 2),
                  CASE WHEN l_good(i).status = 1 THEN l_good(i).sector END);   -- sector only for a job
      EXCEPTION
        WHEN e_rows_refused THEN               -- move each refused row to the bad list
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            l_bad.EXTEND;    l_bad(l_bad.COUNT) := l_good(SQL%BULK_EXCEPTIONS(j).ERROR_INDEX);
            l_reason.EXTEND; l_reason(l_reason.COUNT) := 'DB_CONSTRAINT';
            l_detail.EXTEND; l_detail(l_detail.COUNT) := SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE);
          END LOOP;
      END;

      FORALL i IN 1 .. l_bad.COUNT
        INSERT INTO rejected_record
               (batch_id, survey_year, source_row_id, reject_category, reason_code, reason_text, raw_record)
        VALUES (v_batch, p_year, l_bad(i).source_row_id,
                CASE l_reason(i) WHEN 'AGE_BELOW_WORKING_AGE' THEN 'OUT_OF_SCOPE'
                                 WHEN 'EXACT_DUPLICATE'       THEN 'DUPLICATE'
                                 ELSE 'INVALID' END,
                l_reason(i), l_detail(i), l_bad(i).raw_record);
    END LOOP;
    CLOSE c_stg;

    -- 4. close the batch with its totals
    UPDATE load_batch b
    SET    rows_loaded   = (SELECT COUNT(*) FROM respondent WHERE batch_id = v_batch),
           rows_rejected = (SELECT COUNT(*) FROM rejected_record
                            WHERE batch_id = v_batch AND reject_category <> 'OUT_OF_SCOPE'),
           rows_excluded = (SELECT COUNT(*) FROM rejected_record
                            WHERE batch_id = v_batch AND reject_category = 'OUT_OF_SCOPE'),
           status = 'COMPLETED', finished_at = SYSTIMESTAMP
    WHERE  batch_id = v_batch;
    COMMIT;
    RETURN v_batch;

  EXCEPTION
    WHEN OTHERS THEN
      v_error := SQLERRM;              -- SQLERRM cannot be used inside SQL, so copy it first
      ROLLBACK;
      g_reloading := FALSE;
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      UPDATE load_batch SET status = 'FAILED', finished_at = SYSTIMESTAMP,
             error_message = v_error
      WHERE  batch_id = v_batch;
      COMMIT;
      RAISE;
  END clean_year;

  -- ---------------------------------------------------------------
  PROCEDURE clean_all (p_username IN VARCHAR2 DEFAULT 'admin') IS
    v_batch NUMBER;
    v_start NUMBER;
  BEGIN
    DBMS_OUTPUT.PUT_LINE('CLEANING: STG_LFS_RAW -> RESPONDENT / REJECTED_RECORD');
    DBMS_OUTPUT.PUT_LINE('Year   Batch    Staged    Loaded  Rejected  Excluded   Balance     Sec');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 72, '-'));
    FOR y IN (SELECT DISTINCT survey_year FROM stg_lfs_raw ORDER BY survey_year) LOOP
      v_start := DBMS_UTILITY.GET_TIME;
      v_batch := clean_year(y.survey_year, p_username);
      FOR r IN (SELECT * FROM v_load_report WHERE batch_id = v_batch) LOOP
        DBMS_OUTPUT.PUT_LINE(RPAD(r.survey_year, 6) || LPAD(r.batch_id, 6)
          || LPAD(r.rows_staged, 10) || LPAD(r.rows_loaded, 10) || LPAD(r.rows_rejected, 10)
          || LPAD(r.rows_excluded, 10) || LPAD(r.balance_check, 10)
          || LPAD(ROUND((DBMS_UTILITY.GET_TIME - v_start) / 100), 8));
      END LOOP;
    END LOOP;
  END clean_all;

END clean_pkg;
/

SHOW ERRORS PACKAGE BODY clean_pkg

-- ---------- verification ----------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('CLEAN_PKG', 'V_LOAD_REPORT', 'V_REJECT_SUMMARY')
ORDER  BY object_name, object_type;

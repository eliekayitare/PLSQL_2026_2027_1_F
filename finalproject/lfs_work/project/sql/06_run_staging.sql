/* =====================================================================
   Rwanda Youth Employment & Labour Market Insights System
   Student : Rwigamba Irakoze Corban (20251SEN254)
   File    : 06_run_staging.sql
   Run as  : LFS_OWNER   (F5 in SQL Developer, takes about 1-3 minutes)
   Purpose : Run the staging, then SHOW THE ORIGINAL DATA and its problems
             before any cleaning (what the instructor asked to see).
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED
SET TIMING ON
SET LINESIZE 200
SET PAGESIZE 100

-- the CSV files use "." as decimal point (58.85), whatever the PC's language is
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

-- ================= 1. load raw rows and documents =================
EXEC stage_pkg.stage_all
EXEC stage_pkg.load_all_documents

SET TIMING OFF

-- ================= 2. every row of every file arrived =================
-- expected = number of data lines in each CSV (header excluded)
WITH expected AS (
  SELECT 2017 y, 77761 n FROM dual UNION ALL SELECT 2018, 76670 FROM dual UNION ALL
  SELECT 2019, 81778 FROM dual UNION ALL SELECT 2020, 70172 FROM dual UNION ALL
  SELECT 2021, 71947 FROM dual UNION ALL SELECT 2022, 70424 FROM dual UNION ALL
  SELECT 2023, 71849 FROM dual UNION ALL SELECT 2024, 102562 FROM dual UNION ALL
  SELECT 2025, 100852 FROM dual)
SELECT e.y AS survey_year, e.n AS rows_in_file, NVL(s.cnt, 0) AS rows_staged,
       CASE WHEN e.n = NVL(s.cnt, 0) THEN 'OK' ELSE 'MISMATCH' END AS check_result
FROM   expected e
LEFT   JOIN (SELECT survey_year, COUNT(*) cnt FROM stg_lfs_raw GROUP BY survey_year) s
       ON s.survey_year = e.y
ORDER  BY e.y;

-- ================= 3. the ORIGINAL data, exactly as in the file =================
-- 3a. straight from the CSV file through the external table (first 5 lines, first columns)
SELECT "ID", "PSU_NO", "HHID", "PID", "PROVINCE", "CODE_UR", "CODE_DIS",
       "WEIGHT2", "A01", "A04", "B02A", "STATUS1", "ATTAINED", "CASH"
FROM   ext_lfs_2024
FETCH  FIRST 5 ROWS ONLY;

-- 3b. the same rows in staging (still text, no rule applied yet)
SELECT survey_year, source_row_id, person_ref, district_raw, area_raw, sex_raw,
       age_raw, status_raw, attained_raw, weight_raw, cash_raw
FROM   stg_lfs_raw
WHERE  survey_year = 2024
ORDER  BY stg_id
FETCH  FIRST 5 ROWS ONLY;

-- 3c. the complete original line kept for each row (used later in the reject report)
SELECT survey_year, source_row_id, SUBSTR(raw_record, 1, 150) AS original_line_start
FROM   stg_lfs_raw
WHERE  survey_year = 2020
ORDER  BY stg_id
FETCH  FIRST 3 ROWS ONLY;

-- ================= 4. problems visible in the raw data (fixed in Step 3) =================
SELECT survey_year,
       COUNT(*)                                                            AS total_rows,
       SUM(CASE WHEN TO_NUMBER(age_raw) < 16 THEN 1 ELSE 0 END)           AS under_16,
       SUM(CASE WHEN status_raw IS NULL THEN 1 ELSE 0 END)                AS no_labour_status,
       COUNT(*) - COUNT(DISTINCT row_hash)                                 AS duplicate_copies,
       SUM(CASE WHEN area_raw IS NULL THEN 1 ELSE 0 END)                  AS no_urban_rural,
       SUM(CASE WHEN attained_raw IS NULL AND edu_attending_raw IS NOT NULL
                THEN 1 ELSE 0 END)                                         AS edu_to_derive,
       SUM(CASE WHEN person_ref IS NULL THEN 1 ELSE 0 END)                AS no_person_id
FROM   stg_lfs_raw
GROUP  BY survey_year
ORDER  BY survey_year;

-- 4b. example of duplicate rows: same fingerprint, different row id
SELECT survey_year, row_hash, COUNT(*) AS copies,
       LISTAGG(source_row_id, ', ') WITHIN GROUP (ORDER BY TO_NUMBER(source_row_id)) AS row_ids
FROM   stg_lfs_raw
WHERE  survey_year = 2025
GROUP  BY survey_year, row_hash
HAVING COUNT(*) > 1
ORDER  BY MIN(TO_NUMBER(source_row_id))
FETCH  FIRST 5 ROWS ONLY;

-- 4c. income outliers in the raw text
SELECT survey_year, MAX(TO_NUMBER(cash_raw)) AS max_monthly_cash_rwf,
       SUM(CASE WHEN TO_NUMBER(cash_raw) > 3000000 THEN 1 ELSE 0 END) AS above_3_million
FROM   stg_lfs_raw
WHERE  cash_raw IS NOT NULL
GROUP  BY survey_year
ORDER  BY survey_year;

-- ================= 5. UNSTRUCTURED data =================
-- 5a. documents stored as CLOB
SELECT survey_year, doc_type, file_name, DBMS_LOB.GETLENGTH(content) AS characters
FROM   survey_document
ORDER  BY survey_year, doc_type;

-- 5b. a piece of free text from a README
SELECT survey_year, DBMS_LOB.SUBSTR(content, 300, 1) AS readme_start
FROM   survey_document
WHERE  doc_type = 'README' AND survey_year = 2024;

-- 5c. codes extracted from free text with REGEXP (district codebook of 2024)
SELECT variable_name, code_value, code_text
FROM   code_label
WHERE  survey_year = 2024 AND variable_name = 'CODE_DIS'
ORDER  BY TO_NUMBER(code_value)
FETCH  FIRST 8 ROWS ONLY;

-- 5d. RECONCILIATION: our DISTRICT table vs the names parsed from the codebook
SELECT COUNT(*)                                                  AS districts,
       SUM(CASE WHEN l.code_text = d.district_name THEN 1 ELSE 0 END) AS names_matching,
       SUM(CASE WHEN l.code_text IS NULL THEN 1 ELSE 0 END)           AS missing_in_codebook
FROM   district d
LEFT   JOIN code_label l
       ON  l.survey_year = 2024
       AND l.variable_name = 'CODE_DIS'
       AND l.code_value = TO_CHAR(d.district_id);

-- 5e. free-text answers (Kinyarwanda) hidden inside the survey rows
SELECT survey_year, COUNT(*) AS rows_with_free_text
FROM   stg_lfs_raw
WHERE  REGEXP_LIKE(raw_record, '[A-Za-z]{4,}')
GROUP  BY survey_year
ORDER  BY survey_year;

SELECT survey_year, source_row_id,
       REGEXP_SUBSTR(raw_record, '[A-Za-z][A-Za-z ,'']{6,}') AS free_text_example
FROM   stg_lfs_raw
WHERE  survey_year IN (2019, 2024)
AND    REGEXP_LIKE(raw_record, '[A-Za-z]{4,}')
FETCH  FIRST 6 ROWS ONLY;

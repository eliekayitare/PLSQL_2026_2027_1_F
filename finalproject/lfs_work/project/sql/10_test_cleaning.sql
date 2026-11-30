/* =====================================================================
   File    : 10_test_cleaning.sql        Run as: LFS_OWNER
   Purpose : PROVE each cleaning rule works. The NISR data has no broken
             codes, so we add 17 TEST rows to staging (2024), each breaking
             one rule, clean 2024, and show the reason for each row.
             At the end the test rows are removed and 2024 is reloaded.
   ===================================================================== */

SET SERVEROUTPUT ON
SET LINESIZE 200

-- 1. add the test rows: valid values, except the one being tested
--    columns: id, age, sex, district, province, area, status, weight, education, income, round, test case
INSERT INTO stg_lfs_raw (survey_year, source_row_id, age_raw, sex_raw, district_raw, province_raw,
                         area_raw, status_raw, weight_raw, attained_raw, cash_raw, round_raw,
                         row_hash, raw_record)
SELECT 2024, id, age, sex, dist, prov, area, status, weight, edu, cash, round_no,
       RAWTOHEX(STANDARD_HASH('TEST' || id, 'SHA256')), 'TEST: ' || test_case
FROM (
  SELECT '900001' id, 'twenty' age, '1' sex, '11' dist, '1' prov, '1' area, '1' status, '100' weight, '3' edu,
         NULL cash, NULL round_no, 'age is text' test_case FROM dual UNION ALL
  SELECT '900002', '25',  NULL, '11', '1', '1', '1',  '100', '3', NULL,      NULL,    'sex missing'              FROM dual UNION ALL
  SELECT '900003', '12',  '1',  '11', '1', '1', '1',  '100', '3', NULL,      NULL,    'child aged 12'            FROM dual UNION ALL
  SELECT '900005', '25',  '1',  '11', '1', '1', NULL, '100', '3', NULL,      NULL,    'no labour status'         FROM dual UNION ALL
  SELECT '900006', '25',  '3',  '11', '1', '1', '1',  '100', '3', NULL,      NULL,    'sex code 3'               FROM dual UNION ALL
  SELECT '900007', '150', '1',  '11', '1', '1', '1',  '100', '3', NULL,      NULL,    'age 150'                  FROM dual UNION ALL
  SELECT '900008', '25',  '1',  '99', '9', '1', '1',  '100', '3', NULL,      NULL,    'district 99'              FROM dual UNION ALL
  SELECT '900009', '25',  '1',  '11', '5', '1', '1',  '100', '3', NULL,      NULL,    'province 5, district 11'  FROM dual UNION ALL
  SELECT '900010', '25',  '1',  '11', '1', '1', '7',  '100', '3', NULL,      NULL,    'labour status 7'          FROM dual UNION ALL
  SELECT '900011', '25',  '1',  '11', '1', '1', '1',  '0',   '3', NULL,      NULL,    'weight 0'                 FROM dual UNION ALL
  SELECT '900012', '25',  '1',  '11', '1', '3', '1',  '100', '3', NULL,      NULL,    'urban/rural code 3'       FROM dual UNION ALL
  SELECT '900013', '25',  '1',  '11', '1', '1', '1',  '100', '9', NULL,      NULL,    'education code 9'         FROM dual UNION ALL
  SELECT '900014', '25',  '1',  '11', '1', '1', '1',  '100', '3', '-500',    NULL,    'negative income'          FROM dual UNION ALL
  SELECT '900015', '25',  '1',  '11', '1', '1', '1',  '100', '3', NULL,      '12345', 'round too big for column' FROM dual UNION ALL
  SELECT '900016', '25',  '1',  '11', '1', '1', '1',  '100', '3', '5000000', NULL,    'VALID youth, high income' FROM dual
);

-- duplicate test: an exact copy of real row 1 (same fingerprint, new id)
INSERT INTO stg_lfs_raw (survey_year, source_row_id, person_ref, household_ref, province_raw,
                         district_raw, area_raw, sex_raw, age_raw, edu_attending_raw, edu_years_raw,
                         attained_raw, status_raw, weight_raw, cash_raw, row_hash, raw_record)
SELECT survey_year, '900004', person_ref, household_ref, province_raw, district_raw, area_raw,
       sex_raw, age_raw, edu_attending_raw, edu_years_raw, attained_raw, status_raw,
       weight_raw, cash_raw, row_hash, 'TEST: copy of row 1'
FROM   stg_lfs_raw
WHERE  survey_year = 2024 AND source_row_id = '1';

-- sector test: an employed person with a sector code that is not an ISIC section
INSERT INTO stg_lfs_raw (survey_year, source_row_id, age_raw, sex_raw, district_raw, province_raw, area_raw,
                         status_raw, weight_raw, attained_raw, sector_raw, row_hash, raw_record)
VALUES (2024, '900017', '25', '1', '11', '1', '1', '1', '100', '3', '99',
        RAWTOHEX(STANDARD_HASH('TEST900017', 'SHA256')), 'TEST: sector code 99');
COMMIT;

-- 2. clean 2024 with the test rows inside
EXEC DBMS_OUTPUT.PUT_LINE('batch ' || clean_pkg.clean_year(2024))

-- 3. RESULT: where did each test row go, and why?
SELECT s.source_row_id AS test_id, s.raw_record AS test_case,
       NVL(r.reject_category, 'LOADED') AS result, r.reason_code, r.reason_text
FROM   stg_lfs_raw s
LEFT   JOIN rejected_record r ON r.survey_year = 2024 AND r.source_row_id = s.source_row_id
WHERE  s.survey_year = 2024 AND s.source_row_id LIKE '9000__'
ORDER  BY s.source_row_id;

-- the valid test row: the trigger filled youth flag, age group and outlier flag
SELECT source_row_id, age, is_youth, age_group, monthly_cash_rwf, cash_outlier
FROM   respondent
WHERE  survey_year = 2024 AND source_row_id = 900016;

-- the load report still balances
SELECT rows_staged, rows_loaded, rows_rejected, rows_excluded, balance_check
FROM   v_load_report
WHERE  batch_id = (SELECT MAX(batch_id) FROM load_batch WHERE survey_year = 2024);

-- 4. clean up: remove the test rows and reload 2024 as it was
DELETE FROM stg_lfs_raw WHERE survey_year = 2024 AND source_row_id LIKE '9000__';
COMMIT;
EXEC DBMS_OUTPUT.PUT_LINE('batch ' || clean_pkg.clean_year(2024))

SELECT rows_staged, rows_loaded, rows_rejected, rows_excluded, balance_check
FROM   v_load_report
WHERE  batch_id = (SELECT MAX(batch_id) FROM load_batch WHERE survey_year = 2024);

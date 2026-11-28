/* =====================================================================
   Rwanda Youth Employment & Labour Market Insights System
   Student : Rwigamba Irakoze Corban (20251SEN254)
   File    : 09_run_cleaning.sql
   Run as  : LFS_OWNER   (F5; takes about 2-6 minutes)
   Purpose : Clean all staged years, then show the LOAD REPORT (how many
             rows were loaded, rejected and why) and prove the clean data
             gives NISR's official figures.
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED
SET TIMING ON
SET LINESIZE 200
SET PAGESIZE 100

EXEC clean_pkg.clean_all('admin')

SET TIMING OFF

-- ================= 1. LOAD REPORT (latest run of each year) =================
SELECT survey_year, batch_id, status, rows_staged, rows_loaded,
       rows_rejected, rows_excluded, pct_loaded, balance_check
FROM   v_load_report
WHERE  batch_id IN (SELECT MAX(batch_id) FROM load_batch GROUP BY survey_year)
ORDER  BY survey_year;

-- totals over all years
SELECT SUM(rows_staged) AS staged, SUM(rows_loaded) AS loaded,
       SUM(rows_rejected) AS rejected, SUM(rows_excluded) AS excluded,
       CASE WHEN SUM(rows_staged) = SUM(rows_loaded) + SUM(rows_rejected) + SUM(rows_excluded)
            THEN 'OK' ELSE 'NOT BALANCED' END AS balance_check
FROM   v_load_report
WHERE  batch_id IN (SELECT MAX(batch_id) FROM load_batch GROUP BY survey_year);

-- ================= 2. WHY rows were not loaded =================
SELECT survey_year, reject_category, reason_code, rows_count, example_reason
FROM   v_reject_summary
ORDER  BY survey_year, reject_category, reason_code;

-- 2b. a rejected duplicate, with its original line kept
SELECT survey_year, source_row_id, reason_code, reason_text,
       SUBSTR(raw_record, 1, 90) AS original_line_start
FROM   rejected_record
WHERE  reject_category = 'DUPLICATE'
ORDER  BY survey_year, TO_NUMBER(source_row_id)
FETCH  FIRST 5 ROWS ONLY;

-- ================= 3. what the clean table now holds =================
SELECT survey_year,
       COUNT(*)                                             AS respondents,
       SUM(CASE WHEN is_youth = 'Y' THEN 1 ELSE 0 END)      AS youth_16_30,
       SUM(CASE WHEN edu_derived = 'Y' THEN 1 ELSE 0 END)   AS education_derived,
       SUM(CASE WHEN edu_level_id IS NULL THEN 1 ELSE 0 END) AS education_unknown,
       SUM(CASE WHEN area_type IS NULL THEN 1 ELSE 0 END)   AS area_not_recorded,
       SUM(CASE WHEN cash_outlier = 'Y' THEN 1 ELSE 0 END)  AS income_outliers
FROM   respondent
GROUP  BY survey_year
ORDER  BY survey_year;

-- ================= 4. PROOF: clean data = NISR official figures =================
-- LFS 2021 Methodology annex, table B.6 (official):
--   population 16+ 7,718,871 | labour force 4,166,625 | employed 3,287,697 | unemployed 878,929
SELECT ROUND(SUM(survey_weight))                                          AS population_16plus,
       ROUND(SUM(CASE WHEN status_id IN (1, 2) THEN survey_weight END))   AS labour_force,
       ROUND(SUM(CASE WHEN status_id = 1 THEN survey_weight END))         AS employed,
       ROUND(SUM(CASE WHEN status_id = 2 THEN survey_weight END))         AS unemployed
FROM   respondent
WHERE  survey_year = 2021;

-- weighted unemployment rates per year (business rule 7: always weighted)
SELECT survey_year,
       ROUND(100 * SUM(CASE WHEN status_id = 2 THEN survey_weight END)
                 / SUM(CASE WHEN status_id IN (1, 2) THEN survey_weight END), 2) AS unemployment_rate,
       ROUND(100 * SUM(CASE WHEN status_id = 2 AND is_youth = 'Y' THEN survey_weight END)
                 / SUM(CASE WHEN status_id IN (1, 2) AND is_youth = 'Y' THEN survey_weight END), 2) AS youth_unemployment_rate
FROM   respondent
GROUP  BY survey_year
ORDER  BY survey_year;

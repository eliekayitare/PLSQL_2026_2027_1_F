-- =====================================================================
-- TechWorth | Step 2B: profile the raw data (READ-ONLY, changes nothing)
-- =====================================================================

-- Q1. How many rows did we get?                             
SELECT COUNT(*) AS total_rows FROM stg_survey_2025;

-- Q2. Duplicate response ids?                                  
SELECT response_id, COUNT(*) AS times_seen
  FROM stg_survey_2025
 GROUP BY response_id
HAVING COUNT(*) > 1;

-- Q3. How many blanks in the columns we must have?
SELECT SUM(CASE WHEN pay_usd    IS NULL THEN 1 ELSE 0 END) AS no_pay,
       SUM(CASE WHEN country    IS NULL THEN 1 ELSE 0 END) AS no_country,
       SUM(CASE WHEN dev_type   IS NULL THEN 1 ELSE 0 END) AS no_role,
       SUM(CASE WHEN work_exp   IS NULL THEN 1 ELSE 0 END) AS no_work_exp
  FROM stg_survey_2025;
-- Q4. Pay values that are filled but are NOT a number         
SELECT COUNT(*) AS pay_not_a_number
  FROM stg_survey_2025
 WHERE pay_usd IS NOT NULL
   AND TO_NUMBER(pay_usd DEFAULT NULL ON CONVERSION ERROR) IS NULL;

-- Q5. Pay in groups: too low, normal, too high
SELECT CASE
         WHEN pay_usd IS NULL                         THEN '0 blank'
         WHEN TO_NUMBER(pay_usd) < 1000               THEN '1 under 1,000'
         WHEN TO_NUMBER(pay_usd) <= 1000000           THEN '2 1,000 to 1,000,000'
         ELSE                                              '3 over 1,000,000'
       END AS pay_group,
       COUNT(*) AS rows_in_group
  FROM stg_survey_2025
 GROUP BY CASE
         WHEN pay_usd IS NULL                         THEN '0 blank'
         WHEN TO_NUMBER(pay_usd) < 1000               THEN '1 under 1,000'
         WHEN TO_NUMBER(pay_usd) <= 1000000           THEN '2 1,000 to 1,000,000'
         ELSE                                              '3 over 1,000,000'
       END
 ORDER BY 1;

-- Q6. Where does the middle of the pay sit? (only rows that have pay)
SELECT PERCENTILE_CONT(0.05) WITHIN GROUP (ORDER BY TO_NUMBER(pay_usd)) AS p05,
       PERCENTILE_CONT(0.50) WITHIN GROUP (ORDER BY TO_NUMBER(pay_usd)) AS median_pay,
       PERCENTILE_CONT(0.95) WITHIN GROUP (ORDER BY TO_NUMBER(pay_usd)) AS p95,
       PERCENTILE_CONT(0.99) WITHIN GROUP (ORDER BY TO_NUMBER(pay_usd)) AS p99
  FROM stg_survey_2025
 WHERE pay_usd IS NOT NULL;

-- Q7. Impossible work experience (more than 50 years)
SELECT COUNT(*) AS over_50_years, MAX(TO_NUMBER(work_exp)) AS biggest
  FROM stg_survey_2025
 WHERE TO_NUMBER(work_exp DEFAULT NULL ON CONVERSION ERROR) > 50;

-- Q8. Country names with a bad format (they end with "...")
SELECT DISTINCT country
  FROM stg_survey_2025
 WHERE country LIKE '%...';

-- Q9. Rwanda and its neighbours: rows that have pay
SELECT country, COUNT(*) AS rows_with_pay
  FROM stg_survey_2025
 WHERE pay_usd IS NOT NULL
   AND country IN ('Rwanda','Kenya','Uganda','United Republic of Tanzania','Ethiopia','Burundi')
 GROUP BY country
 ORDER BY rows_with_pay DESC;

-- what would happen to every row?
SELECT outcome, COUNT(*) AS rows_count
  FROM (
        SELECT CASE
                 WHEN pay_n IS NULL      THEN '1 NO_PAY'
                 WHEN country IS NULL    THEN '2 NO_COUNTRY'
                 WHEN dev_type IS NULL   THEN '3 NO_ROLE'
                 WHEN pay_n < 1000       THEN '4 PAY_TOO_LOW'
                 WHEN pay_n > 1000000    THEN '5 PAY_TOO_HIGH'
                 WHEN exp_n > 50         THEN '6 EXPERIENCE_TOO_HIGH'
                 ELSE                         '0 OK'
               END AS outcome
          FROM (SELECT s.country, s.dev_type,
                       TO_NUMBER(s.pay_usd  DEFAULT NULL ON CONVERSION ERROR) AS pay_n,
                       TO_NUMBER(s.work_exp DEFAULT NULL ON CONVERSION ERROR) AS exp_n
                  FROM stg_survey_2025 s)
       )
 GROUP BY outcome
 ORDER BY outcome;

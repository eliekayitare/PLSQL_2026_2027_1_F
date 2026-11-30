/* =====================================================================
   File    : 17_answers.sql              Run as: LFS_OWNER
   Purpose : The answers to questions Q1-Q5 straight from the views,
             then the findings (Q6 = prediction, Step 7). (Charts: notebook/analysis.ipynb)
   ===================================================================== */

SET LINESIZE 220
SET PAGESIZE 100

-- Q1a: youth unemployment in the latest available year
SELECT survey_year AS latest_year, youth_rate, unemployment_rate AS all_ages_rate
FROM   v_q1_trend
WHERE  survey_year = (SELECT MAX(survey_year) FROM v_q1_trend);

-- Q1b: employment indicators over time
SELECT survey_year, unemployment_rate, youth_rate, adult_rate,
       ROUND(youth_rate / adult_rate, 2) AS youth_vs_adult,
       youth_participation, youth_employment_ratio
FROM   v_q1_trend
ORDER  BY survey_year;

-- Q2a: by sex (all ages and youth)
SELECT survey_year,
       MAX(CASE sex WHEN 'Female' THEN all_ages_rate END) AS female_all,
       MAX(CASE sex WHEN 'Male'   THEN all_ages_rate END) AS male_all,
       MAX(CASE sex WHEN 'Female' THEN youth_rate END)    AS female_youth,
       MAX(CASE sex WHEN 'Male'   THEN youth_rate END)    AS male_youth
FROM   v_q2_by_sex
GROUP  BY survey_year
ORDER  BY survey_year;

-- Q2b: urban / rural (youth)
SELECT survey_year,
       MAX(CASE area WHEN 'Urban' THEN youth_rate END) AS urban_youth,
       MAX(CASE area WHEN 'Rural' THEN youth_rate END) AS rural_youth
FROM   v_q2_by_area
GROUP  BY survey_year
ORDER  BY survey_year;

-- Q2c: provinces, latest year (highest first)
SELECT province_name, all_ages_rate, youth_rate, youth_sample
FROM   v_q2_by_province
WHERE  survey_year = (SELECT MAX(survey_year) FROM v_q2_by_province)
ORDER  BY all_ages_rate DESC;

-- Q2d: districts, latest year: 5 highest youth rates
SELECT district_name, province_name, youth_rate, all_ages_rate, youth_sample
FROM   v_q2_by_district
WHERE  survey_year = (SELECT MAX(survey_year) FROM v_q2_by_district)
ORDER  BY youth_rate DESC
FETCH  FIRST 5 ROWS ONLY;

-- Q3: education, latest year
SELECT education, all_ages_rate, youth_rate, youth_employment_ratio, youth_sample
FROM   v_q3_by_education
WHERE  survey_year = (SELECT MAX(survey_year) FROM v_q3_by_education)
ORDER  BY edu_level_id;

-- Q4: highest-risk youth groups, latest year
SELECT rank_in_year, sex, area, education, youth_rate, sample_size
FROM   v_q4_high_risk_groups
WHERE  survey_year = (SELECT MAX(survey_year) FROM v_q4_high_risk_groups) AND rank_in_year <= 5
ORDER  BY rank_in_year;

-- Q5a: jobs by sector, latest year (largest first)
SELECT sector_name, jobs, youth_share, median_income, sample_size
FROM   v_q5_jobs_by_sector
WHERE  survey_year = (SELECT MAX(survey_year) FROM v_q5_jobs_by_sector)
ORDER  BY jobs DESC;

-- Q5b: evidence for job-creating investment (strongest first)
SELECT sector_name, jobs, growth_pct, youth_share, median_income, evidence_score, evidence
FROM   v_q5_sector_evidence
ORDER  BY evidence_score DESC NULLS LAST, growth_pct DESC;

-- Q5c: the national benchmarks used by Q5b
SELECT DISTINCT base_year, last_year, national_growth_pct, national_youth_share, national_median_income
FROM   v_q5_sector_evidence;

-- ================= FINDINGS =================
-- F1: young women are more unemployed than young men in every year
SELECT COUNT(*) AS years_checked,
       SUM(CASE WHEN f > m THEN 1 ELSE 0 END) AS years_women_higher,
       ROUND(AVG(f - m), 1) AS average_gap_points
FROM  (SELECT survey_year, MAX(CASE sex WHEN 'Female' THEN youth_rate END) f,
                           MAX(CASE sex WHEN 'Male'   THEN youth_rate END) m
       FROM v_q2_by_sex GROUP BY survey_year);

-- F2: education group with the highest youth rate, year by year
SELECT survey_year, education AS highest_group, youth_rate
FROM  (SELECT survey_year, education, youth_rate,
              RANK() OVER (PARTITION BY survey_year ORDER BY youth_rate DESC) AS rnk
       FROM v_q3_by_education)
WHERE  rnk = 1
ORDER  BY survey_year;

-- F3: youth unemployment peak and latest value
SELECT MAX(youth_rate) KEEP (DENSE_RANK LAST ORDER BY youth_rate)  AS peak_rate,
       MAX(survey_year) KEEP (DENSE_RANK LAST ORDER BY youth_rate) AS peak_year,
       MAX(youth_rate) KEEP (DENSE_RANK LAST ORDER BY survey_year) AS latest_rate,
       MIN(youth_rate)                                             AS lowest_rate
FROM   v_q1_trend;

/* =====================================================================
   File    : 16_analysis_views.sql       Run as: LFS_OWNER
   Purpose : Views that answer the 6 questions of the system
             (the 5 proposal questions merged with the added ones).
     Q1 What is youth unemployment today, and how has it
        changed since 2017?                      v_q1_trend          (P2 + latest year)
     Q2 How does unemployment differ by sex and
        location?                                v_q2_by_sex, v_q2_by_area,
                                                 v_q2_by_province, v_q2_by_district (P1)
     Q3 How do employment outcomes differ by
        education level?                         v_q3_by_education   (P3)
     Q4 Which groups of young people face the
        highest unemployment?                    v_q4_high_risk_groups (P4)
     Q5 Which sectors are creating jobs for young
        people, and what evidence supports
        investing in them?                       v_q5_jobs_by_sector, v_q5_sector_evidence
     Q6 What future trend does the history suggest,
        and which forecasting method is more
        reliable?                                Step 7 (P5 + backtesting)
   Every rate is WEIGHTED (business rule 7):
     unemployment rate = SUM(weights of unemployed) / SUM(weights of labour force) x 100
   sample_size = people (unweighted) behind a rate; under 100 is not reliable.
   ===================================================================== */

-- base: one row per respondent with names and the weights we add up
CREATE OR REPLACE VIEW v_lf_base AS
SELECT r.survey_year, r.is_youth, r.age_group, r.status_id,
       CASE r.sex WHEN 'M' THEN 'Male' ELSE 'Female' END                  AS sex,
       CASE r.area_type WHEN 'U' THEN 'Urban' WHEN 'R' THEN 'Rural' END   AS area,
       p.province_name, d.district_name,
       r.edu_level_id, e.edu_level_name                                    AS education,
       c.sector_name, r.monthly_cash_rwf, r.cash_outlier,
       r.survey_weight                                                     AS w_population,
       CASE WHEN s.in_labour_force = 'Y' THEN r.survey_weight ELSE 0 END  AS w_labour_force,
       CASE WHEN r.status_id = 1         THEN r.survey_weight ELSE 0 END  AS w_employed,
       CASE WHEN r.status_id = 2         THEN r.survey_weight ELSE 0 END  AS w_unemployed,
       CASE WHEN s.in_labour_force = 'Y' THEN 1 ELSE 0 END                AS in_lf
FROM   respondent r
JOIN   district d        ON d.district_id = r.district_id
JOIN   province p        ON p.province_id = d.province_id
JOIN   labour_status s   ON s.status_id   = r.status_id
LEFT   JOIN education_level e ON e.edu_level_id = r.edu_level_id
LEFT   JOIN sector c          ON c.sector_id    = r.sector_id;

-- Q1: indicators over time (unemployment, participation, employment ratio)
CREATE OR REPLACE VIEW v_q1_trend AS
SELECT survey_year,
       ROUND(100 * SUM(w_unemployed) / SUM(w_labour_force), 2) AS unemployment_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_unemployed END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_labour_force END), 2) AS youth_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'N' THEN w_unemployed END)
                 / SUM(CASE WHEN is_youth = 'N' THEN w_labour_force END), 2) AS adult_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_labour_force END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_population END), 2)   AS youth_participation,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_employed END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_population END), 2)   AS youth_employment_ratio,
       SUM(CASE WHEN is_youth = 'Y' THEN in_lf END)                          AS youth_sample
FROM   v_lf_base
GROUP  BY survey_year;

-- Q2: by sex (all ages and youth)
CREATE OR REPLACE VIEW v_q2_by_sex AS
SELECT survey_year, sex,
       ROUND(100 * SUM(w_unemployed) / SUM(w_labour_force), 2) AS all_ages_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_unemployed END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_labour_force END), 2) AS youth_rate,
       SUM(CASE WHEN is_youth = 'Y' THEN in_lf END) AS youth_sample
FROM   v_lf_base
GROUP  BY survey_year, sex;

-- Q2: urban / rural (2019 has no urban/rural data)
CREATE OR REPLACE VIEW v_q2_by_area AS
SELECT survey_year, area,
       ROUND(100 * SUM(w_unemployed) / SUM(w_labour_force), 2) AS all_ages_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_unemployed END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_labour_force END), 2) AS youth_rate,
       SUM(CASE WHEN is_youth = 'Y' THEN in_lf END) AS youth_sample
FROM   v_lf_base
WHERE  area IS NOT NULL
GROUP  BY survey_year, area;

-- Q2: provinces
CREATE OR REPLACE VIEW v_q2_by_province AS
SELECT survey_year, province_name,
       ROUND(100 * SUM(w_unemployed) / SUM(w_labour_force), 2) AS all_ages_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_unemployed END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_labour_force END), 2) AS youth_rate,
       SUM(CASE WHEN is_youth = 'Y' THEN in_lf END) AS youth_sample
FROM   v_lf_base
GROUP  BY survey_year, province_name;

-- Q2: districts
CREATE OR REPLACE VIEW v_q2_by_district AS
SELECT survey_year, province_name, district_name,
       ROUND(100 * SUM(w_unemployed) / SUM(w_labour_force), 2) AS all_ages_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_unemployed END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_labour_force END), 2) AS youth_rate,
       SUM(CASE WHEN is_youth = 'Y' THEN in_lf END) AS youth_sample
FROM   v_lf_base
GROUP  BY survey_year, province_name, district_name;

-- Q3: education completed
CREATE OR REPLACE VIEW v_q3_by_education AS
SELECT survey_year, edu_level_id, education,
       ROUND(100 * SUM(w_unemployed) / SUM(w_labour_force), 2) AS all_ages_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_unemployed END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_labour_force END), 2) AS youth_rate,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_employed END)
                 / SUM(CASE WHEN is_youth = 'Y' THEN w_population END), 2)   AS youth_employment_ratio,
       SUM(CASE WHEN is_youth = 'Y' THEN in_lf END) AS youth_sample
FROM   v_lf_base
WHERE  edu_level_id IS NOT NULL
GROUP  BY survey_year, edu_level_id, education;

-- Q4: youth groups (sex x area x education) ranked; only groups of 100+ people
CREATE OR REPLACE VIEW v_q4_high_risk_groups AS
SELECT survey_year, sex, area, education, youth_rate, sample_size,
       RANK() OVER (PARTITION BY survey_year ORDER BY youth_rate DESC) AS rank_in_year
FROM  (SELECT survey_year, sex, area, education,
              ROUND(100 * SUM(w_unemployed) / SUM(w_labour_force), 2) AS youth_rate,
              SUM(in_lf) AS sample_size
       FROM   v_lf_base
       WHERE  is_youth = 'Y' AND area IS NOT NULL AND edu_level_id IS NOT NULL
       GROUP  BY survey_year, sex, area, education
       HAVING SUM(in_lf) >= 100);

-- Q5a: jobs by economic sector (employed people only)
--   jobs          = weighted number of employed people
--   youth_share   = % of those jobs held by youth
--   median_income = median monthly cash income of employees who reported one
--                   (outliers and zero excluded; unweighted)
CREATE OR REPLACE VIEW v_q5_jobs_by_sector AS
SELECT survey_year, sector_name,
       ROUND(SUM(w_employed))                                                         AS jobs,
       ROUND(100 * SUM(CASE WHEN is_youth = 'Y' THEN w_employed END) / SUM(w_employed), 1) AS youth_share,
       MEDIAN(CASE WHEN monthly_cash_rwf > 0 AND cash_outlier = 'N' THEN monthly_cash_rwf END) AS median_income,
       COUNT(*)                                                                       AS sample_size
FROM   v_lf_base
WHERE  status_id = 1 AND sector_name IS NOT NULL
GROUP  BY survey_year, sector_name;

-- Q5b: evidence for job-creating investment, latest year vs 4 years earlier.
--   A sector meets a criterion when it is better than the national figure:
--     growth  : jobs grew faster than all jobs together
--     youth   : youth hold a larger share of its jobs than of all jobs
--     income  : its median income is at least the national median
--   evidence_score = criteria met (0-3); sectors with < 300 people are not scored.
CREATE OR REPLACE VIEW v_q5_sector_evidence AS
WITH yrs AS (SELECT MAX(survey_year) AS last_year, MAX(survey_year) - 4 AS base_year FROM respondent),
nat AS (
  SELECT ROUND(100 * (SUM(CASE WHEN b.survey_year = y.last_year THEN b.w_employed END)
                    / SUM(CASE WHEN b.survey_year = y.base_year THEN b.w_employed END) - 1), 1) AS growth,
         ROUND(100 * SUM(CASE WHEN b.survey_year = y.last_year AND b.is_youth = 'Y' THEN b.w_employed END)
                   / SUM(CASE WHEN b.survey_year = y.last_year THEN b.w_employed END), 1)       AS youth_share,
         MEDIAN(CASE WHEN b.survey_year = y.last_year AND b.status_id = 1 AND b.monthly_cash_rwf > 0
                      AND b.cash_outlier = 'N' THEN b.monthly_cash_rwf END)                      AS median_income
  FROM v_lf_base b CROSS JOIN yrs y),
sec AS (
  SELECT l.sector_name, y.last_year, y.base_year, l.jobs, l.youth_share, l.median_income, l.sample_size,
         ROUND(100 * (l.jobs / NULLIF(b.jobs, 0) - 1), 1) AS growth
  FROM   yrs y
  JOIN   v_q5_jobs_by_sector l ON l.survey_year = y.last_year
  LEFT   JOIN v_q5_jobs_by_sector b ON b.survey_year = y.base_year AND b.sector_name = l.sector_name)
SELECT s.sector_name, s.base_year, s.last_year, s.jobs, s.growth AS growth_pct, s.youth_share, s.median_income,
       s.sample_size,
       n.growth AS national_growth_pct, n.youth_share AS national_youth_share, n.median_income AS national_median_income,
       CASE WHEN s.sample_size < 300 THEN NULL
            ELSE CASE WHEN s.growth        >  n.growth        THEN 1 ELSE 0 END
               + CASE WHEN s.youth_share   >  n.youth_share   THEN 1 ELSE 0 END
               + CASE WHEN s.median_income >= n.median_income THEN 1 ELSE 0 END END AS evidence_score,
       CASE WHEN s.sample_size < 300 THEN 'Too few observations'
            ELSE RTRIM(CASE WHEN s.growth        >  n.growth        THEN 'fast job growth, ' END
                    || CASE WHEN s.youth_share   >  n.youth_share   THEN 'employs many youth, ' END
                    || CASE WHEN s.median_income >= n.median_income THEN 'pays at least the median, ' END, ', ')
       END AS evidence
FROM   sec s CROSS JOIN nat n;

/* ---------------------------------------------------------------------
   ANALYSIS_PKG: the website reads the views through this package, so the
   role check (INDICATOR_VIEW) is done in PL/SQL like every other action.
   --------------------------------------------------------------------- */
CREATE OR REPLACE PACKAGE analysis_pkg AS
  FUNCTION get_view (p_user IN VARCHAR2, p_view IN VARCHAR2) RETURN SYS_REFCURSOR;
END analysis_pkg;
/

CREATE OR REPLACE PACKAGE BODY analysis_pkg AS
  FUNCTION get_view (p_user IN VARCHAR2, p_view IN VARCHAR2) RETURN SYS_REFCURSOR IS
    v_cur SYS_REFCURSOR;
  BEGIN
    sec_pkg.authorize(p_user, 'INDICATOR_VIEW');
    -- only these views may be read (protects against SQL injection)
    IF UPPER(p_view) NOT IN ('V_Q1_TREND', 'V_Q2_BY_SEX', 'V_Q2_BY_AREA', 'V_Q2_BY_PROVINCE',
                             'V_Q2_BY_DISTRICT', 'V_Q3_BY_EDUCATION', 'V_Q4_HIGH_RISK_GROUPS',
                             'V_Q5_JOBS_BY_SECTOR', 'V_Q5_SECTOR_EVIDENCE',
                             'V_LOAD_REPORT', 'V_REJECT_SUMMARY') THEN
      RAISE_APPLICATION_ERROR(-20040, 'Unknown indicator view ' || p_view || '.');
    END IF;
    OPEN v_cur FOR 'SELECT * FROM ' || UPPER(p_view) || ' ORDER BY 1';
    RETURN v_cur;
  END get_view;
END analysis_pkg;
/

SHOW ERRORS PACKAGE BODY analysis_pkg

GRANT EXECUTE ON analysis_pkg TO lfs_app;

-- ---------- verification ----------
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name LIKE 'V\_Q%' ESCAPE '\' OR object_name IN ('V_LF_BASE', 'ANALYSIS_PKG')
ORDER  BY object_type, object_name;

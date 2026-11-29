-- =====================================================================
-- 09_views.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR
--
-- Analysis views. They answer the proposal's questions and feed both the
-- dashboard and the "ask your system" AI (which may ONLY read these
-- views). Every view shows APPROVED data only.
--
--   V_CANCER_YEARLY        base view: one row per country, cancer, year
--   V_WOMEN_LOST_RANKING   which countries lose the most women (dashboard)
--   V_TREND_CHANGE         who improved / got worse since 2000      (Q2)
--   V_MIR_RANKING          highest death-to-case ratio (MIR)        (Q3)
--   V_TOP_CASES_2024       most new cases in 2024 (GLOBOCAN)        (Q1)
--   V_SPENDING_VS_MIR      health spending per person vs MIR        (Q4)
--   V_LOW_SPEND_HIGH_MIR   low spending AND high MIR                (Q5)
--   V_OPEN_ALERTS          alerts not yet closed
--   V_LOAD_SUMMARY         what was loaded and rejected, and why
-- =====================================================================

-- ---------------------------------------------------------------------
-- Base view: approved GBD figures with readable names
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_cancer_yearly AS
SELECT s.country_code,
       c.country_name,
       c.region,
       t.cancer_name                AS cancer,
       s.cancer_code,
       s.stat_year                  AS year,
       s.deaths_num                 AS deaths,
       s.incidence_num              AS new_cases,
       s.deaths_rate                AS death_rate_per_100k,
       s.deaths_asr                 AS death_rate_age_std,
       s.incidence_asr              AS case_rate_age_std,
       s.mir_pct
FROM   cancer_stats s
JOIN   countries    c ON c.country_code = s.country_code
JOIN   cancer_types t ON t.cancer_code  = s.cancer_code
JOIN   load_batches b ON b.batch_id     = s.batch_id AND b.status = 'APPROVED';

COMMENT ON TABLE v_cancer_yearly IS
  'Approved breast and cervical cancer figures for women, one row per country, cancer and year (GBD 1990-2023). mir_pct = deaths / new cases x 100. Rates are per 100,000 women; age_std = age-standardised.';

-- ---------------------------------------------------------------------
-- Dashboard: which countries lose the most women (latest year)
-- Ranked two ways: total deaths, and age-standardised death rate
-- (the fair comparison between big and small countries).
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_women_lost_ranking AS
WITH latest AS (
  SELECT MAX(year) AS y FROM v_cancer_yearly
), d AS (
  SELECT country_code, country_name, region, year,
         ROUND(SUM(deaths))                                            AS deaths_total,
         ROUND(SUM(CASE WHEN cancer_code = 'BREAST' THEN deaths END))  AS breast_deaths,
         ROUND(SUM(CASE WHEN cancer_code = 'CERVIX' THEN deaths END))  AS cervical_deaths,
         ROUND(SUM(death_rate_age_std), 2)                             AS death_rate_age_std
  FROM   v_cancer_yearly
  WHERE  year = (SELECT y FROM latest)
  GROUP  BY country_code, country_name, region, year
), p AS (
  SELECT h.country_code, h.indicator_value AS female_population
  FROM   health_indicator_values h
  JOIN   load_batches b ON b.batch_id = h.batch_id AND b.status = 'APPROVED'
  WHERE  h.indicator_code = 'SP.POP.TOTL.FE.IN'
  AND    h.value_year = (SELECT y FROM latest)
)
SELECT d.country_code, d.country_name, d.region, d.year,
       d.deaths_total, d.breast_deaths, d.cervical_deaths,
       d.death_rate_age_std,
       p.female_population,
       ROUND(d.deaths_total / p.female_population * 100000, 2)  AS deaths_per_100k_women,
       RANK() OVER (ORDER BY d.deaths_total DESC)               AS rank_by_deaths,
       RANK() OVER (ORDER BY d.death_rate_age_std DESC)         AS rank_by_rate
FROM   d
LEFT   JOIN p ON p.country_code = d.country_code;

COMMENT ON TABLE v_women_lost_ranking IS
  'Women who died of breast + cervical cancer in the latest year, per country. rank_by_deaths ranks total deaths; rank_by_rate ranks the age-standardised death rate (fair comparison between countries of different size).';

-- ---------------------------------------------------------------------
-- Q2: change since 2000 in the age-standardised death rate and in MIR
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_trend_change AS
WITH latest AS (SELECT MAX(year) AS y FROM v_cancer_yearly),
pivoted AS (
  SELECT country_code, country_name, region, cancer, cancer_code,
         MAX(CASE WHEN year = 2000 THEN death_rate_age_std END)                    AS rate_2000,
         MAX(CASE WHEN year = (SELECT y FROM latest) THEN death_rate_age_std END)  AS rate_latest,
         MAX(CASE WHEN year = 2000 THEN mir_pct END)                               AS mir_2000,
         MAX(CASE WHEN year = (SELECT y FROM latest) THEN mir_pct END)             AS mir_latest,
         (SELECT y FROM latest)                                                    AS latest_year
  FROM   v_cancer_yearly
  GROUP  BY country_code, country_name, region, cancer, cancer_code
)
SELECT p.*,
       ROUND((rate_latest - rate_2000) / NULLIF(rate_2000, 0) * 100, 1) AS rate_change_pct,
       ROUND(mir_latest - mir_2000, 2)                                   AS mir_change_points,
       CASE WHEN (rate_latest - rate_2000) / NULLIF(rate_2000, 0) * 100 <= -5 THEN 'IMPROVING'
            WHEN (rate_latest - rate_2000) / NULLIF(rate_2000, 0) * 100 >=  5 THEN 'WORSENING'
            ELSE 'STABLE' END                                             AS trend
FROM   pivoted p;

COMMENT ON TABLE v_trend_change IS
  'Per country and cancer: age-standardised death rate in 2000 and in the latest year, % change, and trend (IMPROVING = fell 5% or more, WORSENING = rose 5% or more).';

-- ---------------------------------------------------------------------
-- Q3: highest MIR for each cancer type (latest year)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_mir_ranking AS
SELECT y.country_code, y.country_name, y.region, y.cancer, y.cancer_code, y.year,
       y.deaths, y.new_cases, y.mir_pct,
       l.mir_limit_pct,
       CASE WHEN y.mir_pct > l.mir_limit_pct THEN 'ABOVE LIMIT' ELSE 'OK' END AS limit_status,
       RANK() OVER (PARTITION BY y.cancer_code ORDER BY y.mir_pct DESC)       AS rank_in_cancer
FROM   v_cancer_yearly y
LEFT   JOIN alert_limits l ON l.cancer_code = y.cancer_code
WHERE  y.year = (SELECT MAX(year) FROM v_cancer_yearly);

COMMENT ON TABLE v_mir_ranking IS
  'Mortality-to-incidence ratio (deaths / new cases x 100) per country and cancer in the latest year, ranked within each cancer, with the alert limit.';

-- ---------------------------------------------------------------------
-- Q1: most new cases in 2024 (GLOBOCAN 2024 figures)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_top_cases_2024 AS
WITH g AS (
  SELECT p.country_code, p.cancer_code,
         MAX(CASE WHEN p.measure = 'INCIDENCE' THEN p.base_value END) AS new_cases_2024,
         MAX(CASE WHEN p.measure = 'MORTALITY' THEN p.base_value END) AS deaths_2024
  FROM   cancer_projections p
  JOIN   load_batches b ON b.batch_id = p.batch_id AND b.status = 'APPROVED'
  WHERE  p.proj_year = 2024
  GROUP  BY p.country_code, p.cancer_code
)
SELECT g.country_code, c.country_name, c.region, t.cancer_name AS cancer, g.cancer_code,
       g.new_cases_2024, g.deaths_2024,
       RANK() OVER (PARTITION BY g.cancer_code ORDER BY g.new_cases_2024 DESC) AS rank_in_cancer
FROM   g
JOIN   countries    c ON c.country_code = g.country_code
JOIN   cancer_types t ON t.cancer_code  = g.cancer_code;

COMMENT ON TABLE v_top_cases_2024 IS
  'GLOBOCAN 2024 new cases and deaths among women, per country and cancer, ranked within each cancer. Seychelles is not covered by GLOBOCAN.';

-- ---------------------------------------------------------------------
-- Q4: health spending per person vs MIR (both cancers together)
-- Spending: latest available year up to the latest cancer year.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_spending_vs_mir AS
WITH latest AS (SELECT MAX(year) AS y FROM v_cancer_yearly),
wb AS (
  SELECT h.country_code, h.indicator_code, h.value_year, h.indicator_value
  FROM   health_indicator_values h
  JOIN   load_batches b ON b.batch_id = h.batch_id AND b.status = 'APPROVED'
  WHERE  h.value_year <= (SELECT y FROM latest)
),
spend AS (
  SELECT country_code,
         MAX(value_year) AS spending_year,
         ROUND(MAX(indicator_value) KEEP (DENSE_RANK LAST ORDER BY value_year), 2) AS health_spending_per_person_usd
  FROM   wb WHERE indicator_code = 'SH.XPD.CHEX.PC.CD'
  GROUP  BY country_code
),
life AS (
  SELECT country_code,
         ROUND(MAX(indicator_value) KEEP (DENSE_RANK LAST ORDER BY value_year), 1) AS female_life_expectancy
  FROM   wb WHERE indicator_code = 'SP.DYN.LE00.FE.IN'
  GROUP  BY country_code
),
mir AS (
  SELECT country_code, country_name, region,
         ROUND(SUM(deaths) / NULLIF(SUM(new_cases), 0) * 100, 2) AS mir_both_cancers
  FROM   v_cancer_yearly
  WHERE  year = (SELECT y FROM latest)
  GROUP  BY country_code, country_name, region
)
SELECT m.country_code, m.country_name, m.region,
       s.health_spending_per_person_usd, s.spending_year,
       m.mir_both_cancers,
       l.female_life_expectancy
FROM   mir m
LEFT   JOIN spend s ON s.country_code = m.country_code
LEFT   JOIN life  l ON l.country_code = m.country_code;

COMMENT ON TABLE v_spending_vs_mir IS
  'Per country: current health spending per person (US$, latest available year), combined breast + cervical MIR in the latest year, and female life expectancy.';

-- ---------------------------------------------------------------------
-- Q5: countries that combine LOW spending with HIGH MIR
-- (below the African median for spending, above it for MIR)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_low_spend_high_mir AS
WITH med AS (
  SELECT PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY health_spending_per_person_usd) AS median_spending,
         PERCENTILE_CONT(0.5) WITHIN GROUP (ORDER BY mir_both_cancers)               AS median_mir
  FROM   v_spending_vs_mir
)
SELECT v.country_code, v.country_name, v.region,
       v.health_spending_per_person_usd, v.spending_year, v.mir_both_cancers,
       ROUND(m.median_spending, 2) AS median_spending, ROUND(m.median_mir, 2) AS median_mir
FROM   v_spending_vs_mir v
CROSS  JOIN med m
WHERE  v.health_spending_per_person_usd < m.median_spending
AND    v.mir_both_cancers > m.median_mir;

COMMENT ON TABLE v_low_spend_high_mir IS
  'Countries whose health spending per person is below the African median AND whose combined MIR is above the median: the priority list.';

-- ---------------------------------------------------------------------
-- Alerts not yet closed
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_open_alerts AS
SELECT a.alert_id, a.country_code, c.country_name, t.cancer_name AS cancer,
       a.stat_year AS year, a.mir_pct, a.mir_limit_pct, a.status, a.created_at
FROM   alerts a
JOIN   countries    c ON c.country_code = a.country_code
JOIN   cancer_types t ON t.cancer_code  = a.cancer_code
WHERE  a.status <> 'CLOSED';

COMMENT ON TABLE v_open_alerts IS
  'Alerts that are OPEN or ACKNOWLEDGED: the MIR of a country and cancer is above the limit set by an analyst.';

-- ---------------------------------------------------------------------
-- Load summary: what was loaded and rejected, and why
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_load_summary AS
SELECT b.batch_id, b.source_code, b.file_name, b.status, b.started_at,
       b.rows_read, b.rows_loaded, b.rows_rejected,
       r.reason AS rejection_reason, COUNT(r.reject_id) AS rows_with_reason
FROM   load_batches b
LEFT   JOIN rejected_rows r ON r.batch_id = b.batch_id
GROUP  BY b.batch_id, b.source_code, b.file_name, b.status, b.started_at,
          b.rows_read, b.rows_loaded, b.rows_rejected, r.reason;

COMMENT ON TABLE v_load_summary IS
  'Each data load with rows read, loaded and rejected, broken down by rejection reason.';

-- =====================================================================
-- The answers (copy these into your report)
-- =====================================================================
SET PAGESIZE 100
SET LINESIZE 200

PROMPT
PROMPT === Dashboard: top 10 countries by women lost (total deaths, latest year) ===
SELECT rank_by_deaths AS rnk, country_name, year, deaths_total, breast_deaths, cervical_deaths,
       death_rate_age_std, rank_by_rate
FROM   v_women_lost_ranking
WHERE  rank_by_deaths <= 10
ORDER  BY rank_by_deaths;

PROMPT
PROMPT === Dashboard: top 10 by age-standardised death rate ===
SELECT rank_by_rate AS rnk, country_name, death_rate_age_std, deaths_total, rank_by_deaths
FROM   v_women_lost_ranking
WHERE  rank_by_rate <= 10
ORDER  BY rank_by_rate;

PROMPT
PROMPT === Q1: top 5 countries by new cases in 2024, per cancer ===
SELECT cancer, rank_in_cancer AS rnk, country_name, new_cases_2024, deaths_2024
FROM   v_top_cases_2024
WHERE  rank_in_cancer <= 5
ORDER  BY cancer, rank_in_cancer;

PROMPT
PROMPT === Q2: cervical cancer, biggest rises and falls in death rate since 2000 ===
SELECT * FROM (
  SELECT country_name, rate_2000, rate_latest, rate_change_pct, trend
  FROM   v_trend_change WHERE cancer_code = 'CERVIX'
  ORDER  BY rate_change_pct DESC)
WHERE ROWNUM <= 5;
SELECT * FROM (
  SELECT country_name, rate_2000, rate_latest, rate_change_pct, trend
  FROM   v_trend_change WHERE cancer_code = 'CERVIX'
  ORDER  BY rate_change_pct ASC)
WHERE ROWNUM <= 5;
SELECT cancer, trend, COUNT(*) AS countries
FROM   v_trend_change GROUP BY cancer, trend ORDER BY cancer, trend;

PROMPT
PROMPT === Q3: top 3 MIR per cancer (latest year) ===
SELECT cancer, rank_in_cancer AS rnk, country_name, mir_pct, mir_limit_pct, limit_status
FROM   v_mir_ranking
WHERE  rank_in_cancer <= 3
ORDER  BY cancer, rank_in_cancer;

PROMPT
PROMPT === Q4: does more health spending go with a lower MIR? ===
SELECT ROUND(CORR(health_spending_per_person_usd, mir_both_cancers), 2) AS correlation,
       COUNT(*) AS countries
FROM   v_spending_vs_mir
WHERE  health_spending_per_person_usd IS NOT NULL;

PROMPT
PROMPT === Q5: low spending AND high MIR ===
SELECT country_name, health_spending_per_person_usd, spending_year, mir_both_cancers,
       median_spending, median_mir
FROM   v_low_spend_high_mir
ORDER  BY mir_both_cancers DESC;

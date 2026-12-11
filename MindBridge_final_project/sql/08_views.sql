-- Run as MINDBRIDGE.

-- The survey with readable names and age groups.
CREATE OR REPLACE VIEW v_survey AS
SELECT r.respondent_id, r.gender, r.age,
       CASE WHEN r.age <= 20 THEN '18-20' WHEN r.age <= 24 THEN '21-24' WHEN r.age <= 29 THEN '25-29'
            WHEN r.age <= 34 THEN '30-34' ELSE '35+' END AS age_band,
       c.city_name, d.degree_name, d.degree_level, r.cgpa,
       r.academic_pressure, r.study_satisfaction, r.financial_stress, r.sleep_band, r.diet,
       r.study_hours, r.suicidal_thoughts, r.family_history, r.depression, r.is_test_row
  FROM survey_respondents r
  JOIN cities  c ON c.city_id   = r.city_id
  JOIN degrees d ON d.degree_id = r.degree_id;

-- Depression rate for every value of every factor, in one long list (used by Q2-Q4 and the AI).
CREATE OR REPLACE VIEW v_depression_by_factor AS
SELECT factor, factor_value, sort_order, COUNT(*) AS students, SUM(depression) AS depressed,
       ROUND(100 * AVG(depression), 1) AS depression_pct
  FROM (SELECT 'Gender' AS factor, DECODE(gender, 'F', 'Female', 'Male') AS factor_value, 0 AS sort_order, depression FROM v_survey
        UNION ALL
        SELECT 'Age group', age_band, 0, depression FROM v_survey
        UNION ALL
        SELECT 'Academic pressure', TO_CHAR(academic_pressure), academic_pressure, depression FROM v_survey WHERE academic_pressure IS NOT NULL
        UNION ALL
        SELECT 'Financial stress', TO_CHAR(financial_stress), financial_stress, depression FROM v_survey WHERE financial_stress IS NOT NULL
        UNION ALL
        SELECT 'Study satisfaction', TO_CHAR(study_satisfaction), study_satisfaction, depression FROM v_survey WHERE study_satisfaction IS NOT NULL
        UNION ALL
        SELECT 'Sleep (hours)', sleep_band, DECODE(sleep_band, '<5', 1, '5-6', 2, '7-8', 3, '>8', 4, 5), depression FROM v_survey
        UNION ALL
        SELECT 'Diet', diet, DECODE(diet, 'HEALTHY', 1, 'MODERATE', 2, 'UNHEALTHY', 3, 4), depression FROM v_survey
        UNION ALL
        SELECT 'Study hours', CASE WHEN study_hours <= 4 THEN '0-4' WHEN study_hours <= 8 THEN '5-8' ELSE '9-12+' END,
               CASE WHEN study_hours <= 4 THEN 1 WHEN study_hours <= 8 THEN 2 ELSE 3 END, depression FROM v_survey
        UNION ALL
        SELECT 'Degree level', degree_level, DECODE(degree_level, 'SCHOOL', 1, 'BACHELOR', 2, 'MASTER', 3, 'DOCTORATE', 4, 5), depression FROM v_survey
        UNION ALL
        SELECT 'Suicidal thoughts', DECODE(suicidal_thoughts, 'Y', 'Yes', 'No'), 0, depression FROM v_survey
        UNION ALL
        SELECT 'Family history', DECODE(family_history, 'Y', 'Yes', 'No'), 0, depression FROM v_survey)
 GROUP BY factor, factor_value, sort_order;

---------------------------------------------------------------- answers to the 6 questions
-- Q1. How common is depression among students, by gender and age group?
CREATE OR REPLACE VIEW v_q1_overview AS
SELECT factor, factor_value, students, depression_pct FROM v_depression_by_factor
 WHERE factor IN ('Gender', 'Age group');

-- Q2. How does academic pressure relate to depression?
CREATE OR REPLACE VIEW v_q2_academic_pressure AS
SELECT factor_value AS pressure_level, sort_order, students, depression_pct FROM v_depression_by_factor
 WHERE factor = 'Academic pressure';

-- Q3. Does financial stress raise the depression rate?
CREATE OR REPLACE VIEW v_q3_financial_stress AS
SELECT factor_value AS stress_level, sort_order, students, depression_pct FROM v_depression_by_factor
 WHERE factor = 'Financial stress';

-- Q4. Do sleep and diet make a difference?
CREATE OR REPLACE VIEW v_q4_sleep_diet AS
SELECT factor, factor_value, sort_order, students, depression_pct FROM v_depression_by_factor
 WHERE factor IN ('Sleep (hours)', 'Diet') AND factor_value <> 'UNKNOWN';

-- Q5. Which cities have the highest depression rate (cities with 300+ students)?
CREATE OR REPLACE VIEW v_q5_cities AS
SELECT city_name, COUNT(*) AS students, ROUND(100 * AVG(depression), 1) AS depression_pct,
       RANK() OVER (ORDER BY AVG(depression) DESC) AS depression_rank
  FROM v_survey
 GROUP BY city_name
HAVING COUNT(*) >= 300;

-- Q6. How strongly are suicidal thoughts and family history linked to depression,
--     and how many MindBridge patients does the system flag?
CREATE OR REPLACE VIEW v_q6_warning_signs AS
SELECT DECODE(suicidal_thoughts, 'Y', 'Yes', 'No') AS suicidal_thoughts,
       DECODE(family_history, 'Y', 'Yes', 'No')    AS family_history,
       COUNT(*) AS students, ROUND(100 * AVG(depression), 1) AS depression_pct
  FROM v_survey
 GROUP BY suicidal_thoughts, family_history;

CREATE OR REPLACE VIEW v_intake_summary AS
SELECT risk_level, COUNT(*) AS intakes,
       SUM(CASE WHEN suicidal_thoughts = 'Y' THEN 1 ELSE 0 END) AS reported_suicidal_thoughts,
       ROUND(AVG(predicted_risk) * 100, 1) AS avg_risk_pct
  FROM intake_assessments
 GROUP BY risk_level;

---------------------------------------------------------------- views for the AI assistant
-- The AI may read ONLY these views. None of them contain patient names, notes, intake answers
-- or any other personal data. The survey is shown only as totals and rates.

CREATE OR REPLACE VIEW ai_survey_overview AS
SELECT COUNT(*) AS students_in_survey, SUM(depression) AS students_with_depression,
       ROUND(100 * AVG(depression), 1) AS depression_pct,
       COUNT(DISTINCT city_name) AS cities, MIN(age) AS youngest, MAX(age) AS oldest
  FROM v_survey;

CREATE OR REPLACE VIEW ai_depression_by_factor AS
SELECT factor, factor_value AS value, students, depressed, depression_pct FROM v_depression_by_factor;

CREATE OR REPLACE VIEW ai_city_depression AS
SELECT city_name, COUNT(*) AS students, ROUND(100 * AVG(depression), 1) AS depression_pct
  FROM v_survey GROUP BY city_name;

CREATE OR REPLACE VIEW ai_model_accuracy AS
SELECT method, test_rows AS students_tested, accuracy_pct, recall_pct, evaluated_at,
       CASE WHEN method = mb_predict.best_method THEN 'yes' ELSE 'no' END AS used_by_system
  FROM model_evaluation;

CREATE OR REPLACE VIEW ai_clinics AS
SELECT cl.clinic_name, cl.city, cl.country,
       (SELECT COUNT(*) FROM therapists t JOIN app_users u ON u.user_id = t.user_id
         WHERE t.clinic_id = cl.clinic_id AND u.status = 'ACTIVE') AS active_therapists
  FROM clinics cl
 WHERE cl.is_active = 'Y';

CREATE OR REPLACE VIEW ai_therapist_directory AS
SELECT u.full_name AS therapist_name, s.spec_name AS specialization, cl.clinic_name, cl.city,
       CASE u.status WHEN 'ACTIVE' THEN 'yes' ELSE 'no' END AS accepting_patients
  FROM therapists t
  JOIN app_users u       ON u.user_id = t.user_id
  JOIN specializations s ON s.spec_id = t.spec_id
  JOIN clinics cl        ON cl.clinic_id = t.clinic_id;

CREATE OR REPLACE VIEW ai_concern_specialists AS
SELECT c.concern_name AS concern, s.spec_name AS specialization_that_treats_it
  FROM concerns c JOIN specializations s ON s.spec_id = c.spec_id;

CREATE OR REPLACE VIEW ai_open_slots AS
SELECT sl.slot_id, sl.slot_start AS session_start, u.full_name AS therapist_name,
       s.spec_name AS specialization, cl.clinic_name, cl.city
  FROM therapist_slots sl
  JOIN therapists t      ON t.therapist_id = sl.therapist_id
  JOIN app_users u       ON u.user_id = t.user_id
  JOIN specializations s ON s.spec_id = t.spec_id
  JOIN clinics cl        ON cl.clinic_id = t.clinic_id
 WHERE sl.status = 'OPEN' AND sl.slot_start > SYSDATE AND u.status = 'ACTIVE' AND cl.is_active = 'Y';

GRANT SELECT ON ai_survey_overview     TO mb_ai_reader;
GRANT SELECT ON ai_depression_by_factor TO mb_ai_reader;
GRANT SELECT ON ai_city_depression     TO mb_ai_reader;
GRANT SELECT ON ai_model_accuracy      TO mb_ai_reader;
GRANT SELECT ON ai_clinics             TO mb_ai_reader;
GRANT SELECT ON ai_therapist_directory TO mb_ai_reader;
GRANT SELECT ON ai_concern_specialists TO mb_ai_reader;
GRANT SELECT ON ai_open_slots          TO mb_ai_reader;

-- =====================================================================
-- ARMS - analysis views and the 3 findings
-- ---------------------------------------------------------------------
-- v_enrollment_facts   one row per enrollment with a known result
--                      (internal: holds student IDs, used by the
--                      prediction in step 9; never given to the AI)
--
-- v_ai_*               aggregated views, no student can be identified:
--                      groups with fewer than 10 students are hidden.
--                      The website and the read-only AI user read only
--                      these views.
--   v_ai_summary            key figures in one row
--   v_ai_course_outcomes    results per course and term
--   v_ai_first_assessment   result by score on the first assessment   (finding 1)
--   v_ai_workload           result by credits taken that term          (finding 2)
--   v_ai_outcome_by_group   result by deprivation, education, age,
--                           gender, disability, previous attempts      (finding 3)
--   v_ai_withdrawal_timing  when withdrawn students left
--   v_ai_assessment_types   scores and late submissions per type
--   v_ai_findings           the 3 findings as text, computed live
--
-- Run after the dataset is loaded (after pkg_load.run_load).
-- =====================================================================

-- ---------------------------------------------------------------------
-- Base view: one row per enrollment with a final result
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_enrollment_facts AS
WITH first_assessment AS (
    -- The first assessment of each course and term (exams come last)
    SELECT course_id, term_name,
           MIN(assessment_id) KEEP (DENSE_RANK FIRST ORDER BY due_day NULLS LAST, assessment_id)
               AS assessment_id
    FROM   Assessments
    WHERE  assessment_type <> 'Exam'
    GROUP  BY course_id, term_name
),
scores AS (
    -- Average score over the course work of each enrollment
    SELECT a.course_id, a.term_name, r.student_id,
           ROUND(AVG(r.score), 1) AS avg_score,
           COUNT(*)               AS submitted
    FROM   Assessment_Results r
    JOIN   Assessments a ON a.assessment_id = r.assessment_id
    WHERE  a.assessment_type <> 'Exam'
    GROUP  BY a.course_id, a.term_name, r.student_id
)
SELECT e.enrollment_id,
       e.student_id,
       e.course_id,
       c.title                                   AS course,
       e.term,
       e.final_result,
       CASE WHEN e.final_result IN ('Pass', 'Distinction') THEN 1 ELSE 0 END AS passed,
       CASE WHEN e.final_result = 'Withdrawn'              THEN 1 ELSE 0 END AS withdrawn,
       CASE WHEN e.final_result = 'Fail'                   THEN 1 ELSE 0 END AS failed,
       e.studied_credits,
       e.prev_attempts,
       p.gender,
       p.region,
       p.highest_education,
       p.imd_band,
       p.age_band,
       p.disability,
       fr.score                                  AS first_score,
       CASE WHEN fr.score IS NULL THEN 'Not submitted'
            WHEN fr.score < 40    THEN 'Under 40'
            WHEN fr.score < 60    THEN '40-59'
            WHEN fr.score < 80    THEN '60-79'
            ELSE                       '80-100' END AS first_score_band,
       s.avg_score,
       NVL(s.submitted, 0)                       AS submitted,
       CASE WHEN e.unregistration_date IS NOT NULL
            THEN e.unregistration_date - t.start_date END AS withdrew_day
FROM   Enrollments e
JOIN   Courses c               ON c.course_id  = e.course_id
JOIN   Terms   t               ON t.term_name  = e.term
LEFT   JOIN Student_Profiles p ON p.student_id = e.student_id
LEFT   JOIN first_assessment fa
       ON fa.course_id = e.course_id AND fa.term_name = e.term
LEFT   JOIN Assessment_Results fr
       ON fr.assessment_id = fa.assessment_id AND fr.student_id = e.student_id
LEFT   JOIN scores s
       ON s.course_id = e.course_id AND s.term_name = e.term AND s.student_id = e.student_id
WHERE  e.final_result IS NOT NULL;

-- ---------------------------------------------------------------------
-- v_ai_summary: key figures
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_summary AS
SELECT COUNT(DISTINCT student_id)                     AS students,
       COUNT(*)                                       AS enrollments,
       COUNT(DISTINCT course_id)                      AS courses,
       COUNT(DISTINCT course_id || '/' || term)       AS course_offerings,
       MIN(term) || ' to ' || MAX(term)               AS terms,
       ROUND(100 * AVG(passed), 1)                    AS pass_rate_pct,
       ROUND(100 * AVG(withdrawn), 1)                 AS withdraw_rate_pct,
       ROUND(100 * AVG(failed), 1)                    AS fail_rate_pct,
       ROUND(100 * AVG(CASE WHEN final_result = 'Distinction' THEN 1 ELSE 0 END), 1)
                                                      AS distinction_rate_pct,
       ROUND(AVG(avg_score), 1)                       AS avg_score
FROM   v_enrollment_facts;

-- ---------------------------------------------------------------------
-- v_ai_course_outcomes: results per course and term
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_course_outcomes AS
SELECT course,
       term,
       COUNT(*)                                       AS students,
       SUM(CASE WHEN final_result = 'Distinction' THEN 1 ELSE 0 END) AS distinction,
       SUM(CASE WHEN final_result = 'Pass'        THEN 1 ELSE 0 END) AS pass,
       SUM(failed)                                    AS fail,
       SUM(withdrawn)                                 AS withdrawn,
       ROUND(100 * AVG(passed), 1)                    AS pass_rate_pct,
       ROUND(100 * AVG(withdrawn), 1)                 AS withdraw_rate_pct,
       ROUND(AVG(avg_score), 1)                       AS avg_score
FROM   v_enrollment_facts
GROUP  BY course, term
HAVING COUNT(*) >= 10;

-- ---------------------------------------------------------------------
-- v_ai_first_assessment: finding 1
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_first_assessment AS
SELECT first_score_band                               AS first_assessment,
       DECODE(first_score_band, 'Not submitted', 1, 'Under 40', 2, '40-59', 3,
                                '60-79', 4, '80-100', 5)  AS sort_order,
       COUNT(*)                                       AS students,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS share_pct,
       ROUND(100 * AVG(passed), 1)                    AS pass_rate_pct,
       ROUND(100 * AVG(failed), 1)                    AS fail_rate_pct,
       ROUND(100 * AVG(withdrawn), 1)                 AS withdraw_rate_pct
FROM   v_enrollment_facts
GROUP  BY first_score_band
HAVING COUNT(*) >= 10;

-- ---------------------------------------------------------------------
-- v_ai_workload: finding 2
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_workload AS
SELECT credits_band,
       sort_order,
       COUNT(*)                                       AS students,
       ROUND(100 * AVG(passed), 1)                    AS pass_rate_pct,
       ROUND(100 * AVG(withdrawn), 1)                 AS withdraw_rate_pct,
       ROUND(100 * AVG(failed), 1)                    AS fail_rate_pct
FROM  (SELECT f.*,
              CASE WHEN studied_credits <= 60  THEN 'Up to 60'
                   WHEN studied_credits <= 90  THEN '61-90'
                   WHEN studied_credits <= 120 THEN '91-120'
                   ELSE                             'Over 120' END AS credits_band,
              CASE WHEN studied_credits <= 60  THEN 1
                   WHEN studied_credits <= 90  THEN 2
                   WHEN studied_credits <= 120 THEN 3
                   ELSE                             4 END          AS sort_order
       FROM   v_enrollment_facts f
       WHERE  studied_credits IS NOT NULL)
GROUP  BY credits_band, sort_order
HAVING COUNT(*) >= 10;

-- ---------------------------------------------------------------------
-- v_ai_outcome_by_group: finding 3 and other student groups
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_outcome_by_group AS
WITH g AS (
    SELECT 'Deprivation (IMD band)' AS dimension,
           NVL(imd_band, 'Unknown') AS category,
           NVL(TO_NUMBER(REGEXP_SUBSTR(imd_band, '^[0-9]+')), 999) AS sort_order,
           passed, withdrawn, failed
    FROM   v_enrollment_facts
    UNION ALL
    SELECT 'Highest education', NVL(highest_education, 'Unknown'),
           DECODE(highest_education, 'No Formal quals', 1, 'Lower Than A Level', 2,
                  'A Level or Equivalent', 3, 'HE Qualification', 4,
                  'Post Graduate Qualification', 5, 9),
           passed, withdrawn, failed
    FROM   v_enrollment_facts
    UNION ALL
    SELECT 'Age band', NVL(age_band, 'Unknown'),
           NVL(TO_NUMBER(REGEXP_SUBSTR(age_band, '[0-9]+')), 999),
           passed, withdrawn, failed
    FROM   v_enrollment_facts
    UNION ALL
    SELECT 'Gender', DECODE(gender, 'M', 'Male', 'F', 'Female', 'Unknown'),
           DECODE(gender, 'F', 1, 'M', 2, 9),
           passed, withdrawn, failed
    FROM   v_enrollment_facts
    UNION ALL
    SELECT 'Disability', DECODE(disability, 'Y', 'Declared a disability', 'N', 'No disability', 'Unknown'),
           DECODE(disability, 'N', 1, 'Y', 2, 9),
           passed, withdrawn, failed
    FROM   v_enrollment_facts
    UNION ALL
    SELECT 'Previous attempts',
           CASE WHEN prev_attempts = 0 THEN 'First attempt'
                WHEN prev_attempts = 1 THEN 'Second attempt'
                ELSE 'Third attempt or more' END,
           LEAST(NVL(prev_attempts, 0), 2),
           passed, withdrawn, failed
    FROM   v_enrollment_facts
)
SELECT dimension,
       category,
       sort_order,
       COUNT(*)                        AS students,
       ROUND(100 * AVG(passed), 1)     AS pass_rate_pct,
       ROUND(100 * AVG(withdrawn), 1)  AS withdraw_rate_pct,
       ROUND(100 * AVG(failed), 1)     AS fail_rate_pct
FROM   g
GROUP  BY dimension, category, sort_order
HAVING COUNT(*) >= 10;

-- ---------------------------------------------------------------------
-- v_ai_withdrawal_timing: when withdrawn students left
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_withdrawal_timing AS
SELECT period,
       sort_order,
       COUNT(*)                                          AS withdrawals,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS share_pct
FROM  (SELECT CASE WHEN withdrew_day < 0   THEN 'Before the term started'
                   WHEN withdrew_day < 30  THEN 'First 30 days'
                   WHEN withdrew_day < 90  THEN 'Day 30 to 89'
                   ELSE                         'Day 90 or later' END AS period,
              CASE WHEN withdrew_day < 0   THEN 1
                   WHEN withdrew_day < 30  THEN 2
                   WHEN withdrew_day < 90  THEN 3
                   ELSE                         4 END                 AS sort_order
       FROM   v_enrollment_facts
       WHERE  withdrawn = 1 AND withdrew_day IS NOT NULL)
GROUP  BY period, sort_order
HAVING COUNT(*) >= 10;

-- ---------------------------------------------------------------------
-- v_ai_assessment_types: scores and late submissions
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_assessment_types AS
SELECT a.assessment_type,
       DECODE(a.assessment_type, 'TMA', 'Tutor-marked assignment',
                                 'CMA', 'Computer-marked assessment',
                                 'Exam', 'Final exam')       AS description,
       COUNT(*)                                             AS submissions,
       ROUND(AVG(r.score), 1)                               AS avg_score,
       ROUND(100 * AVG(CASE WHEN r.score < 40 THEN 1 ELSE 0 END), 1) AS under_40_pct,
       ROUND(100 * AVG(CASE WHEN r.submitted_day > a.due_day THEN 1 ELSE 0 END), 1) AS late_pct
FROM   Assessment_Results r
JOIN   Assessments a ON a.assessment_id = r.assessment_id
WHERE  r.is_banked = 0
GROUP  BY a.assessment_type
HAVING COUNT(*) >= 10;

-- ---------------------------------------------------------------------
-- v_ai_findings: the 3 findings, written from the numbers above.
-- The text is computed every time, so it follows the data.
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_ai_findings AS
WITH fa AS (SELECT * FROM v_ai_first_assessment),
     wl AS (SELECT * FROM v_ai_workload),
     imd AS (SELECT * FROM v_ai_outcome_by_group WHERE dimension = 'Deprivation (IMD band)'),
     f1 AS (
        SELECT (SELECT students          FROM fa WHERE first_assessment = 'Not submitted') AS n,
               (SELECT share_pct         FROM fa WHERE first_assessment = 'Not submitted') AS share_ns,
               (SELECT pass_rate_pct     FROM fa WHERE first_assessment = 'Not submitted') AS pass_ns,
               (SELECT withdraw_rate_pct FROM fa WHERE first_assessment = 'Not submitted') AS wd_ns,
               (SELECT pass_rate_pct     FROM fa WHERE first_assessment = '80-100')        AS pass_top
        FROM dual),
     f2 AS (
        SELECT (SELECT withdraw_rate_pct FROM wl WHERE sort_order = 1) AS wd_low,
               (SELECT withdraw_rate_pct FROM wl WHERE sort_order = 4) AS wd_high,
               (SELECT pass_rate_pct     FROM wl WHERE sort_order = 1) AS pass_low,
               (SELECT pass_rate_pct     FROM wl WHERE sort_order = 4) AS pass_high,
               (SELECT students          FROM wl WHERE sort_order = 4) AS n_high
        FROM dual),
     f3 AS (
        SELECT (SELECT pass_rate_pct FROM imd WHERE sort_order = 0)  AS pass_poor,
               (SELECT pass_rate_pct FROM imd WHERE sort_order = 90) AS pass_rich
        FROM dual)
SELECT 1 AS finding_no,
       'Missing the first assessment is the strongest early warning' AS title,
       f1.n || ' enrollments (' || TO_CHAR(f1.share_ns, 'FM990.0') || '%) never submitted the first assessment. '
       || 'Only ' || TO_CHAR(f1.pass_ns, 'FM990.0') || '% of them passed and '
       || TO_CHAR(f1.wd_ns, 'FM990.0') || '% withdrew, while '
       || TO_CHAR(f1.pass_top, 'FM990.0') || '% of students who scored 80 or more passed.' AS evidence,
       'Contact every student who misses the first assessment within a week of its due date.' AS action,
       'v_ai_first_assessment' AS source_view
FROM f1
UNION ALL
SELECT 2,
       'Students who take too many credits withdraw',
       'Students taking more than 120 credits in a term (' || f2.n_high || ') withdrew '
       || TO_CHAR(f2.wd_high, 'FM990.0') || '% of the time, against '
       || TO_CHAR(f2.wd_low, 'FM990.0') || '% for 60 credits or fewer. Their pass rate was '
       || TO_CHAR(f2.pass_high, 'FM990.0') || '% against ' || TO_CHAR(f2.pass_low, 'FM990.0') || '%.',
       'Keep a credit limit per term (rule R3, pkg_rules.c_max_credits_per_term) and advise students above it.',
       'v_ai_workload'
FROM f2
UNION ALL
SELECT 3,
       'Pass rates follow deprivation',
       'The pass rate rises from ' || TO_CHAR(f3.pass_poor, 'FM990.0')
       || '% for students from the most deprived areas (IMD 0-10%) to '
       || TO_CHAR(f3.pass_rich, 'FM990.0') || '% for the least deprived (90-100%): a gap of '
       || TO_CHAR(f3.pass_rich - f3.pass_poor, 'FM990.0') || ' points.',
       'Offer extra study support and early contact to students from the most deprived areas.',
       'v_ai_outcome_by_group'
FROM f3;

-- ---------------------------------------------------------------------
-- Show the results
-- ---------------------------------------------------------------------
SET LINESIZE 220
SET PAGESIZE 100
COLUMN title    FORMAT A55
COLUMN evidence FORMAT A120 WORD_WRAPPED
COLUMN action   FORMAT A60  WORD_WRAPPED

SELECT * FROM v_ai_summary;
SELECT first_assessment, students, share_pct, pass_rate_pct, withdraw_rate_pct, fail_rate_pct
FROM   v_ai_first_assessment ORDER BY sort_order;
SELECT credits_band, students, pass_rate_pct, withdraw_rate_pct FROM v_ai_workload ORDER BY sort_order;
SELECT category, students, pass_rate_pct, withdraw_rate_pct
FROM   v_ai_outcome_by_group WHERE dimension = 'Deprivation (IMD band)' ORDER BY sort_order;
SELECT finding_no, title, evidence FROM v_ai_findings ORDER BY finding_no;

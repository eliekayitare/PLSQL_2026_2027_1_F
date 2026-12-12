-- =====================================================================
-- ARMS - the read-only database user for the AI (part 2 of 2)
-- ---------------------------------------------------------------------
-- Run as the ARMS owner, after 14_ai_reader_user.sql (as SYSTEM) and after
-- 12_prediction.sql.
--
-- 1. Describes every v_ai_* view (COMMENT ON). The AI reads these
--    descriptions to know what each view holds.
-- 2. Lets AI_READER read every v_ai_* view, and nothing else. Any other
--    grant to AI_READER is taken back.
--
-- The v_ai_* views are aggregated, and groups under 10 students are
-- hidden: no name, e-mail or student ID can reach the AI.
--
-- AI_READER uses the views with:
--   ALTER SESSION SET CURRENT_SCHEMA = <arms owner>;
--   SELECT * FROM v_ai_summary;
-- =====================================================================

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. What each view holds
-- ---------------------------------------------------------------------
COMMENT ON TABLE v_ai_summary IS
  'One row of key figures for the whole dataset: students, enrollments, courses, course offerings, terms, pass / withdraw / fail / distinction rates in percent, average course-work score.';
COMMENT ON TABLE v_ai_course_outcomes IS
  'Results per course and term: number of students, distinction, pass, fail, withdrawn counts, pass and withdraw rates in percent, average course-work score.';
COMMENT ON TABLE v_ai_first_assessment IS
  'Finding 1. Final results grouped by the score on the first assessment of the course (Not submitted, Under 40, 40-59, 60-79, 80-100): students, share of all students, pass / fail / withdraw rates in percent.';
COMMENT ON TABLE v_ai_workload IS
  'Finding 2. Final results grouped by credits the student took in the same term (Up to 60, 61-90, 91-120, Over 120): students, pass / withdraw / fail rates in percent.';
COMMENT ON TABLE v_ai_outcome_by_group IS
  'Finding 3 and other groups. Final results by dimension (Deprivation (IMD band), Highest education, Age band, Gender, Disability, Previous attempts) and category: students, pass / withdraw / fail rates in percent. sort_order orders the categories.';
COMMENT ON TABLE v_ai_withdrawal_timing IS
  'When withdrawn students left, relative to the term start (Before the term started, First 30 days, Day 30 to 89, Day 90 or later): number of withdrawals and share in percent.';
COMMENT ON TABLE v_ai_assessment_types IS
  'Per assessment type (TMA tutor-marked, CMA computer-marked, Exam): submissions, average score, percent scoring under 40, percent submitted late.';
COMMENT ON TABLE v_ai_findings IS
  'The 3 main findings as sentences, computed from the data: finding number, title, evidence with the numbers, recommended action, and the view the numbers come from.';
COMMENT ON TABLE v_ai_prediction_comparison IS
  'Comparison of the two prediction methods (RULE and NAIVE_BAYES) on the test year: accuracy, precision, recall and F1 in percent; students caught, missed, false alarms, correctly clear. At risk means Fail or Withdrawn.';
COMMENT ON TABLE v_ai_risk_by_course IS
  'Naive Bayes prediction per course and term of the test year: students, number predicted at risk, number actually at risk (Fail or Withdrawn), number caught, average predicted risk in percent.';
COMMENT ON TABLE v_ai_risk_factors IS
  'What the prediction model learned from the training years: for each fact (FIRST_ASSESSMENT, CREDITS, ATTEMPTS, IMD, EDUCATION, AGE) and value, the number of students and the percent who failed or withdrew.';

-- ---------------------------------------------------------------------
-- 2. Grants: every v_ai_* view, nothing else
-- ---------------------------------------------------------------------
DECLARE
    v_granted NUMBER := 0;
    v_revoked NUMBER := 0;
BEGIN
    -- Take back anything that is not a v_ai_* view
    FOR g IN (SELECT DISTINCT table_name
              FROM   user_tab_privs_made
              WHERE  grantee = 'AI_READER'
              AND    table_name NOT LIKE 'V\_AI\_%' ESCAPE '\')
    LOOP
        EXECUTE IMMEDIATE 'REVOKE ALL ON "' || g.table_name || '" FROM ai_reader';
        v_revoked := v_revoked + 1;
    END LOOP;

    -- Read access to every v_ai_* view
    FOR v IN (SELECT view_name FROM user_views
              WHERE  view_name LIKE 'V\_AI\_%' ESCAPE '\'
              ORDER  BY view_name)
    LOOP
        EXECUTE IMMEDIATE 'GRANT SELECT ON "' || v.view_name || '" TO ai_reader';
        v_granted := v_granted + 1;
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('AI_READER can read ' || v_granted || ' v_ai_* views; '
                         || v_revoked || ' other grants taken back.');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE = -1917 THEN   -- user or role does not exist
            RAISE_APPLICATION_ERROR(-20702,
                'AI_READER does not exist. Run 14_ai_reader_user.sql as SYSTEM first.');
        END IF;
        RAISE;
END;
/

-- Proof: everything AI_READER may touch in this schema
SELECT table_name, privilege
FROM   user_tab_privs_made
WHERE  grantee = 'AI_READER'
ORDER  BY table_name;

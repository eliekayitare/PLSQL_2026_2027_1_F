-- =====================================================================
-- ARMS - predict which students will fail or withdraw: two methods
-- ---------------------------------------------------------------------
-- Question: just after the first assessment is due, which students
--           will end the course with Fail or Withdrawn ("at risk")?
--
-- Method 1  RULE         at risk if the first assessment was not
--                        submitted or scored under 40 (finding 1).
-- Method 2  NAIVE_BAYES  a Naive Bayes model written in PL/SQL, using
--                        six facts known at that moment: first-assessment
--                        band, credits that term, previous attempts,
--                        deprivation band, education, age band.
--                        Gender and disability are left out on purpose.
--
-- Honest test: both methods learn from the 2013 terms and are scored
-- on the 2014 terms, which they never saw. Students who had already
-- withdrawn before the first assessment was due are left out: their
-- result was already known.
--
-- The average score over the whole term is NOT used: it is only known
-- at the end, so it would give the answer away.
--
-- Run after 11_analysis_views.sql. Needs the RUN_PREDICTION permission (ADMIN).
-- =====================================================================

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. What the methods see: one row per enrollment
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_prediction_input AS
WITH first_due AS (
    SELECT course_id, term_name, MIN(due_day) AS first_due_day
    FROM   Assessments
    WHERE  assessment_type <> 'Exam'
    GROUP  BY course_id, term_name
)
SELECT f.enrollment_id,
       f.course_id,
       f.course,
       f.term,
       1 - f.passed                              AS at_risk,     -- 1 = Fail or Withdrawn
       f.first_score_band                        AS first_assessment,
       CASE WHEN f.studied_credits <= 60  THEN 'Up to 60'
            WHEN f.studied_credits <= 90  THEN '61-90'
            WHEN f.studied_credits <= 120 THEN '91-120'
            WHEN f.studied_credits >  120 THEN 'Over 120'
            ELSE 'Unknown' END                   AS credits_band,
       CASE WHEN f.prev_attempts = 0 THEN 'First attempt'
            WHEN f.prev_attempts = 1 THEN 'Second attempt'
            WHEN f.prev_attempts > 1 THEN 'Third attempt or more'
            ELSE 'Unknown' END                   AS attempts,
       NVL(f.imd_band, 'Unknown')                AS imd_band,
       NVL(f.highest_education, 'Unknown')       AS education,
       NVL(f.age_band, 'Unknown')                AS age_band,
       -- 0 = had already withdrawn when the first assessment was due
       CASE WHEN f.withdrew_day IS NOT NULL AND d.first_due_day IS NOT NULL
                 AND f.withdrew_day < d.first_due_day THEN 0 ELSE 1 END AS still_registered
FROM   v_enrollment_facts f
LEFT   JOIN first_due d ON d.course_id = f.course_id AND d.term_name = f.term;

-- ---------------------------------------------------------------------
-- 2. Tables
-- ---------------------------------------------------------------------
CREATE TABLE Pred_Runs (
    run_id         NUMBER GENERATED ALWAYS AS IDENTITY CONSTRAINT pk_pred_runs PRIMARY KEY,
    run_at         TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL,
    run_by         VARCHAR2(50) NOT NULL,
    test_year      VARCHAR2(4)  NOT NULL,
    train_rows     NUMBER,
    train_at_risk  NUMBER,
    test_rows      NUMBER
);

-- Naive Bayes model: how many training students had each value,
-- split by result (at_risk 1 = Fail or Withdrawn, 0 = passed)
CREATE TABLE Pred_NB_Counts (
    feature        VARCHAR2(30) NOT NULL,
    feature_value  VARCHAR2(60) NOT NULL,
    at_risk        NUMBER(1)    NOT NULL CONSTRAINT ck_pred_nb_risk CHECK (at_risk IN (0, 1)),
    cnt            NUMBER       NOT NULL,
    CONSTRAINT pk_pred_nb_counts PRIMARY KEY (feature, feature_value, at_risk)
);

-- Prediction for each test enrollment, by each method (latest run only)
CREATE TABLE Pred_Results (
    run_id         NUMBER NOT NULL CONSTRAINT fk_pred_result_run REFERENCES Pred_Runs(run_id),
    enrollment_id  INT    NOT NULL,
    method         VARCHAR2(20) NOT NULL CONSTRAINT ck_pred_method CHECK (method IN ('RULE', 'NAIVE_BAYES')),
    risk_prob      NUMBER(6,4),
    predicted      NUMBER(1) NOT NULL,
    actual         NUMBER(1) NOT NULL,
    CONSTRAINT pk_pred_results PRIMARY KEY (run_id, enrollment_id, method)
);

-- How well each method did, kept for every run
CREATE TABLE Pred_Evaluation (
    run_id         NUMBER NOT NULL CONSTRAINT fk_pred_eval_run REFERENCES Pred_Runs(run_id),
    method         VARCHAR2(20) NOT NULL,
    tp NUMBER, fp NUMBER, tn NUMBER, fn NUMBER,
    accuracy_pct   NUMBER(5,1),
    precision_pct  NUMBER(5,1),
    recall_pct     NUMBER(5,1),
    f1_pct         NUMBER(5,1),
    CONSTRAINT pk_pred_evaluation PRIMARY KEY (run_id, method)
);

INSERT INTO Role_Permissions VALUES ('ADMIN', 'RUN_PREDICTION');
COMMIT;

-- ---------------------------------------------------------------------
-- 3. pkg_predict
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_predict AS
    -- Learn from every year except p_test_year, score p_test_year with
    -- both methods, store the results and print the comparison.
    PROCEDURE train_and_compare (p_user_id IN NUMBER, p_test_year IN VARCHAR2 DEFAULT '2014');

    -- Naive Bayes probability (0 to 1) that a student with these facts
    -- will fail or withdraw. Uses the latest trained model. For the
    -- website's "what if" form; works on facts, not on a person.
    FUNCTION risk_probability (p_first_assessment IN VARCHAR2,
                               p_credits_band     IN VARCHAR2,
                               p_attempts         IN VARCHAR2,
                               p_imd_band         IN VARCHAR2,
                               p_education        IN VARCHAR2,
                               p_age_band         IN VARCHAR2) RETURN NUMBER;
END pkg_predict;
/

CREATE OR REPLACE PACKAGE BODY pkg_predict AS

    c_threshold CONSTANT NUMBER := 0.5;   -- at risk when the probability is 0.5 or more

    PROCEDURE print_line (p_method VARCHAR2, p_desc VARCHAR2, p_run NUMBER) IS
        e Pred_Evaluation%ROWTYPE;
    BEGIN
        SELECT * INTO e FROM Pred_Evaluation WHERE run_id = p_run AND method = p_method;
        DBMS_OUTPUT.PUT_LINE(RPAD(p_desc, 26)
            || LPAD(TO_CHAR(e.accuracy_pct,  'FM990.0') || '%', 10)
            || LPAD(TO_CHAR(e.precision_pct, 'FM990.0') || '%', 11)
            || LPAD(TO_CHAR(e.recall_pct,    'FM990.0') || '%', 9)
            || LPAD(TO_CHAR(e.f1_pct,        'FM990.0') || '%', 8)
            || LPAD(e.tp, 8) || LPAD(e.fn, 8) || LPAD(e.fp, 8));
    END print_line;

    PROCEDURE train_and_compare (p_user_id IN NUMBER, p_test_year IN VARCHAR2 DEFAULT '2014') IS
        v_run       NUMBER;
        v_n         NUMBER;   -- training rows
        v_n1        NUMBER;   -- training rows at risk
        v_n0        NUMBER;   -- training rows that passed
        v_test      NUMBER;
        v_base      NUMBER;
        v_rule_f1   NUMBER;
        v_nb_f1     NUMBER;
    BEGIN
        pkg_security.check_access(p_user_id, 'RUN_PREDICTION');

        SELECT COUNT(*), SUM(at_risk)
        INTO   v_n, v_n1
        FROM   v_prediction_input
        WHERE  still_registered = 1 AND term NOT LIKE p_test_year || '%';

        SELECT COUNT(*) INTO v_test
        FROM   v_prediction_input
        WHERE  still_registered = 1 AND term LIKE p_test_year || '%';

        IF v_n = 0 OR v_test = 0 THEN
            RAISE_APPLICATION_ERROR(-20601, 'Not enough data: ' || v_n || ' training and ' || v_test
                || ' test enrollments for test year ' || p_test_year || '. Load the dataset first.');
        END IF;
        v_n0 := v_n - v_n1;

        INSERT INTO Pred_Runs (run_by, test_year, train_rows, train_at_risk, test_rows)
        VALUES (pkg_security.username_of(p_user_id), p_test_year, v_n, v_n1, v_test)
        RETURNING run_id INTO v_run;

        -- Keep only the latest model and predictions; keep every evaluation
        DELETE FROM Pred_NB_Counts;
        DELETE FROM Pred_Results;

        -- Train: count each value of each fact, by result
        INSERT INTO Pred_NB_Counts (feature, feature_value, at_risk, cnt)
        SELECT feature, feature_value, at_risk, COUNT(*)
        FROM  (SELECT * FROM v_prediction_input
               WHERE  still_registered = 1 AND term NOT LIKE p_test_year || '%')
        UNPIVOT (feature_value FOR feature IN (first_assessment AS 'FIRST_ASSESSMENT',
                                               credits_band     AS 'CREDITS',
                                               attempts         AS 'ATTEMPTS',
                                               imd_band         AS 'IMD',
                                               education        AS 'EDUCATION',
                                               age_band         AS 'AGE'))
        GROUP  BY feature, feature_value, at_risk;

        -- Method 1: the rule
        INSERT INTO Pred_Results (run_id, enrollment_id, method, risk_prob, predicted, actual)
        SELECT v_run, enrollment_id, 'RULE', NULL,
               CASE WHEN first_assessment IN ('Not submitted', 'Under 40') THEN 1 ELSE 0 END,
               at_risk
        FROM   v_prediction_input
        WHERE  still_registered = 1 AND term LIKE p_test_year || '%';

        -- Method 2: Naive Bayes with Laplace smoothing
        --   P(at risk | facts) = 1 / (1 + exp( ln P(ok) - ln P(risk)
        --                         + sum over facts [ ln P(fact | ok) - ln P(fact | risk) ] ))
        INSERT INTO Pred_Results (run_id, enrollment_id, method, risk_prob, predicted, actual)
        SELECT v_run, enrollment_id, 'NAIVE_BAYES', ROUND(prob, 4),
               CASE WHEN prob >= c_threshold THEN 1 ELSE 0 END, at_risk
        FROM  (SELECT u.enrollment_id, u.at_risk,
                      1 / (1 + EXP(LN(v_n0 / v_n) - LN(v_n1 / v_n)
                                   + SUM(LN((NVL(c0.cnt, 0) + 1) / (v_n0 + k.k))
                                       - LN((NVL(c1.cnt, 0) + 1) / (v_n1 + k.k))))) AS prob
               FROM  (SELECT * FROM v_prediction_input
                      WHERE  still_registered = 1 AND term LIKE p_test_year || '%')
                      UNPIVOT (feature_value FOR feature IN (first_assessment AS 'FIRST_ASSESSMENT',
                                                             credits_band     AS 'CREDITS',
                                                             attempts         AS 'ATTEMPTS',
                                                             imd_band         AS 'IMD',
                                                             education        AS 'EDUCATION',
                                                             age_band         AS 'AGE')) u
               JOIN  (SELECT feature, COUNT(DISTINCT feature_value) AS k
                      FROM   Pred_NB_Counts GROUP BY feature) k
                     ON k.feature = u.feature
               LEFT  JOIN Pred_NB_Counts c0
                     ON c0.feature = u.feature AND c0.feature_value = u.feature_value AND c0.at_risk = 0
               LEFT  JOIN Pred_NB_Counts c1
                     ON c1.feature = u.feature AND c1.feature_value = u.feature_value AND c1.at_risk = 1
               GROUP BY u.enrollment_id, u.at_risk);

        -- Score both methods on the same test students
        INSERT INTO Pred_Evaluation (run_id, method, tp, fp, tn, fn,
                                     accuracy_pct, precision_pct, recall_pct, f1_pct)
        SELECT run_id, method, tp, fp, tn, fn,
               ROUND(100 * (tp + tn) / (tp + fp + tn + fn), 1),
               ROUND(100 * tp / NULLIF(tp + fp, 0), 1),
               ROUND(100 * tp / NULLIF(tp + fn, 0), 1),
               ROUND(100 * 2 * tp / NULLIF(2 * tp + fp + fn, 0), 1)
        FROM  (SELECT run_id, method,
                      SUM(CASE WHEN predicted = 1 AND actual = 1 THEN 1 ELSE 0 END) AS tp,
                      SUM(CASE WHEN predicted = 1 AND actual = 0 THEN 1 ELSE 0 END) AS fp,
                      SUM(CASE WHEN predicted = 0 AND actual = 0 THEN 1 ELSE 0 END) AS tn,
                      SUM(CASE WHEN predicted = 0 AND actual = 1 THEN 1 ELSE 0 END) AS fn
               FROM   Pred_Results
               WHERE  run_id = v_run
               GROUP  BY run_id, method);
        COMMIT;

        -- Report
        SELECT ROUND(100 * AVG(actual), 1) INTO v_base
        FROM   Pred_Results WHERE run_id = v_run AND method = 'RULE';
        SELECT f1_pct INTO v_rule_f1 FROM Pred_Evaluation WHERE run_id = v_run AND method = 'RULE';
        SELECT f1_pct INTO v_nb_f1   FROM Pred_Evaluation WHERE run_id = v_run AND method = 'NAIVE_BAYES';

        DBMS_OUTPUT.PUT_LINE('PREDICTION RUN ' || v_run || ': who will fail or withdraw?');
        DBMS_OUTPUT.PUT_LINE('Trained on ' || v_n || ' enrollments (other years), tested on '
            || v_test || ' enrollments of ' || p_test_year || '.');
        DBMS_OUTPUT.PUT_LINE('In the test year ' || TO_CHAR(v_base, 'FM990.0')
            || '% actually failed or withdrew.');
        DBMS_OUTPUT.PUT_LINE(' ');
        DBMS_OUTPUT.PUT_LINE(RPAD('METHOD', 26) || LPAD('ACCURACY', 10) || LPAD('PRECISION', 11)
            || LPAD('RECALL', 9) || LPAD('F1', 8) || LPAD('CAUGHT', 8) || LPAD('MISSED', 8)
            || LPAD('FALSE', 8));
        print_line('RULE',        '1. Rule (first assessment)', v_run);
        print_line('NAIVE_BAYES', '2. Naive Bayes (6 facts)',   v_run);
        DBMS_OUTPUT.PUT_LINE(' ');
        DBMS_OUTPUT.PUT_LINE('Precision: of the students flagged, how many really failed or withdrew.');
        DBMS_OUTPUT.PUT_LINE('Recall: of the students who failed or withdrew, how many were flagged.');
        DBMS_OUTPUT.PUT_LINE('Better overall (F1): '
            || CASE WHEN v_nb_f1 > v_rule_f1 THEN 'Naive Bayes, by '
                    || TO_CHAR(v_nb_f1 - v_rule_f1, 'FM990.0') || ' points'
                    WHEN v_rule_f1 > v_nb_f1 THEN 'the rule, by '
                    || TO_CHAR(v_rule_f1 - v_nb_f1, 'FM990.0') || ' points'
                    ELSE 'a tie' END || '.');
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END train_and_compare;

    FUNCTION risk_probability (p_first_assessment IN VARCHAR2,
                               p_credits_band     IN VARCHAR2,
                               p_attempts         IN VARCHAR2,
                               p_imd_band         IN VARCHAR2,
                               p_education        IN VARCHAR2,
                               p_age_band         IN VARCHAR2) RETURN NUMBER IS
        v_n      NUMBER;
        v_n1     NUMBER;
        v_logit  NUMBER;
        v_sum    NUMBER;
    BEGIN
        SELECT train_rows, train_at_risk INTO v_n, v_n1
        FROM   Pred_Runs
        WHERE  run_id = (SELECT MAX(run_id) FROM Pred_Runs);

        -- Sum over the six facts of ln P(fact | risk) - ln P(fact | ok)
        SELECT SUM(LN((NVL(c1.cnt, 0) + 1) / (v_n1 + k.k))
                 - LN((NVL(c0.cnt, 0) + 1) / ((v_n - v_n1) + k.k)))
        INTO   v_sum
        FROM  (SELECT 'FIRST_ASSESSMENT' AS feature, p_first_assessment AS feature_value FROM dual UNION ALL
               SELECT 'CREDITS',   p_credits_band FROM dual UNION ALL
               SELECT 'ATTEMPTS',  p_attempts     FROM dual UNION ALL
               SELECT 'IMD',       p_imd_band     FROM dual UNION ALL
               SELECT 'EDUCATION', p_education    FROM dual UNION ALL
               SELECT 'AGE',       p_age_band     FROM dual) u
        JOIN  (SELECT feature, COUNT(DISTINCT feature_value) AS k
               FROM   Pred_NB_Counts GROUP BY feature) k ON k.feature = u.feature
        LEFT  JOIN Pred_NB_Counts c0
              ON c0.feature = u.feature AND c0.feature_value = u.feature_value AND c0.at_risk = 0
        LEFT  JOIN Pred_NB_Counts c1
              ON c1.feature = u.feature AND c1.feature_value = u.feature_value AND c1.at_risk = 1;

        v_logit := LN(v_n1 / v_n) - LN((v_n - v_n1) / v_n) + v_sum;
        RETURN ROUND(1 / (1 + EXP(-v_logit)), 4);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20602, 'No prediction model yet. Run: EXEC pkg_predict.train_and_compare(1);');
    END risk_probability;

END pkg_predict;
/

-- ---------------------------------------------------------------------
-- 4. Views for the website and the AI (aggregated only)
-- ---------------------------------------------------------------------
-- The comparison of the two methods, latest run
CREATE OR REPLACE VIEW v_ai_prediction_comparison AS
SELECT e.method,
       DECODE(e.method, 'RULE', 'Rule: first assessment not submitted or under 40',
                        'NAIVE_BAYES', 'Naive Bayes on 6 facts known after the first assessment') AS description,
       r.test_year,
       r.train_rows,
       r.test_rows,
       e.accuracy_pct, e.precision_pct, e.recall_pct, e.f1_pct,
       e.tp AS caught, e.fn AS missed, e.fp AS false_alarms, e.tn AS correctly_clear
FROM   Pred_Evaluation e
JOIN   Pred_Runs r ON r.run_id = e.run_id
WHERE  e.run_id = (SELECT MAX(run_id) FROM Pred_Runs);

-- Predicted against actual, per course and term (Naive Bayes, latest run)
CREATE OR REPLACE VIEW v_ai_risk_by_course AS
SELECT i.course,
       i.term,
       COUNT(*)                                        AS students,
       SUM(p.predicted)                                AS predicted_at_risk,
       SUM(p.actual)                                   AS actually_at_risk,
       SUM(CASE WHEN p.predicted = 1 AND p.actual = 1 THEN 1 ELSE 0 END) AS caught,
       ROUND(100 * AVG(p.risk_prob), 1)                AS avg_risk_pct
FROM   Pred_Results p
JOIN   v_prediction_input i ON i.enrollment_id = p.enrollment_id
WHERE  p.method = 'NAIVE_BAYES'
GROUP  BY i.course, i.term
HAVING COUNT(*) >= 10;

-- What the model learned: share at risk for each value of each fact
CREATE OR REPLACE VIEW v_ai_risk_factors AS
SELECT feature,
       feature_value,
       SUM(cnt)                                                  AS students,
       ROUND(100 * SUM(CASE WHEN at_risk = 1 THEN cnt ELSE 0 END) / SUM(cnt), 1) AS at_risk_pct
FROM   Pred_NB_Counts
GROUP  BY feature, feature_value
HAVING SUM(cnt) >= 10;

-- ---------------------------------------------------------------------
-- 5. Run it: train on 2013, test on 2014, compare (as admin.eric)
-- ---------------------------------------------------------------------
SET LINESIZE 200
EXEC pkg_predict.train_and_compare(p_user_id => 1, p_test_year => '2014');

-- A student role cannot run it                              -> ORA-20002
EXEC pkg_predict.train_and_compare(p_user_id => 6);

-- "What if": the same student, with and without the first assessment
SELECT pkg_predict.risk_probability('Not submitted', '61-90', 'First attempt', '20-30%',
                                    'Lower Than A Level', '0-35') AS risk_if_missed,
       pkg_predict.risk_probability('60-79', '61-90', 'First attempt', '20-30%',
                                    'Lower Than A Level', '0-35') AS risk_if_scored_60_79
FROM   dual;

SELECT method, accuracy_pct, precision_pct, recall_pct, f1_pct, caught, missed, false_alarms
FROM   v_ai_prediction_comparison ORDER BY method DESC;

EXEC pkg_security.log_out;

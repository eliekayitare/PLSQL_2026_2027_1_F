-- Run as MINDBRIDGE.
-- mb_predict: predicts how likely a new patient is to have depression, from their intake answers.
-- Two methods, both trained on the same 80% of survey students and tested on the same other 20%:
--   RATE_TABLE : the depression rate of past students with the same academic pressure,
--                financial stress and answer about suicidal thoughts (built here in PL/SQL)
--   LOGISTIC   : logistic regression on all intake answers (weights trained in the notebook,
--                stored in model_coefficients, and applied here in PL/SQL)
-- The method with the better accuracy on the test students is the one the system uses.

CREATE OR REPLACE PACKAGE mb_predict AS
  c_threshold    CONSTANT NUMBER := 0.50;   -- risk >= 50% counts as "predicted depressed"
  c_medium_risk  CONSTANT NUMBER := 0.40;
  c_high_risk    CONSTANT NUMBER := 0.70;
  c_min_group    CONSTANT NUMBER := 20;     -- smaller groups are too small to trust on their own

  FUNCTION predict_rate(p_academic_pressure IN NUMBER, p_financial_stress IN NUMBER,
                        p_suicidal IN VARCHAR2) RETURN NUMBER;

  FUNCTION predict_logistic(p_academic_pressure IN NUMBER, p_study_satisfaction IN NUMBER,
                            p_financial_stress IN NUMBER, p_sleep_band IN VARCHAR2, p_diet IN VARCHAR2,
                            p_study_hours IN NUMBER, p_suicidal IN VARCHAR2, p_family_history IN VARCHAR2)
                            RETURN NUMBER;

  FUNCTION best_method RETURN VARCHAR2;

  -- The prediction the system uses (best method), and which method produced it.
  FUNCTION predict_risk(p_academic_pressure IN NUMBER, p_study_satisfaction IN NUMBER,
                        p_financial_stress IN NUMBER, p_sleep_band IN VARCHAR2, p_diet IN VARCHAR2,
                        p_study_hours IN NUMBER, p_suicidal IN VARCHAR2, p_family_history IN VARCHAR2,
                        p_method OUT VARCHAR2) RETURN NUMBER;

  FUNCTION risk_level(p_risk IN NUMBER) RETURN VARCHAR2 DETERMINISTIC;

  PROCEDURE build_rate_table;
  PROCEDURE evaluate_methods;
  PROCEDURE refresh_model;
END mb_predict;
/

CREATE OR REPLACE PACKAGE BODY mb_predict AS

  FUNCTION risk_level(p_risk IN NUMBER) RETURN VARCHAR2 DETERMINISTIC IS
  BEGIN
    RETURN CASE WHEN p_risk >= c_high_risk THEN 'HIGH' WHEN p_risk >= c_medium_risk THEN 'MEDIUM' ELSE 'LOW' END;
  END risk_level;

  ---------------------------------------------------------------- method A
  PROCEDURE build_rate_table IS
  BEGIN
    DELETE FROM depression_risk_rates;

    -- (depressed + 1) / (students + 2) keeps small groups from getting a risk of exactly 0 or 1.
    INSERT INTO depression_risk_rates (academic_pressure, financial_stress, suicidal_thoughts, students, depressed, risk)
    SELECT academic_pressure, financial_stress, suicidal_thoughts,
           COUNT(*), SUM(depression), ROUND((SUM(depression) + 1) / (COUNT(*) + 2), 4)
      FROM survey_respondents
     WHERE is_test_row = 'N'
       AND academic_pressure IS NOT NULL AND financial_stress IS NOT NULL
     GROUP BY academic_pressure, financial_stress, suicidal_thoughts;

    mb_core.log_audit('DEPRESSION_RISK_RATES', 'ALL', 'REBUILT', NULL, 'groups=' || SQL%ROWCOUNT);
  END build_rate_table;

  FUNCTION predict_rate(p_academic_pressure IN NUMBER, p_financial_stress IN NUMBER,
                        p_suicidal IN VARCHAR2) RETURN NUMBER IS
    l_risk     NUMBER;
    l_students NUMBER := 0;
  BEGIN
    BEGIN
      SELECT r.risk, r.students INTO l_risk, l_students
        FROM depression_risk_rates r
       WHERE r.academic_pressure = p_academic_pressure
         AND r.financial_stress  = p_financial_stress
         AND r.suicidal_thoughts = p_suicidal;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN l_students := 0;
    END;

    -- Group too small (or an answer missing): use everyone with the same suicidal-thoughts answer,
    -- then everyone.
    IF l_students < c_min_group THEN
      SELECT (SUM(r.depressed) + 1) / (SUM(r.students) + 2) INTO l_risk
        FROM depression_risk_rates r
       WHERE r.suicidal_thoughts = p_suicidal;
      IF l_risk IS NULL THEN
        SELECT SUM(r.depressed) / NULLIF(SUM(r.students), 0) INTO l_risk FROM depression_risk_rates r;
      END IF;
    END IF;

    RETURN ROUND(NVL(l_risk, 0.5), 4);
  END predict_rate;

  ---------------------------------------------------------------- method B
  FUNCTION coef(p_name IN VARCHAR2) RETURN NUMBER IS
    l_value NUMBER;
  BEGIN
    SELECT coefficient INTO l_value FROM model_coefficients WHERE feature_name = p_name;
    RETURN l_value;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 0;
  END coef;

  FUNCTION predict_logistic(p_academic_pressure IN NUMBER, p_study_satisfaction IN NUMBER,
                            p_financial_stress IN NUMBER, p_sleep_band IN VARCHAR2, p_diet IN VARCHAR2,
                            p_study_hours IN NUMBER, p_suicidal IN VARCHAR2, p_family_history IN VARCHAR2)
                            RETURN NUMBER IS
    l_count NUMBER;
    l_z     NUMBER;
  BEGIN
    SELECT COUNT(*) INTO l_count FROM model_coefficients;
    IF l_count = 0 THEN
      RETURN NULL;   -- the notebook has not trained the model yet
    END IF;

    -- Same features, in the same form, as the notebook. Missing 1-5 answers count as the middle (3).
    -- Baselines: 7-8 hours of sleep, healthy diet.
    l_z := coef('intercept')
         + coef('academic_pressure')  * NVL(p_academic_pressure, 3)
         + coef('study_satisfaction') * NVL(p_study_satisfaction, 3)
         + coef('financial_stress')   * NVL(p_financial_stress, 3)
         + coef('study_hours')        * NVL(p_study_hours, 7)
         + coef('suicidal_thoughts')  * CASE p_suicidal WHEN 'Y' THEN 1 ELSE 0 END
         + coef('family_history')     * CASE p_family_history WHEN 'Y' THEN 1 ELSE 0 END
         + coef('sleep_lt5')          * CASE p_sleep_band WHEN '<5'  THEN 1 ELSE 0 END
         + coef('sleep_5_6')          * CASE p_sleep_band WHEN '5-6' THEN 1 ELSE 0 END
         + coef('sleep_gt8')          * CASE p_sleep_band WHEN '>8'  THEN 1 ELSE 0 END
         + coef('diet_moderate')      * CASE p_diet WHEN 'MODERATE'  THEN 1 ELSE 0 END
         + coef('diet_unhealthy')     * CASE p_diet WHEN 'UNHEALTHY' THEN 1 ELSE 0 END;

    RETURN ROUND(1 / (1 + EXP(-l_z)), 4);
  END predict_logistic;

  ---------------------------------------------------------------- comparing the two
  PROCEDURE evaluate_methods IS
    CURSOR c_test IS
      SELECT academic_pressure, study_satisfaction, financial_stress, sleep_band, diet, study_hours,
             suicidal_thoughts, family_history, depression
        FROM survey_respondents
       WHERE is_test_row = 'Y';
    TYPE t_test IS TABLE OF c_test%ROWTYPE;
    l_rows    t_test;
    l_n       NUMBER := 0;
    l_pos     NUMBER := 0;
    l_ok_a    NUMBER := 0;  l_tp_a NUMBER := 0;
    l_ok_b    NUMBER := 0;  l_tp_b NUMBER := 0;
    l_pred_a  NUMBER;
    l_pred_b  NUMBER;
    l_has_b   BOOLEAN;
    l_count   NUMBER;

    PROCEDURE save(p_method IN VARCHAR2, p_ok IN NUMBER, p_tp IN NUMBER) IS
    BEGIN
      MERGE INTO model_evaluation m
      USING (SELECT p_method AS method FROM dual) s ON (m.method = s.method)
       WHEN MATCHED THEN UPDATE SET m.test_rows = l_n,
                                    m.accuracy_pct = ROUND(100 * p_ok / l_n, 2),
                                    m.recall_pct = ROUND(100 * p_tp / NULLIF(l_pos, 0), 2),
                                    m.evaluated_at = SYSDATE
       WHEN NOT MATCHED THEN INSERT (method, test_rows, accuracy_pct, recall_pct)
            VALUES (p_method, l_n, ROUND(100 * p_ok / l_n, 2), ROUND(100 * p_tp / NULLIF(l_pos, 0), 2));
    END save;
  BEGIN
    SELECT COUNT(*) INTO l_count FROM model_coefficients;
    l_has_b := l_count > 0;

    OPEN c_test;
    LOOP
      FETCH c_test BULK COLLECT INTO l_rows LIMIT 2000;
      EXIT WHEN l_rows.COUNT = 0;
      FOR i IN 1 .. l_rows.COUNT LOOP
        l_n   := l_n + 1;
        l_pos := l_pos + l_rows(i).depression;

        l_pred_a := CASE WHEN predict_rate(l_rows(i).academic_pressure, l_rows(i).financial_stress,
                                           l_rows(i).suicidal_thoughts) >= c_threshold THEN 1 ELSE 0 END;
        IF l_pred_a = l_rows(i).depression THEN l_ok_a := l_ok_a + 1; END IF;
        IF l_pred_a = 1 AND l_rows(i).depression = 1 THEN l_tp_a := l_tp_a + 1; END IF;

        IF l_has_b THEN
          l_pred_b := CASE WHEN predict_logistic(l_rows(i).academic_pressure, l_rows(i).study_satisfaction,
                                                 l_rows(i).financial_stress, l_rows(i).sleep_band, l_rows(i).diet,
                                                 l_rows(i).study_hours, l_rows(i).suicidal_thoughts,
                                                 l_rows(i).family_history) >= c_threshold THEN 1 ELSE 0 END;
          IF l_pred_b = l_rows(i).depression THEN l_ok_b := l_ok_b + 1; END IF;
          IF l_pred_b = 1 AND l_rows(i).depression = 1 THEN l_tp_b := l_tp_b + 1; END IF;
        END IF;
      END LOOP;
    END LOOP;
    CLOSE c_test;

    IF l_n = 0 THEN
      mb_core.raise_error(mb_core.c_err_not_found, 'No test students found. Load the survey data first.');
    END IF;

    save('RATE_TABLE', l_ok_a, l_tp_a);
    IF l_has_b THEN
      save('LOGISTIC', l_ok_b, l_tp_b);
    END IF;
    mb_core.log_audit('MODEL_EVALUATION', 'ALL', 'EVALUATED', NULL, 'test_rows=' || l_n || ' best=' || best_method);
  END evaluate_methods;

  FUNCTION best_method RETURN VARCHAR2 IS
    l_method model_evaluation.method%TYPE;
  BEGIN
    SELECT method INTO l_method FROM model_evaluation ORDER BY accuracy_pct DESC FETCH FIRST 1 ROW ONLY;
    RETURN l_method;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN 'RATE_TABLE';
  END best_method;

  FUNCTION predict_risk(p_academic_pressure IN NUMBER, p_study_satisfaction IN NUMBER,
                        p_financial_stress IN NUMBER, p_sleep_band IN VARCHAR2, p_diet IN VARCHAR2,
                        p_study_hours IN NUMBER, p_suicidal IN VARCHAR2, p_family_history IN VARCHAR2,
                        p_method OUT VARCHAR2) RETURN NUMBER IS
    l_risk NUMBER;
  BEGIN
    p_method := best_method;
    IF p_method = 'LOGISTIC' THEN
      l_risk := predict_logistic(p_academic_pressure, p_study_satisfaction, p_financial_stress,
                                 p_sleep_band, p_diet, p_study_hours, p_suicidal, p_family_history);
    END IF;
    IF l_risk IS NULL THEN
      p_method := 'RATE_TABLE';
      l_risk := predict_rate(p_academic_pressure, p_financial_stress, p_suicidal);
    END IF;
    RETURN l_risk;
  END predict_risk;

  PROCEDURE refresh_model IS
  BEGIN
    build_rate_table;
    evaluate_methods;
  END refresh_model;
END mb_predict;
/

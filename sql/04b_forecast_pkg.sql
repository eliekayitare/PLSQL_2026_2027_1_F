-- Project: Vehicle Safety Recall and Complaint Tracker (NHTSA)
-- Rule constant: a make is "above forecast" when its complaints in a month
-- are more than this percentage over the predicted number

CREATE OR REPLACE PACKAGE nhtsa_forecast_pkg AS
  c_margin_pct CONSTANT NUMBER := 20;

  FUNCTION margin_pct RETURN NUMBER;

  PROCEDURE clear_predictions(p_user_id IN NUMBER);

  PROCEDURE save_prediction(
    p_user_id         IN NUMBER,
    p_make_id         IN NUMBER,
    p_target_month    IN DATE,
    p_predicted_count IN NUMBER,
    p_method          IN VARCHAR2,
    p_is_selected     IN VARCHAR2
  );

  FUNCTION is_above_forecast(p_make_id IN NUMBER, p_month IN DATE) RETURN NUMBER;
END nhtsa_forecast_pkg;
/

CREATE OR REPLACE PACKAGE BODY nhtsa_forecast_pkg AS

  FUNCTION margin_pct RETURN NUMBER IS
  BEGIN
    RETURN c_margin_pct;
  END margin_pct;

  PROCEDURE clear_predictions(p_user_id IN NUMBER) IS
  BEGIN
    nhtsa_rules_pkg.check_user_access(p_user_id, 'SAFETY_ANALYST,ADMIN');
    DELETE FROM predictions;
  END clear_predictions;

  PROCEDURE save_prediction(
    p_user_id         IN NUMBER,
    p_make_id         IN NUMBER,
    p_target_month    IN DATE,
    p_predicted_count IN NUMBER,
    p_method          IN VARCHAR2,
    p_is_selected     IN VARCHAR2
  ) IS
  BEGIN
    nhtsa_rules_pkg.check_user_access(p_user_id, 'SAFETY_ANALYST,ADMIN');

    IF p_predicted_count < 0 THEN
      RAISE_APPLICATION_ERROR(-20020, 'Predicted complaint count cannot be negative.');
    END IF;

    INSERT INTO predictions (make_id, target_month, predicted_count, method, is_selected)
    VALUES (p_make_id, TRUNC(p_target_month, 'MM'), ROUND(p_predicted_count, 1),
            UPPER(p_method), UPPER(p_is_selected));
  END save_prediction;

  FUNCTION is_above_forecast(p_make_id IN NUMBER, p_month IN DATE) RETURN NUMBER IS
    v_pred   NUMBER;
    v_actual NUMBER;
  BEGIN
    SELECT MAX(predicted_count) INTO v_pred
    FROM   predictions
    WHERE  make_id = p_make_id
    AND    target_month = TRUNC(p_month, 'MM')
    AND    is_selected = 'Y';

    IF v_pred IS NULL THEN
      RETURN 0;
    END IF;

    SELECT COUNT(*) INTO v_actual
    FROM   complaints c
    JOIN   models m ON m.model_id = c.model_id
    WHERE  m.make_id = p_make_id
    AND    c.received_date >= TRUNC(p_month, 'MM')
    AND    c.received_date <  ADD_MONTHS(TRUNC(p_month, 'MM'), 1);

    IF v_actual > v_pred * (1 + c_margin_pct / 100) THEN
      RETURN 1;
    END IF;
    RETURN 0;
  END is_above_forecast;

END nhtsa_forecast_pkg;
/

CREATE OR REPLACE VIEW v_forecast_status AS
SELECT mk.make_name,
       p.target_month,
       p.predicted_count,
       a.actual_count,
       ROUND(100 * (a.actual_count - p.predicted_count) / NULLIF(p.predicted_count, 0), 1) AS pct_over_forecast,
       CASE WHEN a.actual_count > p.predicted_count * (1 + nhtsa_forecast_pkg.margin_pct / 100)
            THEN 'ABOVE FORECAST' ELSE 'NORMAL' END AS status
FROM   predictions p
JOIN   makes mk ON mk.make_id = p.make_id
JOIN  (SELECT m.make_id, TRUNC(c.received_date, 'MM') AS month_start, COUNT(*) AS actual_count
       FROM   complaints c
       JOIN   models m ON m.model_id = c.model_id
       GROUP  BY m.make_id, TRUNC(c.received_date, 'MM')) a
       ON a.make_id = p.make_id AND a.month_start = p.target_month
WHERE  p.is_selected = 'Y';

SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('NHTSA_FORECAST_PKG', 'V_FORECAST_STATUS') ORDER BY object_name, object_type;
SELECT name, type, line, text FROM user_errors ORDER BY name, sequence;

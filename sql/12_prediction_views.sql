-- 12_prediction_views.sql
-- Prediction comparison views
CREATE OR REPLACE VIEW vw_prediction_comparison AS
SELECT
  a.scope_id AS state_name,
  a.actual_value AS baseline_score_2021,
  a.predicted_value AS linear_regression_2024,
  b.predicted_value AS weighted_trend_2024,
  ROUND(a.predicted_value - b.predicted_value,4) AS method_delta
FROM predictions a
JOIN predictions b
  ON a.scope_id=b.scope_id AND a.period_label=b.period_label
 AND b.method_name='WEIGHTED_TREND' AND b.scope_level='STATE'
WHERE a.period_label='2024_PROJ' AND a.method_name='LINEAR_REGRESSION' AND a.scope_level='STATE';

CREATE OR REPLACE VIEW vw_prediction_model_metrics AS
SELECT method_name, predicted_value AS mae, actual_value AS rmse, notes
FROM predictions
WHERE period_label='2024_PROJ' AND scope_level='MODEL';

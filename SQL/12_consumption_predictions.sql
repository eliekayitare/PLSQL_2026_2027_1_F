INSERT INTO consumption_predictions (
    household_id,
    prediction_date,
    predicted_consumption,
    prediction_method
)
SELECT
    household_id,
    ADD_MONTHS(MAX(billing_month), 1),
    ROUND(AVG(total_consumption_kwh), 3),
    'Three-month moving average'
FROM (
    SELECT
        household_id,
        billing_month,
        total_consumption_kwh,
        ROW_NUMBER() OVER (
            PARTITION BY household_id
            ORDER BY billing_month DESC
        ) AS month_rank
    FROM vw_monthly_consumption
)
WHERE month_rank <= 3
GROUP BY household_id;

COMMIT;

SELECT
    prediction_id,
    household_id,
    prediction_date,
    predicted_consumption,
    prediction_method
FROM consumption_predictions;
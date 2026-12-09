CREATE OR REPLACE VIEW vw_monthly_electricity_cost AS
SELECT
    v.household_id,
    v.billing_month,
    v.total_consumption_kwh,
    t.price_per_kwh,
    ROUND(v.total_consumption_kwh * t.price_per_kwh, 2) AS estimated_cost
FROM vw_monthly_consumption v
JOIN tariffs t
    ON v.billing_month BETWEEN TRUNC(t.effective_from, 'MM')
                           AND TRUNC(t.effective_to, 'MM');
--check                         
SELECT *
FROM vw_monthly_electricity_cost
ORDER BY billing_month;




CREATE OR REPLACE VIEW vw_prediction_model_comparison AS
WITH monthly_data AS (
    SELECT
        household_id,
        billing_month,
        total_consumption_kwh,
        ROW_NUMBER() OVER (
            PARTITION BY household_id
            ORDER BY billing_month
        ) AS month_number
    FROM vw_monthly_consumption
),
model_predictions AS (
    SELECT
        household_id,
        billing_month,
        total_consumption_kwh AS actual_consumption,
        month_number,

        AVG(total_consumption_kwh) OVER (
            PARTITION BY household_id
            ORDER BY month_number
            ROWS BETWEEN 3 PRECEDING AND 1 PRECEDING
        ) AS moving_average_prediction,

        REGR_INTERCEPT(
            total_consumption_kwh,
            month_number
        ) OVER (
            PARTITION BY household_id
            ORDER BY month_number
            ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
        )
        +
        REGR_SLOPE(
            total_consumption_kwh,
            month_number
        ) OVER (
            PARTITION BY household_id
            ORDER BY month_number
            ROWS BETWEEN UNBOUNDED PRECEDING AND 1 PRECEDING
        ) * month_number AS linear_regression_prediction

    FROM monthly_data
)
SELECT
    household_id,
    billing_month,
    actual_consumption,
    ROUND(moving_average_prediction, 3) AS moving_average_prediction,
    ROUND(linear_regression_prediction, 3) AS linear_regression_prediction
FROM model_predictions
WHERE month_number >= 5;

----
SELECT
    ROUND(AVG(ABS(actual_consumption - moving_average_prediction)), 3)
        AS moving_average_mae,

    ROUND(AVG(ABS(actual_consumption - linear_regression_prediction)), 3)
        AS linear_regression_mae,

    ROUND(AVG(ABS((actual_consumption - moving_average_prediction)
        / NULLIF(actual_consumption, 0)) * 100), 2)
        AS moving_average_mape,

    ROUND(AVG(ABS((actual_consumption - linear_regression_prediction)
        / NULLIF(actual_consumption, 0)) * 100), 2)
        AS linear_regression_mape

FROM vw_prediction_model_comparison;

----
INSERT INTO consumption_predictions (
    household_id,
    prediction_date,
    predicted_consumption,
    prediction_method
)
WITH monthly_data AS (
    SELECT
        household_id,
        billing_month,
        total_consumption_kwh,
        ROW_NUMBER() OVER (
            PARTITION BY household_id
            ORDER BY billing_month
        ) AS month_number
    FROM vw_monthly_consumption
),
regression_forecast AS (
    SELECT
        household_id,
        ADD_MONTHS(MAX(billing_month), 1) AS prediction_date,
        ROUND(
            REGR_INTERCEPT(total_consumption_kwh, month_number)
            + REGR_SLOPE(total_consumption_kwh, month_number)
              * (MAX(month_number) + 1),
            3
        ) AS predicted_consumption
    FROM monthly_data
    GROUP BY household_id
)
SELECT
    f.household_id,
    f.prediction_date,
    f.predicted_consumption,
    'Linear Regression'
FROM regression_forecast f
WHERE NOT EXISTS (
    SELECT 1
    FROM consumption_predictions p
    WHERE p.household_id = f.household_id
      AND p.prediction_date = f.prediction_date
      AND p.prediction_method = 'Linear Regression'
);

COMMIT;

--duplicate handling
SELECT COUNT(*) AS duplicate_groups
FROM (
    SELECT batch_id, reading_date, reading_time
    FROM staging_readings
    GROUP BY batch_id, reading_date, reading_time
    HAVING COUNT(*) > 1
);

--check role permissions
SELECT
    r.role_name,
    COUNT(rp.permission_id) AS permission_count
FROM roles r
LEFT JOIN role_permissions rp
    ON r.role_id = rp.role_id
GROUP BY r.role_name
ORDER BY r.role_name;
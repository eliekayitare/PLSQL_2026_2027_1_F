INSERT INTO consumption_alerts (
    household_id,
    alert_type,
    alert_message,
    severity,
    alert_date
)
SELECT
    household_id,
    'HIGH_CONSUMPTION',
    'Monthly consumption exceeded 1000 kWh.',
    'HIGH',
    billing_month
FROM vw_monthly_consumption
WHERE total_consumption_kwh > 1000;

COMMIT;



SELECT
    alert_type,
    severity,
    COUNT(*) AS total_alerts
FROM consumption_alerts
GROUP BY alert_type, severity;
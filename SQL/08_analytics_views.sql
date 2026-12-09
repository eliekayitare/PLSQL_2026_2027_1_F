CREATE OR REPLACE VIEW vw_monthly_consumption AS
SELECT
    m.household_id,
    r.meter_id,
    TRUNC(r.reading_date, 'MM') AS billing_month,
    ROUND(SUM(r.global_active_power) / 60, 3) AS total_consumption_kwh,
    ROUND(AVG(r.global_active_power), 3) AS average_power_kw,
    ROUND(MAX(r.global_active_power), 3) AS maximum_power_kw
FROM electricity_readings r
JOIN meters m
    ON r.meter_id = m.meter_id
GROUP BY
    m.household_id,
    r.meter_id,
    TRUNC(r.reading_date, 'MM');
    
SELECT * FROM vw_monthly_consumption
ORDER BY billing_month;
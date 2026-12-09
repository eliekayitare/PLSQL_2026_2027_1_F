INSERT INTO electricity_bills (
    household_id,
    tariff_id,
    billing_month,
    total_consumption,
    total_cost,
    payment_status
)
SELECT
    v.household_id,
    t.tariff_id,
    v.billing_month,
    v.total_consumption_kwh,
    ROUND(v.total_consumption_kwh * t.price_per_kwh, 2),
    'UNPAID'
FROM vw_monthly_consumption v
JOIN tariffs t
    ON v.billing_month BETWEEN TRUNC(t.effective_from, 'MM')
                            AND TRUNC(t.effective_to, 'MM');

COMMIT;

SELECT
    COUNT(*) AS total_bills,
    ROUND(SUM(total_consumption), 2) AS total_consumption,
    ROUND(SUM(total_cost), 2) AS total_billed
FROM electricity_bills;
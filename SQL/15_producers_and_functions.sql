CREATE OR REPLACE PROCEDURE generate_monthly_bills
AS
BEGIN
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
                               AND TRUNC(t.effective_to, 'MM')
    WHERE NOT EXISTS (
        SELECT 1
        FROM electricity_bills b
        WHERE b.household_id = v.household_id
          AND b.billing_month = v.billing_month
    );

    DBMS_OUTPUT.PUT_LINE(
        SQL%ROWCOUNT || ' monthly bills generated.'
    );
END;
/


CREATE OR REPLACE FUNCTION get_household_consumption (
    p_household_id IN NUMBER,
    p_month IN DATE
)
RETURN NUMBER
IS
    v_consumption NUMBER;
BEGIN
    SELECT NVL(SUM(r.global_active_power) / 60, 0)
    INTO v_consumption
    FROM electricity_readings r
    JOIN meters m
        ON r.meter_id = m.meter_id
    WHERE m.household_id = p_household_id
      AND r.reading_date >= TRUNC(p_month, 'MM')
      AND r.reading_date < ADD_MONTHS(TRUNC(p_month, 'MM'), 1);

    RETURN ROUND(v_consumption, 3);
END;
/

CREATE OR REPLACE PROCEDURE update_bill_payment_status (
    p_bill_id IN NUMBER,
    p_new_status IN VARCHAR2
)
AS
BEGIN
    IF p_new_status NOT IN ('PAID', 'UNPAID', 'OVERDUE') THEN
        RAISE_APPLICATION_ERROR(
            -20001,
            'Invalid payment status.'
        );
    END IF;

    UPDATE electricity_bills
    SET payment_status = p_new_status
    WHERE bill_id = p_bill_id;

    IF SQL%ROWCOUNT = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20002,
            'Bill not found.'
        );
    END IF;

    COMMIT;
END;
/

--check
SELECT
    object_name,
    object_type,
    status
FROM user_objects
WHERE object_name IN (
    'GENERATE_MONTHLY_BILLS',
    'GET_HOUSEHOLD_CONSUMPTION',
    'UPDATE_BILL_PAYMENT_STATUS'
)
ORDER BY object_type, object_name;



CREATE OR REPLACE PROCEDURE resolve_consumption_alert (
    p_alert_id IN NUMBER
)
AS
BEGIN
    UPDATE consumption_alerts
    SET alert_status = 'RESOLVED'
    WHERE alert_id = p_alert_id;

    IF SQL%ROWCOUNT = 0 THEN
        RAISE_APPLICATION_ERROR(
            -20003,
            'Consumption alert not found.'
        );
    END IF;

    COMMIT;
END;
/
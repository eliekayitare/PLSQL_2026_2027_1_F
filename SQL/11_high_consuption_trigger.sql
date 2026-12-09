CREATE OR REPLACE TRIGGER trg_high_consumption_alert
FOR INSERT ON electricity_readings
COMPOUND TRIGGER

    TYPE t_month_record IS RECORD (
        meter_id NUMBER,
        month_start DATE
    );

    TYPE t_month_table IS TABLE OF t_month_record
        INDEX BY PLS_INTEGER;

    g_months t_month_table;
    g_count PLS_INTEGER := 0;

    AFTER EACH ROW IS
    BEGIN
        g_count := g_count + 1;

        g_months(g_count).meter_id := :NEW.meter_id;
        g_months(g_count).month_start :=
            TRUNC(:NEW.reading_date, 'MM');
    END AFTER EACH ROW;

    AFTER STATEMENT IS
        v_household_id NUMBER;
        v_consumption NUMBER;
        v_already_alerted NUMBER;
        v_duplicate BOOLEAN;
    BEGIN
        FOR i IN 1 .. g_count LOOP

            v_duplicate := FALSE;

            FOR j IN 1 .. i - 1 LOOP
                IF g_months(i).meter_id = g_months(j).meter_id
                   AND g_months(i).month_start =
                       g_months(j).month_start THEN
                    v_duplicate := TRUE;
                    EXIT;
                END IF;
            END LOOP;

            IF NOT v_duplicate THEN

                SELECT household_id
                INTO v_household_id
                FROM meters
                WHERE meter_id = g_months(i).meter_id;

                SELECT NVL(SUM(global_active_power) / 60, 0)
                INTO v_consumption
                FROM electricity_readings
                WHERE meter_id = g_months(i).meter_id
                  AND reading_date >= g_months(i).month_start
                  AND reading_date < ADD_MONTHS(
                      g_months(i).month_start, 1
                  );

                IF v_consumption > 1000 THEN

                    SELECT COUNT(*)
                    INTO v_already_alerted
                    FROM consumption_alerts
                    WHERE household_id = v_household_id
                      AND alert_type = 'HIGH_CONSUMPTION'
                      AND alert_date = g_months(i).month_start;

                    IF v_already_alerted = 0 THEN
                        INSERT INTO consumption_alerts (
                            household_id,
                            alert_type,
                            alert_message,
                            severity,
                            alert_date
                        )
                        VALUES (
                            v_household_id,
                            'HIGH_CONSUMPTION',
                            'Monthly electricity consumption exceeded 1000 kWh.',
                            'HIGH',
                            g_months(i).month_start
                        );
                    END IF;

                END IF;
            END IF;

        END LOOP;
    END AFTER STATEMENT;

END trg_high_consumption_alert;
/


SELECT
    trigger_name,
    status
FROM user_triggers
WHERE trigger_name = 'TRG_HIGH_CONSUMPTION_ALERT';

SELECT
    billing_month,
    total_consumption_kwh
FROM vw_monthly_consumption
ORDER BY billing_month DESC
FETCH FIRST 1 ROW ONLY;
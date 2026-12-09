INSERT INTO electricity_readings (
    meter_id,
    reading_date,
    reading_time,
    global_active_power,
    global_reactive_power,
    voltage,
    global_intensity,
    sub_metering_1,
    sub_metering_2,
    sub_metering_3
)
SELECT
    1,
    TO_DATE(reading_date, 'DD/MM/YYYY'),
    reading_time,
    TO_NUMBER(global_active_power),
    TO_NUMBER(global_reactive_power),
    TO_NUMBER(voltage),
    TO_NUMBER(global_intensity),
    TO_NUMBER(sub_metering_1),
    TO_NUMBER(sub_metering_2),
    TO_NUMBER(sub_metering_3)
FROM staging_readings
WHERE batch_id = 1
  AND validation_status = 'VALID';

COMMIT;

SELECT
    COUNT(*) AS total_readings,
    MIN(reading_date) AS first_reading,
    MAX(reading_date) AS last_reading,
    ROUND(AVG(global_active_power), 3) AS avg_active_power,
    ROUND(MAX(global_active_power), 3) AS max_active_power
FROM electricity_readings;
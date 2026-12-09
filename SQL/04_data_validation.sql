CREATE OR REPLACE PROCEDURE validate_electricity_readings (
    p_batch_id IN NUMBER
)
AS
BEGIN
    -- Reset previous validation results for this batch
    DELETE FROM rejected_records
    WHERE batch_id = p_batch_id;

    UPDATE staging_readings
    SET validation_status = 'PENDING'
    WHERE batch_id = p_batch_id;

    -- Identify and record rejected records
    INSERT INTO rejected_records (
        staging_id,
        batch_id,
        rejection_reason
    )
    SELECT
        staging_id,
        batch_id,
        CASE
            WHEN reading_date IS NULL
              OR VALIDATE_CONVERSION(
                     reading_date AS DATE,
                     'DD/MM/YYYY'
                 ) = 0
                THEN 'Invalid or missing date'

            WHEN reading_time IS NULL
              OR NOT REGEXP_LIKE(
                     reading_time,
                     '^([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$'
                 )
                THEN 'Invalid or missing time'

            WHEN global_active_power IS NULL
              OR global_active_power = '?'
              OR NOT REGEXP_LIKE(global_active_power,
                                 '^[0-9]+(\.[0-9]+)?$')
                THEN 'Invalid or missing active power'

            WHEN global_reactive_power IS NULL
              OR global_reactive_power = '?'
              OR NOT REGEXP_LIKE(global_reactive_power,
                                 '^[0-9]+(\.[0-9]+)?$')
                THEN 'Invalid or missing reactive power'

            WHEN voltage IS NULL
              OR voltage = '?'
              OR NOT REGEXP_LIKE(voltage,
                                 '^[0-9]+(\.[0-9]+)?$')
                THEN 'Invalid or missing voltage'

            WHEN global_intensity IS NULL
              OR global_intensity = '?'
              OR NOT REGEXP_LIKE(global_intensity,
                                 '^[0-9]+(\.[0-9]+)?$')
                THEN 'Invalid or missing intensity'

            WHEN sub_metering_1 IS NULL
              OR sub_metering_1 = '?'
              OR NOT REGEXP_LIKE(sub_metering_1,
                                 '^[0-9]+(\.[0-9]+)?$')
                THEN 'Invalid or missing sub-metering 1'

            WHEN sub_metering_2 IS NULL
              OR sub_metering_2 = '?'
              OR NOT REGEXP_LIKE(sub_metering_2,
                                 '^[0-9]+(\.[0-9]+)?$')
                THEN 'Invalid or missing sub-metering 2'

            WHEN sub_metering_3 IS NULL
              OR sub_metering_3 = '?'
              OR NOT REGEXP_LIKE(sub_metering_3,
                                 '^[0-9]+(\.[0-9]+)?$')
                THEN 'Invalid or missing sub-metering 3'

            WHEN TO_NUMBER(global_active_power) < 0
              OR TO_NUMBER(global_reactive_power) < 0
              OR TO_NUMBER(voltage) <= 0
              OR TO_NUMBER(global_intensity) < 0
              OR TO_NUMBER(sub_metering_1) < 0
              OR TO_NUMBER(sub_metering_2) < 0
              OR TO_NUMBER(sub_metering_3) < 0
                THEN 'Negative or invalid measurement value'

            ELSE 'Invalid record'
        END
    FROM staging_readings
    WHERE batch_id = p_batch_id
      AND (
          reading_date IS NULL
          OR VALIDATE_CONVERSION(reading_date AS DATE, 'DD/MM/YYYY') = 0
          OR reading_time IS NULL
          OR NOT REGEXP_LIKE(reading_time,
                             '^([01][0-9]|2[0-3]):[0-5][0-9]:[0-5][0-9]$')
          OR global_active_power IS NULL
          OR global_active_power = '?'
          OR NOT REGEXP_LIKE(global_active_power, '^[0-9]+(\.[0-9]+)?$')
          OR global_reactive_power IS NULL
          OR global_reactive_power = '?'
          OR NOT REGEXP_LIKE(global_reactive_power, '^[0-9]+(\.[0-9]+)?$')
          OR voltage IS NULL
          OR voltage = '?'
          OR NOT REGEXP_LIKE(voltage, '^[0-9]+(\.[0-9]+)?$')
          OR global_intensity IS NULL
          OR global_intensity = '?'
          OR NOT REGEXP_LIKE(global_intensity, '^[0-9]+(\.[0-9]+)?$')
          OR sub_metering_1 IS NULL
          OR sub_metering_1 = '?'
          OR NOT REGEXP_LIKE(sub_metering_1, '^[0-9]+(\.[0-9]+)?$')
          OR sub_metering_2 IS NULL
          OR sub_metering_2 = '?'
          OR NOT REGEXP_LIKE(sub_metering_2, '^[0-9]+(\.[0-9]+)?$')
          OR sub_metering_3 IS NULL
          OR sub_metering_3 = '?'
          OR NOT REGEXP_LIKE(sub_metering_3, '^[0-9]+(\.[0-9]+)?$')
          OR (
              REGEXP_LIKE(global_active_power, '^[0-9]+(\.[0-9]+)?$')
              AND TO_NUMBER(global_active_power) < 0
          )
          OR (
              REGEXP_LIKE(global_reactive_power, '^[0-9]+(\.[0-9]+)?$')
              AND TO_NUMBER(global_reactive_power) < 0
          )
          OR (
              REGEXP_LIKE(voltage, '^[0-9]+(\.[0-9]+)?$')
              AND TO_NUMBER(voltage) <= 0
          )
          OR (
              REGEXP_LIKE(global_intensity, '^[0-9]+(\.[0-9]+)?$')
              AND TO_NUMBER(global_intensity) < 0
          )
          OR (
              REGEXP_LIKE(sub_metering_1, '^[0-9]+(\.[0-9]+)?$')
              AND TO_NUMBER(sub_metering_1) < 0
          )
          OR (
              REGEXP_LIKE(sub_metering_2, '^[0-9]+(\.[0-9]+)?$')
              AND TO_NUMBER(sub_metering_2) < 0
          )
          OR (
              REGEXP_LIKE(sub_metering_3, '^[0-9]+(\.[0-9]+)?$')
              AND TO_NUMBER(sub_metering_3) < 0
          )
      );

    -- Mark rejected records
    UPDATE staging_readings s
    SET validation_status = 'REJECTED'
    WHERE batch_id = p_batch_id
      AND EXISTS (
          SELECT 1
          FROM rejected_records r
          WHERE r.staging_id = s.staging_id
      );

    -- Mark valid records
    UPDATE staging_readings
    SET validation_status = 'VALID'
    WHERE batch_id = p_batch_id
      AND validation_status = 'PENDING';

    -- Update batch statistics
    UPDATE data_import_batches
    SET accepted_records = (
            SELECT COUNT(*)
            FROM staging_readings
            WHERE batch_id = p_batch_id
              AND validation_status = 'VALID'
        ),
        rejected_records = (
            SELECT COUNT(*)
            FROM staging_readings
            WHERE batch_id = p_batch_id
              AND validation_status = 'REJECTED'
        )
    WHERE batch_id = p_batch_id;

    COMMIT;
END;
/

BEGIN
    validate_electricity_readings(1);
END;
/

SELECT
    validation_status,
    COUNT(*) AS total_records
FROM staging_readings
GROUP BY validation_status
ORDER BY validation_status;

SELECT
    rejection_reason,
    COUNT(*) AS total
FROM rejected_records
GROUP BY rejection_reason
ORDER BY total DESC;


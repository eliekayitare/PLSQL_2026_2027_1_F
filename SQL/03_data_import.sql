-- Create an import batch for the UCI dataset

INSERT INTO data_import_batches (
    file_name,
    import_status
)
VALUES (
    'household_power_consumption.txt',
    'PENDING'
);

COMMIT;

-- Display the import batch
SELECT * FROM data_import_batches;

SELECT batch_id, file_name, import_status
FROM data_import_batches;

ALTER TABLE staging_readings
MODIFY batch_id DEFAULT 1;

SELECT
    COUNT(*) AS total_records,
    COUNT(batch_id) AS records_with_batch,
    COUNT(*) - COUNT(batch_id) AS missing_batch_ids
FROM staging_readings;

SELECT
    batch_id,
    COUNT(*) AS imported_records
FROM staging_readings
GROUP BY batch_id;

UPDATE data_import_batches
SET total_records = (
        SELECT COUNT(*)
        FROM staging_readings
        WHERE batch_id = 1
    ),
    import_status = 'COMPLETED'
WHERE batch_id = 1;

COMMIT;

SELECT * FROM data_import_batches;
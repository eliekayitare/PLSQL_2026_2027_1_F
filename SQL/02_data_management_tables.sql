CREATE TABLE data_import_batches (
    batch_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    file_name VARCHAR2(255) NOT NULL,
    import_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    total_records NUMBER DEFAULT 0,
    accepted_records NUMBER DEFAULT 0,
    rejected_records NUMBER DEFAULT 0,
    import_status VARCHAR2(30) DEFAULT 'PENDING',

    CONSTRAINT chk_batch_status
        CHECK (import_status IN ('PENDING', 'PROCESSING', 'COMPLETED', 'FAILED'))
);

CREATE TABLE staging_readings (
    staging_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    batch_id NUMBER NOT NULL,
    reading_date VARCHAR2(20),
    reading_time VARCHAR2(20),
    global_active_power VARCHAR2(30),
    global_reactive_power VARCHAR2(30),
    voltage VARCHAR2(30),
    global_intensity VARCHAR2(30),
    sub_metering_1 VARCHAR2(30),
    sub_metering_2 VARCHAR2(30),
    sub_metering_3 VARCHAR2(30),
    validation_status VARCHAR2(20) DEFAULT 'PENDING',

    CONSTRAINT fk_staging_batch
        FOREIGN KEY (batch_id)
        REFERENCES data_import_batches(batch_id),

    CONSTRAINT chk_staging_status
        CHECK (validation_status IN ('PENDING', 'VALID', 'REJECTED'))
);

CREATE TABLE rejected_records (
    rejection_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    staging_id NUMBER NOT NULL,
    batch_id NUMBER NOT NULL,
    rejection_reason VARCHAR2(500) NOT NULL,
    rejected_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,

    CONSTRAINT fk_rejected_staging
        FOREIGN KEY (staging_id)
        REFERENCES staging_readings(staging_id),

    CONSTRAINT fk_rejected_batch
        FOREIGN KEY (batch_id)
        REFERENCES data_import_batches(batch_id),

    CONSTRAINT uq_rejected_staging
        UNIQUE (staging_id)
);

SELECT
    a.table_name,
    a.constraint_name,
    a.r_constraint_name,
    c_pk.table_name AS referenced_table
FROM user_constraints a
JOIN user_constraints c_pk
    ON a.r_constraint_name = c_pk.constraint_name
WHERE a.constraint_type = 'R'
ORDER BY a.table_name;
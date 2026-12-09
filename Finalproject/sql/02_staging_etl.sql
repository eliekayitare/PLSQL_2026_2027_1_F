-- ============================================================================
-- File: 02_staging_etl.sql
-- Project: Driving School Management System (DSMS) - INSY 8311 Final Project
-- Student: Shania Nyakare (ID: 29700)
-- Purpose: Staging table, REJECTED_ROWS quarantine table, and PKG_ETL using
--          BULK COLLECT + FORALL for >100,000 UK DVSA driving test records
-- Run as: DSMS_DEV connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- 1. Staging Table for raw GOV.UK DVSA Practical Car Test records
CREATE TABLE stg_gov_driving_raw (
    stg_id          NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    raw_year        VARCHAR2(20),
    raw_month       VARCHAR2(20),
    raw_center      VARCHAR2(120),
    raw_gender      VARCHAR2(30),
    raw_age         VARCHAR2(20),
    raw_conducted   VARCHAR2(30),
    raw_passed      VARCHAR2(30),
    loaded_flag     CHAR(1) DEFAULT 'N' NOT NULL,
    load_timestamp  TIMESTAMP DEFAULT SYSTIMESTAMP NOT NULL
);

-- 2. Quarantine Table for invalid / dirty staging records
CREATE TABLE rejected_rows (
    reject_id        NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    source_table     VARCHAR2(40)  DEFAULT 'STG_GOV_DRIVING_RAW' NOT NULL,
    source_row_id    NUMBER,
    raw_payload      VARCHAR2(500) NOT NULL,
    rejection_reason VARCHAR2(200) NOT NULL,
    rejected_at      TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL
);

-- 3. Package Specification: PKG_ETL
CREATE OR REPLACE PACKAGE pkg_etl AS
    PROCEDURE load_and_clean_dvsa_data(p_batch_size IN PLS_INTEGER DEFAULT 5000);
    PROCEDURE print_etl_summary;
END pkg_etl;
/

-- 4. Package Body: PKG_ETL (BULK COLLECT + FORALL + Quarantine)
CREATE OR REPLACE PACKAGE BODY pkg_etl AS

    FUNCTION derive_age_group(p_age IN NUMBER) RETURN VARCHAR2 IS
    BEGIN
        IF p_age BETWEEN 17 AND 20 THEN RETURN '17-20';
        ELSIF p_age BETWEEN 21 AND 25 THEN RETURN '21-25';
        ELSIF p_age BETWEEN 26 AND 35 THEN RETURN '26-35';
        ELSIF p_age BETWEEN 36 AND 50 THEN RETURN '36-50';
        ELSE RETURN '51+';
        END IF;
    END derive_age_group;

    PROCEDURE load_and_clean_dvsa_data(p_batch_size IN PLS_INTEGER DEFAULT 5000) IS
        CURSOR c_raw IS
            SELECT stg_id,
                   TRIM(raw_year)            AS raw_year,
                   TRIM(raw_month)           AS raw_month,
                   TRIM(raw_center)          AS raw_center,
                   INITCAP(TRIM(raw_gender)) AS raw_gender,
                   TRIM(raw_age)             AS raw_age,
                   TRIM(raw_conducted)       AS raw_conducted,
                   TRIM(raw_passed)          AS raw_passed
            FROM stg_gov_driving_raw
            WHERE loaded_flag = 'N';

        TYPE t_raw_tab IS TABLE OF c_raw%ROWTYPE INDEX BY PLS_INTEGER;
        v_raw_batch t_raw_tab;

        TYPE t_clean_tab IS TABLE OF hist_gov_driving_tests%ROWTYPE INDEX BY PLS_INTEGER;
        v_clean_batch t_clean_tab;

        TYPE t_rej_tab IS TABLE OF rejected_rows%ROWTYPE INDEX BY PLS_INTEGER;
        v_rej_batch t_rej_tab;

        TYPE t_id_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
        v_processed_ids t_id_tab;

        v_clean_idx PLS_INTEGER;
        v_rej_idx   PLS_INTEGER;
        v_year      NUMBER;
        v_month     NUMBER;
        v_age       NUMBER;
        v_cond      NUMBER;
        v_pass      NUMBER;
        v_reason    VARCHAR2(200);
        v_tot_clean NUMBER := 0;
        v_tot_rej   NUMBER := 0;
    BEGIN
        OPEN c_raw;
        LOOP
            FETCH c_raw BULK COLLECT INTO v_raw_batch LIMIT p_batch_size;
            EXIT WHEN v_raw_batch.COUNT = 0;

            v_clean_batch.DELETE;
            v_rej_batch.DELETE;
            v_processed_ids.DELETE;
            v_clean_idx := 0;
            v_rej_idx   := 0;

            FOR i IN 1 .. v_raw_batch.COUNT LOOP
                v_processed_ids(i) := v_raw_batch(i).stg_id;
                v_reason := NULL;

                -- Validate numeric conversions safely
                BEGIN
                    v_year  := TO_NUMBER(v_raw_batch(i).raw_year);
                    v_month := TO_NUMBER(v_raw_batch(i).raw_month);
                    v_age   := TO_NUMBER(v_raw_batch(i).raw_age);
                    v_cond  := TO_NUMBER(v_raw_batch(i).raw_conducted);
                    v_pass  := TO_NUMBER(v_raw_batch(i).raw_passed);
                EXCEPTION
                    WHEN VALUE_ERROR THEN
                        v_reason := 'NON_NUMERIC_FIELD: Year, month, age, or test counts contain text';
                END;

                -- Domain & business data quality checks
                IF v_reason IS NULL THEN
                    IF v_raw_batch(i).raw_center IS NULL THEN
                        v_reason := 'MISSING_TEST_CENTER: Test center name is null';
                    ELSIF v_raw_batch(i).raw_gender NOT IN ('Male', 'Female') OR v_raw_batch(i).raw_gender IS NULL THEN
                        v_reason := 'INVALID_GENDER: Must be Male or Female (found: ' || NVL(v_raw_batch(i).raw_gender, 'NULL') || ')';
                    ELSIF v_age IS NULL OR v_age < 17 OR v_age > 95 THEN
                        v_reason := 'INVALID_CANDIDATE_AGE: Age must be between 17 and 95 (found: ' || NVL(TO_CHAR(v_age), 'NULL') || ')';
                    ELSIF v_year IS NULL OR v_year < 2007 OR v_year > 2026 OR v_month NOT BETWEEN 1 AND 12 THEN
                        v_reason := 'INVALID_PERIOD: Year/Month out of valid DVSA range';
                    ELSIF v_cond IS NULL OR v_cond <= 0 THEN
                        v_reason := 'INVALID_CONDUCTED_COUNT: Tests conducted must be > 0';
                    ELSIF v_pass IS NULL OR v_pass < 0 OR v_pass > v_cond THEN
                        v_reason := 'LOGICAL_MISMATCH: Tests passed (' || NVL(TO_CHAR(v_pass), 'NULL') || ') exceeds conducted (' || NVL(TO_CHAR(v_cond), 'NULL') || ')';
                    END IF;
                END IF;

                IF v_reason IS NULL THEN
                    v_clean_idx := v_clean_idx + 1;
                    v_clean_batch(v_clean_idx).test_year       := v_year;
                    v_clean_batch(v_clean_idx).test_month      := v_month;
                    v_clean_batch(v_clean_idx).test_center     := v_raw_batch(i).raw_center;
                    v_clean_batch(v_clean_idx).gender          := v_raw_batch(i).raw_gender;
                    v_clean_batch(v_clean_idx).candidate_age   := v_age;
                    v_clean_batch(v_clean_idx).age_group       := derive_age_group(v_age);
                    v_clean_batch(v_clean_idx).tests_conducted := v_cond;
                    v_clean_batch(v_clean_idx).tests_passed    := v_pass;
                    v_clean_batch(v_clean_idx).pass_rate_pct   := ROUND((v_pass / v_cond) * 100, 2);
                ELSE
                    v_rej_idx := v_rej_idx + 1;
                    v_rej_batch(v_rej_idx).source_table     := 'STG_GOV_DRIVING_RAW';
                    v_rej_batch(v_rej_idx).source_row_id    := v_raw_batch(i).stg_id;
                    v_rej_batch(v_rej_idx).raw_payload      := SUBSTR(
                        v_raw_batch(i).raw_year || '|' || v_raw_batch(i).raw_month || '|' ||
                        v_raw_batch(i).raw_center || '|' || v_raw_batch(i).raw_gender || '|' ||
                        v_raw_batch(i).raw_age || '|' || v_raw_batch(i).raw_conducted || '|' ||
                        v_raw_batch(i).raw_passed, 1, 500);
                    v_rej_batch(v_rej_idx).rejection_reason := v_reason;
                    v_rej_batch(v_rej_idx).rejected_at      := SYSTIMESTAMP;
                END IF;
            END LOOP;

            -- Bulk insert clean records into HIST_GOV_DRIVING_TESTS
            IF v_clean_batch.COUNT > 0 THEN
                FORALL j IN 1 .. v_clean_batch.COUNT
                    INSERT INTO hist_gov_driving_tests (
                        test_year, test_month, test_center, gender,
                        candidate_age, age_group, tests_conducted, tests_passed, pass_rate_pct
                    ) VALUES (
                        v_clean_batch(j).test_year, v_clean_batch(j).test_month,
                        v_clean_batch(j).test_center, v_clean_batch(j).gender,
                        v_clean_batch(j).candidate_age, v_clean_batch(j).age_group,
                        v_clean_batch(j).tests_conducted, v_clean_batch(j).tests_passed,
                        v_clean_batch(j).pass_rate_pct
                    );
                v_tot_clean := v_tot_clean + v_clean_batch.COUNT;
            END IF;

            -- Bulk insert dirty records into REJECTED_ROWS quarantine table
            IF v_rej_batch.COUNT > 0 THEN
                FORALL k IN 1 .. v_rej_batch.COUNT
                    INSERT INTO rejected_rows (
                        source_table, source_row_id, raw_payload, rejection_reason, rejected_at
                    ) VALUES (
                        v_rej_batch(k).source_table, v_rej_batch(k).source_row_id,
                        v_rej_batch(k).raw_payload, v_rej_batch(k).rejection_reason,
                        v_rej_batch(k).rejected_at
                    );
                v_tot_rej := v_tot_rej + v_rej_batch.COUNT;
            END IF;

            -- Mark processed staging rows so re-runs are idempotent
            FORALL m IN 1 .. v_processed_ids.COUNT
                UPDATE stg_gov_driving_raw
                SET loaded_flag = 'Y'
                WHERE stg_id = v_processed_ids(m);

            COMMIT;
        END LOOP;
        CLOSE c_raw;

        DBMS_OUTPUT.PUT_LINE('====================================================');
        DBMS_OUTPUT.PUT_LINE('DVSA ETL COMPLETE: Clean Loaded = ' || v_tot_clean || ' | Quarantined = ' || v_tot_rej);
        DBMS_OUTPUT.PUT_LINE('====================================================');
    END load_and_clean_dvsa_data;

    PROCEDURE print_etl_summary IS
        v_stg_total  NUMBER;
        v_hist_total NUMBER;
        v_rej_total  NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_stg_total  FROM stg_gov_driving_raw;
        SELECT COUNT(*) INTO v_hist_total FROM hist_gov_driving_tests;
        SELECT COUNT(*) INTO v_rej_total  FROM rejected_rows;

        DBMS_OUTPUT.PUT_LINE('--- DSMS DVSA ETL AUDIT SUMMARY ---');
        DBMS_OUTPUT.PUT_LINE('Total Staged Rows     : ' || v_stg_total);
        DBMS_OUTPUT.PUT_LINE('Clean Loaded Rows     : ' || v_hist_total);
        DBMS_OUTPUT.PUT_LINE('Quarantined Bad Rows  : ' || v_rej_total);
    END print_etl_summary;

END pkg_etl;
/

-- Verify objects compiled without errors
SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('STG_GOV_DRIVING_RAW', 'REJECTED_ROWS', 'PKG_ETL')
ORDER BY object_name, object_type;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_type IN ('TRIGGER', 'PACKAGE', 'PACKAGE BODY')
ORDER BY object_type, object_name;

SELECT alert_id, enrollment_id, alert_type, severity, message
FROM alerts
FETCH FIRST 8 ROWS ONLY;
-- ============================================================================
-- FILE: 02_etl_loader.sql
-- PROJECT: Verified Property and Broker Registry (INSY 8311)
-- AUTHOR: Ineza Ange Promise (ID: 29803)
-- PURPOSE: Clean, validate, and normalize STG_SALES into LOCATIONS,
--          PROPERTIES, and SALES_HISTORY while logging bad rows to REJECTED_ROWS
-- ============================================================================

CREATE OR REPLACE PACKAGE pkg_land_registry_etl AS
    PROCEDURE run_etl;
END pkg_land_registry_etl;
/

CREATE OR REPLACE PACKAGE BODY pkg_land_registry_etl AS

    PROCEDURE log_rejection(
        p_stg_id      IN NUMBER,
        p_raw_tx_id   IN VARCHAR2,
        p_raw_payload IN VARCHAR2,
        p_reason      IN VARCHAR2
    ) IS
    BEGIN
        INSERT INTO REJECTED_ROWS (stg_id, raw_tx_id, raw_payload, reject_reason)
        VALUES (p_stg_id, p_raw_tx_id, SUBSTR(p_raw_payload, 1, 1000), p_reason);
    END log_rejection;

    PROCEDURE run_etl IS
        v_price         NUMBER(14, 2);
        v_sale_date     DATE;
        v_postcode      VARCHAR2(15);
        v_type_code     CHAR(1);
        v_tenure        CHAR(1);
        v_new_build     CHAR(1);
        v_paon          VARCHAR2(80);
        v_saon          VARCHAR2(80);
        v_street        VARCHAR2(120);
        v_town          VARCHAR2(80);
        v_district      VARCHAR2(80);
        v_county        VARCHAR2(80);
        v_ppd_cat       CHAR(1);
        v_tx_guid       VARCHAR2(60);
        v_uprn_code     VARCHAR2(60);
        v_location_id   NUMBER;
        v_property_id   NUMBER;
        v_dup_count     NUMBER;
        v_payload       VARCHAR2(1000);
        v_loaded_cnt    NUMBER := 0;
        v_rejected_cnt  NUMBER := 0;

        CURSOR c_staging IS
            SELECT *
              FROM STG_SALES
             WHERE NVL(processed_flag, 'N') = 'N'
             ORDER BY stg_id;
    BEGIN
        FOR r IN c_staging LOOP
            v_payload := r.raw_tx_id || '|' || r.raw_price || '|' ||
                         r.raw_transfer_dt || '|' || r.raw_postcode || '|' ||
                         r.raw_prop_type || '|' || r.raw_paon || '|' || r.raw_street;

            -- 1. Validate Transaction ID & Check Duplicates
            v_tx_guid := TRIM(BOTH '"' FROM TRIM(r.raw_tx_id));
            IF v_tx_guid IS NULL THEN
                log_rejection(r.stg_id, r.raw_tx_id, v_payload, 'MISSING_TX_ID: Transaction GUID is null');
                UPDATE STG_SALES SET processed_flag = 'E' WHERE stg_id = r.stg_id;
                v_rejected_cnt := v_rejected_cnt + 1;
                CONTINUE;
            END IF;

            SELECT COUNT(*) INTO v_dup_count
              FROM SALES_HISTORY
             WHERE transaction_guid = v_tx_guid;

            IF v_dup_count > 0 THEN
                log_rejection(r.stg_id, v_tx_guid, v_payload, 'DUPLICATE_TX_ID: Transaction already exists in SALES_HISTORY');
                UPDATE STG_SALES SET processed_flag = 'E' WHERE stg_id = r.stg_id;
                v_rejected_cnt := v_rejected_cnt + 1;
                CONTINUE;
            END IF;

            -- 2. Validate Postcode (Required for LOCATIONS normalization)
            v_postcode := UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_postcode)));
            IF v_postcode IS NULL THEN
                log_rejection(r.stg_id, v_tx_guid, v_payload, 'MISSING_POSTCODE: Postcode is required');
                UPDATE STG_SALES SET processed_flag = 'E' WHERE stg_id = r.stg_id;
                v_rejected_cnt := v_rejected_cnt + 1;
                CONTINUE;
            END IF;

            -- 3. Validate Sale Price (> 0)
            BEGIN
                v_price := TO_NUMBER(TRIM(BOTH '"' FROM TRIM(r.raw_price)));
                IF v_price IS NULL OR v_price <= 0 THEN
                    RAISE VALUE_ERROR;
                END IF;
            EXCEPTION
                WHEN OTHERS THEN
                    log_rejection(r.stg_id, v_tx_guid, v_payload, 'INVALID_PRICE: Must be a positive number (' || r.raw_price || ')');
                    UPDATE STG_SALES SET processed_flag = 'E' WHERE stg_id = r.stg_id;
                    v_rejected_cnt := v_rejected_cnt + 1;
                    CONTINUE;
            END;

            -- 4. Validate Transfer Date (YYYY-MM-DD HH24:MI or YYYY-MM-DD)
            BEGIN
                v_sale_date := TO_DATE(SUBSTR(TRIM(BOTH '"' FROM TRIM(r.raw_transfer_dt)), 1, 10), 'YYYY-MM-DD');
            EXCEPTION
                WHEN OTHERS THEN
                    log_rejection(r.stg_id, v_tx_guid, v_payload, 'INVALID_DATE: Unparseable transfer date (' || r.raw_transfer_dt || ')');
                    UPDATE STG_SALES SET processed_flag = 'E' WHERE stg_id = r.stg_id;
                    v_rejected_cnt := v_rejected_cnt + 1;
                    CONTINUE;
            END;

            -- 5. Validate Property Type Code (D, S, T, F, O)
            v_type_code := UPPER(SUBSTR(TRIM(BOTH '"' FROM TRIM(r.raw_prop_type)), 1, 1));
            IF v_type_code NOT IN ('D', 'S', 'T', 'F', 'O') OR v_type_code IS NULL THEN
                log_rejection(r.stg_id, v_tx_guid, v_payload, 'INVALID_PROP_TYPE: Code must be D/S/T/F/O (' || r.raw_prop_type || ')');
                UPDATE STG_SALES SET processed_flag = 'E' WHERE stg_id = r.stg_id;
                v_rejected_cnt := v_rejected_cnt + 1;
                CONTINUE;
            END IF;

            -- Clean remaining attributes with safe defaults
            v_tenure    := CASE WHEN UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_duration))) = 'L' THEN 'L' ELSE 'F' END;
            v_new_build := CASE WHEN UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_old_new))) = 'Y' THEN 'Y' ELSE 'N' END;
            v_ppd_cat   := NVL(UPPER(SUBSTR(TRIM(BOTH '"' FROM TRIM(r.raw_ppd_cat)), 1, 1)), 'A');
            v_paon      := NVL(UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_paon))), 'UNKNOWN');
            v_saon      := UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_saon)));
            v_street    := UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_street)));
            v_town      := NVL(UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_town))), 'UNKNOWN');
            v_district  := NVL(UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_district))), v_town);
            v_county    := NVL(UPPER(TRIM(BOTH '"' FROM TRIM(r.raw_county))), 'WEST MIDLANDS');

            -- 6. Upsert LOCATIONS by unique postcode
            BEGIN
                SELECT location_id INTO v_location_id
                  FROM LOCATIONS
                 WHERE postcode = v_postcode;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    INSERT INTO LOCATIONS (postcode, town, district, county)
                    VALUES (v_postcode, v_town, v_district, v_county)
                    RETURNING location_id INTO v_location_id;
            END;

            -- 7. Upsert PROPERTIES using normalized UPRN composite key
            v_uprn_code := SUBSTR(v_postcode || '|' || v_paon || '|' || NVL(v_saon, '-'), 1, 60);
            BEGIN
                SELECT property_id INTO v_property_id
                  FROM PROPERTIES
                 WHERE uprn_code = v_uprn_code;
            EXCEPTION
                WHEN NO_DATA_FOUND THEN
                    INSERT INTO PROPERTIES (
                        uprn_code, location_id, type_code, paon, saon, street, tenure_type, is_new_build
                    ) VALUES (
                        v_uprn_code, v_location_id, v_type_code, v_paon, v_saon, v_street, v_tenure, v_new_build
                    )
                    RETURNING property_id INTO v_property_id;
            END;

            -- 8. Insert clean sale into SALES_HISTORY
            INSERT INTO SALES_HISTORY (
                transaction_guid, property_id, sale_price, sale_date, ppd_category
            ) VALUES (
                v_tx_guid, v_property_id, v_price, v_sale_date, v_ppd_cat
            );

            UPDATE STG_SALES SET processed_flag = 'Y' WHERE stg_id = r.stg_id;
            v_loaded_cnt := v_loaded_cnt + 1;
        END LOOP;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('ETL Complete -> Loaded: ' || v_loaded_cnt || ' | Rejected: ' || v_rejected_cnt);
    END run_etl;

END pkg_land_registry_etl;
/

-- Execute the ETL pipeline
SET SERVEROUTPUT ON;
BEGIN
    pkg_land_registry_etl.run_etl;
END;
/

-- Verification Queries (Capture screenshots for your documentation)
SELECT 'STG_SALES' AS table_name, COUNT(*) AS row_count FROM STG_SALES
UNION ALL
SELECT 'LOCATIONS', COUNT(*) FROM LOCATIONS
UNION ALL
SELECT 'PROPERTIES', COUNT(*) FROM PROPERTIES
UNION ALL
SELECT 'SALES_HISTORY', COUNT(*) FROM SALES_HISTORY
UNION ALL
SELECT 'REJECTED_ROWS', COUNT(*) FROM REJECTED_ROWS;

SELECT reject_id, raw_tx_id, reject_reason
  FROM REJECTED_ROWS
 ORDER BY reject_id;
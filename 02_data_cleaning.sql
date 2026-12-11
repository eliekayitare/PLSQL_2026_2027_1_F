-- ============================================================
-- Rwanda Pharmacy Stock & Reservation System
-- Data Cleaning and Loading Script
-- ============================================================

SET SERVEROUTPUT ON;

DECLARE
    v_district_id   NUMBER;
    v_lat           NUMBER;
    v_lng           NUMBER;
    v_loaded_count  NUMBER := 0;
    v_rejected_count NUMBER := 0;
    v_reject_reason VARCHAR2(300);
    v_safe_name     VARCHAR2(300);
    v_safe_sector   VARCHAR2(300);
BEGIN
    -- Clear old rejects
    DELETE FROM rejected_rows WHERE source_table = 'STAGING_PHARMACIES';
    
    -- Loop through every single row imported from the CSV
    FOR rec IN (SELECT * FROM staging_pharmacies) LOOP
        v_reject_reason := NULL; 
        
        -- Clean up the raw data first to prevent NULL errors
        v_safe_name := NVL(TRIM(rec.raw_name), 'UNKNOWN');
        v_safe_sector := NVL(TRIM(rec.raw_sector), 'UNKNOWN');
        
        BEGIN
            -- RULE 1: Only keep Pharmacies (based on name, as CSV sector mapping failed)
            IF LOWER(v_safe_name) NOT LIKE '%pharm%' THEN
                v_reject_reason := 'Not a pharmacy by name: ' || v_safe_name;
                RAISE_APPLICATION_ERROR(-20000, v_reject_reason);
            END IF;

            -- RULE 2: Name cannot be empty
            IF v_safe_name = 'UNKNOWN' OR v_safe_name = '' THEN
                v_reject_reason := 'Missing pharmacy name';
                RAISE_APPLICATION_ERROR(-20001, v_reject_reason);
            END IF;

            -- RULE 3: Valid Coordinates
            BEGIN
                v_lat := TO_NUMBER(TRIM(rec.raw_latitude));
                v_lng := TO_NUMBER(TRIM(rec.raw_longitude));
            EXCEPTION
                WHEN VALUE_ERROR THEN
                    v_reject_reason := 'Invalid coordinate format';
                    RAISE_APPLICATION_ERROR(-20003, v_reject_reason);
            END;

            -- Set default district (Gasabo)
            v_district_id := 2; 

            -- INSERT into main table
            INSERT INTO pharmacies (name, district_id, sector, latitude, longitude) 
            VALUES (v_safe_name, v_district_id, 'Pharmacy', v_lat, v_lng);
            
            v_loaded_count := v_loaded_count + 1;

        EXCEPTION
            WHEN OTHERS THEN
                -- Catch bad data and put it in rejected_rows safely
                IF v_reject_reason IS NULL THEN
                    v_reject_reason := 'Unknown validation error';
                END IF;
                INSERT INTO rejected_rows (source_table, raw_data, rejection_reason)
                VALUES ('STAGING_PHARMACIES', SUBSTR(v_safe_name || ' | ' || v_safe_sector, 1, 900), v_reject_reason);
                v_rejected_count := v_rejected_count + 1;
        END;
    END LOOP;

    COMMIT;
    
    -- Print Report
    DBMS_OUTPUT.PUT_LINE('====================================');
    DBMS_OUTPUT.PUT_LINE('   REAL DATA LOADING REPORT');
    DBMS_OUTPUT.PUT_LINE('====================================');
    DBMS_OUTPUT.PUT_LINE('Successfully loaded Pharmacies: ' || v_loaded_count);
    DBMS_OUTPUT.PUT_LINE('Rejected rows: ' || v_rejected_count);
    DBMS_OUTPUT.PUT_LINE('====================================');
END;
/
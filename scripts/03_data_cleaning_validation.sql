
-- ============================================================
-- PROJECT: RWANDA COMMERCIAL ESTABLISHMENT FIRE SAFETY SYSTEM
-- SCRIPT: 03_DATA_CLEANING_VALIDATION.SQL
-- PURPOSE: Validate the cleaned census data.
-- ORIGINAL TABLE: ESTABLISHMENTS
-- CLEANED TABLE: ESTABLISHMENTS_CLEAN
-- THIS SCRIPT IS READ-ONLY.
-- ============================================================

SET SERVEROUTPUT ON;
SET FEEDBACK ON;

PROMPT ==========================================
PROMPT PART 1: RECORD PRESERVATION
PROMPT ==========================================

DECLARE
    v_original       NUMBER;
    v_cleaned        NUMBER;
    v_missing        NUMBER;
    v_extra          NUMBER;
    v_duplicate      NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_original
    FROM ESTABLISHMENTS;

    SELECT COUNT(*) INTO v_cleaned
    FROM ESTABLISHMENTS_CLEAN;

    SELECT COUNT(*) INTO v_missing
    FROM ESTABLISHMENTS o
    WHERE NOT EXISTS (
        SELECT 1
        FROM ESTABLISHMENTS_CLEAN c
        WHERE c.SOURCE_RECORD_ID = o.SOURCE_RECORD_ID
    );

    SELECT COUNT(*) INTO v_extra
    FROM ESTABLISHMENTS_CLEAN c
    WHERE NOT EXISTS (
        SELECT 1
        FROM ESTABLISHMENTS o
        WHERE o.SOURCE_RECORD_ID = c.SOURCE_RECORD_ID
    );

    SELECT COUNT(*) INTO v_duplicate
    FROM (
        SELECT SOURCE_RECORD_ID
        FROM ESTABLISHMENTS_CLEAN
        GROUP BY SOURCE_RECORD_ID
        HAVING COUNT(*) > 1
    );

    DBMS_OUTPUT.PUT_LINE('Original records: ' || v_original);
    DBMS_OUTPUT.PUT_LINE('Cleaned records: ' || v_cleaned);
    DBMS_OUTPUT.PUT_LINE('Original records missing from cleaned table: ' || v_missing);
    DBMS_OUTPUT.PUT_LINE('Unexpected records in cleaned table: ' || v_extra);
    DBMS_OUTPUT.PUT_LINE('Duplicate source ID groups: ' || v_duplicate);
END;
/

PROMPT ==========================================
PROMPT PART 2: VALUE-BY-VALUE TRANSFORMATION CHECK
PROMPT ==========================================

DECLARE
    v_original_only NUMBER;
    v_cleaned_only  NUMBER;
BEGIN
    -- Check whether every cleaned row matches the
    -- expected standardized version of the original row.

    SELECT COUNT(*)
    INTO v_original_only
    FROM (
        SELECT
            ESTABLISHMENT_ID,
            SOURCE_RECORD_ID,
            NULLIF(REGEXP_REPLACE(TRIM(PROVINCE_CODE), '\.0$', ''), '') PROVINCE_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(DISTRICT_CODE), '\.0$', ''), '') DISTRICT_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(VILLAGE_TYPE_CODE), '\.0$', ''), '') VILLAGE_TYPE_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(WORKING_PLACE_CODE), '\.0$', ''), '') WORKING_PLACE_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(WORKING_STATUS_CODE), '\.0$', ''), '') WORKING_STATUS_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(MANAGER_SEX_CODE), '\.0$', ''), '') MANAGER_SEX_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(MANAGER_AGE), '\.0$', ''), '') MANAGER_AGE,
            NULLIF(REGEXP_REPLACE(TRIM(START_MONTH), '\.0$', ''), '') START_MONTH,
            NULLIF(REGEXP_REPLACE(TRIM(START_YEAR), '\.0$', ''), '') START_YEAR,
            NULLIF(REGEXP_REPLACE(TRIM(ECONOMIC_ACTIVITY_CODE), '\.0$', ''), '') ECONOMIC_ACTIVITY_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(INSTITUTIONAL_SECTOR_CODE), '\.0$', ''), '') INSTITUTIONAL_SECTOR_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(LEGAL_STATUS_CODE), '\.0$', ''), '') LEGAL_STATUS_CODE,
            NULLIF(REGEXP_REPLACE(TRIM(ESTABLISHMENT_TYPE_CODE), '\.0$', ''), '') ESTABLISHMENT_TYPE_CODE
        FROM ESTABLISHMENTS

        MINUS

        SELECT
            ESTABLISHMENT_ID,
            SOURCE_RECORD_ID,
            PROVINCE_CODE,
            DISTRICT_CODE,
            VILLAGE_TYPE_CODE,
            WORKING_PLACE_CODE,
            WORKING_STATUS_CODE,
            MANAGER_SEX_CODE,
            MANAGER_AGE,
            START_MONTH,
            START_YEAR,
            ECONOMIC_ACTIVITY_CODE,
            INSTITUTIONAL_SECTOR_CODE,
            LEGAL_STATUS_CODE,
            ESTABLISHMENT_TYPE_CODE
        FROM ESTABLISHMENTS_CLEAN
    );

    -- Check for unexpected values in the cleaned table.

    SELECT COUNT(*)
    INTO v_cleaned_only
    FROM (
        SELECT
            ESTABLISHMENT_ID,
            SOURCE_RECORD_ID,
            PROVINCE_CODE,
            DISTRICT_CODE,
            VILLAGE_TYPE_CODE,
            WORKING_PLACE_CODE,
            WORKING_STATUS_CODE,
            MANAGER_SEX_CODE,
            MANAGER_AGE,
            START_MONTH,
            START_YEAR,
            ECONOMIC_ACTIVITY_CODE,
            INSTITUTIONAL_SECTOR_CODE,
            LEGAL_STATUS_CODE,
            ESTABLISHMENT_TYPE_CODE
        FROM ESTABLISHMENTS_CLEAN

        MINUS

        SELECT
            ESTABLISHMENT_ID,
            SOURCE_RECORD_ID,
            NULLIF(REGEXP_REPLACE(TRIM(PROVINCE_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(DISTRICT_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(VILLAGE_TYPE_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(WORKING_PLACE_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(WORKING_STATUS_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(MANAGER_SEX_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(MANAGER_AGE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(START_MONTH), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(START_YEAR), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(ECONOMIC_ACTIVITY_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(INSTITUTIONAL_SECTOR_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(LEGAL_STATUS_CODE), '\.0$', ''), ''),
            NULLIF(REGEXP_REPLACE(TRIM(ESTABLISHMENT_TYPE_CODE), '\.0$', ''), '')
        FROM ESTABLISHMENTS
    );

    DBMS_OUTPUT.PUT_LINE(
        'Expected standardized rows missing from cleaned table: ' ||
        v_original_only
    );

    DBMS_OUTPUT.PUT_LINE(
        'Unexpected cleaned rows: ' || v_cleaned_only
    );
END;
/

PROMPT ==========================================
PROMPT PART 3: CHECK REMAINING FORMATTING
PROMPT ==========================================

DECLARE
    v_unstandardized NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_unstandardized
    FROM ESTABLISHMENTS_CLEAN
    WHERE
        REGEXP_LIKE(PROVINCE_CODE, '\.0$')
        OR REGEXP_LIKE(DISTRICT_CODE, '\.0$')
        OR REGEXP_LIKE(VILLAGE_TYPE_CODE, '\.0$')
        OR REGEXP_LIKE(WORKING_PLACE_CODE, '\.0$')
        OR REGEXP_LIKE(WORKING_STATUS_CODE, '\.0$')
        OR REGEXP_LIKE(MANAGER_SEX_CODE, '\.0$')
        OR REGEXP_LIKE(MANAGER_AGE, '\.0$')
        OR REGEXP_LIKE(START_MONTH, '\.0$')
        OR REGEXP_LIKE(START_YEAR, '\.0$')
        OR REGEXP_LIKE(ECONOMIC_ACTIVITY_CODE, '\.0$')
        OR REGEXP_LIKE(INSTITUTIONAL_SECTOR_CODE, '\.0$')
        OR REGEXP_LIKE(LEGAL_STATUS_CODE, '\.0$')
        OR REGEXP_LIKE(ESTABLISHMENT_TYPE_CODE, '\.0$');

    DBMS_OUTPUT.PUT_LINE(
        'Rows still containing a .0 suffix: ' || v_unstandardized
    );
END;
/

PROMPT ==========================================
PROMPT PART 4: INVESTIGATE MISSING START DATES
PROMPT ==========================================

SELECT
    CASE
        WHEN START_MONTH IS NULL AND START_YEAR = '9999'
            THEN 'MONTH MISSING AND YEAR 9999'
        WHEN START_MONTH IS NULL AND START_YEAR <> '9999'
            THEN 'MONTH MISSING, OTHER YEAR'
        WHEN START_MONTH IS NOT NULL AND START_YEAR = '9999'
            THEN 'MONTH PRESENT, YEAR 9999'
        ELSE 'MONTH AND YEAR PRESENT'
    END AS DATE_DATA_STATUS,
    COUNT(*) AS RECORD_COUNT
FROM ESTABLISHMENTS_CLEAN
GROUP BY
    CASE
        WHEN START_MONTH IS NULL AND START_YEAR = '9999'
            THEN 'MONTH MISSING AND YEAR 9999'
        WHEN START_MONTH IS NULL AND START_YEAR <> '9999'
            THEN 'MONTH MISSING, OTHER YEAR'
        WHEN START_MONTH IS NOT NULL AND START_YEAR = '9999'
            THEN 'MONTH PRESENT, YEAR 9999'
        ELSE 'MONTH AND YEAR PRESENT'
    END
ORDER BY DATE_DATA_STATUS;

PROMPT ==========================================
PROMPT PART 5: CONFIRM SPECIAL CODES PRESERVED
PROMPT ==========================================

SELECT
    'MANAGER AGE CODE 9' AS CHECKED_VALUE,
    COUNT(*) AS RECORD_COUNT
FROM ESTABLISHMENTS_CLEAN
WHERE MANAGER_AGE = '9'

UNION ALL

SELECT
    'MANAGER SEX CODE 9',
    COUNT(*)
FROM ESTABLISHMENTS_CLEAN
WHERE MANAGER_SEX_CODE = '9'

UNION ALL

SELECT
    'ECONOMIC ACTIVITY CODE 99',
    COUNT(*)
FROM ESTABLISHMENTS_CLEAN
WHERE ECONOMIC_ACTIVITY_CODE = '99'

UNION ALL

SELECT
    'LEGAL STATUS CODE 9',
    COUNT(*)
FROM ESTABLISHMENTS_CLEAN
WHERE LEGAL_STATUS_CODE = '9'

UNION ALL

SELECT
    'START YEAR CODE 9999',
    COUNT(*)
FROM ESTABLISHMENTS_CLEAN
WHERE START_YEAR = '9999';

PROMPT ==========================================
PROMPT PART 6: FINAL VALIDATION SUMMARY
PROMPT ==========================================

DECLARE
    v_original NUMBER;
    v_cleaned NUMBER;
    v_missing NUMBER;
    v_duplicates NUMBER;
    v_unstandardized NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_original
    FROM ESTABLISHMENTS;

    SELECT COUNT(*) INTO v_cleaned
    FROM ESTABLISHMENTS_CLEAN;

    SELECT COUNT(*) INTO v_missing
    FROM ESTABLISHMENTS o
    WHERE NOT EXISTS (
        SELECT 1
        FROM ESTABLISHMENTS_CLEAN c
        WHERE c.SOURCE_RECORD_ID = o.SOURCE_RECORD_ID
    );

    SELECT COUNT(*) INTO v_duplicates
    FROM (
        SELECT SOURCE_RECORD_ID
        FROM ESTABLISHMENTS_CLEAN
        GROUP BY SOURCE_RECORD_ID
        HAVING COUNT(*) > 1
    );

    SELECT COUNT(*) INTO v_unstandardized
    FROM ESTABLISHMENTS_CLEAN
    WHERE
        REGEXP_LIKE(PROVINCE_CODE, '\.0$')
        OR REGEXP_LIKE(DISTRICT_CODE, '\.0$')
        OR REGEXP_LIKE(VILLAGE_TYPE_CODE, '\.0$')
        OR REGEXP_LIKE(WORKING_PLACE_CODE, '\.0$')
        OR REGEXP_LIKE(WORKING_STATUS_CODE, '\.0$')
        OR REGEXP_LIKE(MANAGER_SEX_CODE, '\.0$')
        OR REGEXP_LIKE(MANAGER_AGE, '\.0$')
        OR REGEXP_LIKE(START_MONTH, '\.0$')
        OR REGEXP_LIKE(START_YEAR, '\.0$')
        OR REGEXP_LIKE(ECONOMIC_ACTIVITY_CODE, '\.0$')
        OR REGEXP_LIKE(INSTITUTIONAL_SECTOR_CODE, '\.0$')
        OR REGEXP_LIKE(LEGAL_STATUS_CODE, '\.0$')
        OR REGEXP_LIKE(ESTABLISHMENT_TYPE_CODE, '\.0$');

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('========== FINAL VALIDATION ==========');
    DBMS_OUTPUT.PUT_LINE('Original records: ' || v_original);
    DBMS_OUTPUT.PUT_LINE('Cleaned records: ' || v_cleaned);
    DBMS_OUTPUT.PUT_LINE('Missing source records: ' || v_missing);
    DBMS_OUTPUT.PUT_LINE('Duplicate source ID groups: ' || v_duplicates);
    DBMS_OUTPUT.PUT_LINE('Rows with .0 suffix remaining: ' || v_unstandardized);

    IF v_original = v_cleaned
       AND v_missing = 0
       AND v_duplicates = 0
       AND v_unstandardized = 0
    THEN
        DBMS_OUTPUT.PUT_LINE('RESULT: CORE VALIDATION CHECKS PASSED.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('RESULT: REVIEW THE VALIDATION RESULTS.');
    END IF;

    DBMS_OUTPUT.PUT_LINE('Original and cleaned tables were not modified.');
    DBMS_OUTPUT.PUT_LINE('======================================');
END;
/

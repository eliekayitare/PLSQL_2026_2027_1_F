
-- ============================================================
-- PROJECT: RWANDA COMMERCIAL ESTABLISHMENT FIRE SAFETY SYSTEM
-- SCRIPT: 02_DATA_CLEANING.SQL
-- PURPOSE: Clean and standardize a copy of census data.
-- ORIGINAL TABLE: ESTABLISHMENTS (NOT MODIFIED)
-- CLEANED TABLE: ESTABLISHMENTS_CLEAN
-- ============================================================

SET SERVEROUTPUT ON;
SET FEEDBACK ON;

PROMPT ==========================================
PROMPT PART 1: PREPARE CLEANED DATA TABLE
PROMPT ==========================================

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*)
    INTO v_count
    FROM USER_TABLES
    WHERE TABLE_NAME = 'ESTABLISHMENTS_CLEAN';

    IF v_count = 0 THEN

        EXECUTE IMMEDIATE q'[
            CREATE TABLE ESTABLISHMENTS_CLEAN AS
            SELECT
                ESTABLISHMENT_ID,
                SOURCE_RECORD_ID,

                NULLIF(REGEXP_REPLACE(TRIM(PROVINCE_CODE), '\.0$', ''), '') AS PROVINCE_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(DISTRICT_CODE), '\.0$', ''), '') AS DISTRICT_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(VILLAGE_TYPE_CODE), '\.0$', ''), '') AS VILLAGE_TYPE_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(WORKING_PLACE_CODE), '\.0$', ''), '') AS WORKING_PLACE_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(WORKING_STATUS_CODE), '\.0$', ''), '') AS WORKING_STATUS_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(MANAGER_SEX_CODE), '\.0$', ''), '') AS MANAGER_SEX_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(MANAGER_AGE), '\.0$', ''), '') AS MANAGER_AGE,
                NULLIF(REGEXP_REPLACE(TRIM(START_MONTH), '\.0$', ''), '') AS START_MONTH,
                NULLIF(REGEXP_REPLACE(TRIM(START_YEAR), '\.0$', ''), '') AS START_YEAR,
                NULLIF(REGEXP_REPLACE(TRIM(ECONOMIC_ACTIVITY_CODE), '\.0$', ''), '') AS ECONOMIC_ACTIVITY_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(INSTITUTIONAL_SECTOR_CODE), '\.0$', ''), '') AS INSTITUTIONAL_SECTOR_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(LEGAL_STATUS_CODE), '\.0$', ''), '') AS LEGAL_STATUS_CODE,
                NULLIF(REGEXP_REPLACE(TRIM(ESTABLISHMENT_TYPE_CODE), '\.0$', ''), '') AS ESTABLISHMENT_TYPE_CODE

            FROM ESTABLISHMENTS
            WHERE 1 = 0
        ]';

        EXECUTE IMMEDIATE '
            ALTER TABLE ESTABLISHMENTS_CLEAN
            ADD CONSTRAINT PK_ESTABLISHMENTS_CLEAN
            PRIMARY KEY (ESTABLISHMENT_ID)';

        EXECUTE IMMEDIATE '
            ALTER TABLE ESTABLISHMENTS_CLEAN
            ADD CONSTRAINT UQ_ESTABLISHMENTS_CLEAN_SRC
            UNIQUE (SOURCE_RECORD_ID)';

        EXECUTE IMMEDIATE '
            ALTER TABLE ESTABLISHMENTS_CLEAN
            ADD CONSTRAINT FK_ESTABLISHMENTS_CLEAN_SRC
            FOREIGN KEY (SOURCE_RECORD_ID)
            REFERENCES ESTABLISHMENTS (SOURCE_RECORD_ID)';

        DBMS_OUTPUT.PUT_LINE('Cleaned data table created with constraints.');

    ELSE
        DBMS_OUTPUT.PUT_LINE('Cleaned data table already exists.');
    END IF;
END;
/

PROMPT ==========================================
PROMPT PART 2: CLEAN AND LOAD DATA
PROMPT ==========================================

DECLARE
    v_inserted NUMBER;
BEGIN
    -- Refresh only the derived cleaning table.
    -- The original ESTABLISHMENTS table is untouched.

    DELETE FROM ESTABLISHMENTS_CLEAN;

    INSERT INTO ESTABLISHMENTS_CLEAN (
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
    )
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

    FROM ESTABLISHMENTS;

    v_inserted := SQL%ROWCOUNT;

    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Rows inserted into cleaned table: ' || v_inserted);
END;
/

PROMPT ==========================================
PROMPT PART 3: BEFORE AND AFTER COMPARISON
PROMPT ==========================================

DECLARE
    v_original NUMBER;
    v_cleaned NUMBER;
    v_changed NUMBER;
    v_missing_month NUMBER;
    v_special_year NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_original
    FROM ESTABLISHMENTS;

    SELECT COUNT(*) INTO v_cleaned
    FROM ESTABLISHMENTS_CLEAN;

    SELECT COUNT(*)
    INTO v_changed
    FROM ESTABLISHMENTS o
    JOIN ESTABLISHMENTS_CLEAN c
      ON o.ESTABLISHMENT_ID = c.ESTABLISHMENT_ID
    WHERE
        NVL(o.PROVINCE_CODE, '~') <> NVL(c.PROVINCE_CODE, '~')
        OR NVL(o.DISTRICT_CODE, '~') <> NVL(c.DISTRICT_CODE, '~')
        OR NVL(o.VILLAGE_TYPE_CODE, '~') <> NVL(c.VILLAGE_TYPE_CODE, '~')
        OR NVL(o.WORKING_PLACE_CODE, '~') <> NVL(c.WORKING_PLACE_CODE, '~')
        OR NVL(o.WORKING_STATUS_CODE, '~') <> NVL(c.WORKING_STATUS_CODE, '~')
        OR NVL(o.MANAGER_SEX_CODE, '~') <> NVL(c.MANAGER_SEX_CODE, '~')
        OR NVL(o.MANAGER_AGE, '~') <> NVL(c.MANAGER_AGE, '~')
        OR NVL(o.START_MONTH, '~') <> NVL(c.START_MONTH, '~')
        OR NVL(o.START_YEAR, '~') <> NVL(c.START_YEAR, '~')
        OR NVL(o.ECONOMIC_ACTIVITY_CODE, '~') <> NVL(c.ECONOMIC_ACTIVITY_CODE, '~')
        OR NVL(o.INSTITUTIONAL_SECTOR_CODE, '~') <> NVL(c.INSTITUTIONAL_SECTOR_CODE, '~')
        OR NVL(o.LEGAL_STATUS_CODE, '~') <> NVL(c.LEGAL_STATUS_CODE, '~')
        OR NVL(o.ESTABLISHMENT_TYPE_CODE, '~') <> NVL(c.ESTABLISHMENT_TYPE_CODE, '~');

    SELECT COUNT(*)
    INTO v_missing_month
    FROM ESTABLISHMENTS_CLEAN
    WHERE START_MONTH IS NULL;

    SELECT COUNT(*)
    INTO v_special_year
    FROM ESTABLISHMENTS_CLEAN
    WHERE START_YEAR = '9999';

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('========== CLEANING REPORT ==========');
    DBMS_OUTPUT.PUT_LINE('Original records: ' || v_original);
    DBMS_OUTPUT.PUT_LINE('Cleaned records: ' || v_cleaned);
    DBMS_OUTPUT.PUT_LINE('Records with standardized values: ' || v_changed);
    DBMS_OUTPUT.PUT_LINE('Missing start month values retained: ' || v_missing_month);
    DBMS_OUTPUT.PUT_LINE('Year code 9999 retained for review: ' || v_special_year);
    DBMS_OUTPUT.PUT_LINE('Records removed: ' || (v_original - v_cleaned));
    DBMS_OUTPUT.PUT_LINE('=====================================');
END;
/

PROMPT ==========================================
PROMPT PART 4: VERIFY DATA AND CONSTRAINTS
PROMPT ==========================================

SELECT
    'ORIGINAL' AS DATASET,
    COUNT(*) AS TOTAL_RECORDS,
    COUNT(DISTINCT SOURCE_RECORD_ID) AS UNIQUE_SOURCE_IDS
FROM ESTABLISHMENTS

UNION ALL

SELECT
    'CLEANED',
    COUNT(*),
    COUNT(DISTINCT SOURCE_RECORD_ID)
FROM ESTABLISHMENTS_CLEAN;

SELECT
    CONSTRAINT_NAME,
    CONSTRAINT_TYPE,
    STATUS,
    VALIDATED
FROM USER_CONSTRAINTS
WHERE TABLE_NAME = 'ESTABLISHMENTS_CLEAN'
ORDER BY CONSTRAINT_TYPE, CONSTRAINT_NAME;

PROMPT ==========================================
PROMPT DATA CLEANING SCRIPT COMPLETED
PROMPT Original ESTABLISHMENTS table preserved.
PROMPT ==========================================

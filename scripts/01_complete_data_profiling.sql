
-- ============================================================
-- PROJECT: Rwanda Commercial Establishment Fire Safety System
-- SCRIPT: 01_complete_data_profiling.sql
-- PURPOSE: Comprehensive profiling of ESTABLISHMENTS
-- DATABASE: Oracle 21c XE
-- EXECUTION: Run Script (F5)
-- NOTE: READ-ONLY. Does not modify or delete any data.
-- ============================================================

SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SET PAGESIZE 100

DECLARE
    TYPE t_columns IS TABLE OF VARCHAR2(30)
        INDEX BY PLS_INTEGER;

    v_columns t_columns;

    v_total           NUMBER;
    v_non_null        NUMBER;
    v_missing         NUMBER;
    v_distinct        NUMBER;
    v_invalid         NUMBER;
    v_minimum         VARCHAR2(4000);
    v_maximum         VARCHAR2(4000);

    v_establishment_count NUMBER;
    v_unique_ids          NUMBER;
    v_unique_sources      NUMBER;
    v_missing_ids         NUMBER;
    v_orphan_sources      NUMBER;

    v_value VARCHAR2(4000);
    v_count NUMBER;

    v_cursor SYS_REFCURSOR;

BEGIN
    DBMS_OUTPUT.PUT_LINE('======================================================');
    DBMS_OUTPUT.PUT_LINE('  COMPREHENSIVE ESTABLISHMENT DATA PROFILING REPORT');
    DBMS_OUTPUT.PUT_LINE('======================================================');

    -- --------------------------------------------------------
    -- PART 1: OVERALL TABLE AND IDENTIFIER QUALITY
    -- --------------------------------------------------------

    SELECT
        COUNT(*),
        COUNT(DISTINCT establishment_id),
        COUNT(DISTINCT source_record_id),
        SUM(CASE WHEN establishment_id IS NULL THEN 1 ELSE 0 END)
    INTO
        v_establishment_count,
        v_unique_ids,
        v_unique_sources,
        v_missing_ids
    FROM establishments;

    SELECT COUNT(*)
    INTO v_orphan_sources
    FROM establishments e
    LEFT JOIN census_staging s
        ON e.source_record_id = s.source_record_id
    WHERE s.source_record_id IS NULL;

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'PART 1: TABLE INTEGRITY');
    DBMS_OUTPUT.PUT_LINE('----------------------------------------------');

    DBMS_OUTPUT.PUT_LINE('Total establishments: ' ||
        TO_CHAR(v_establishment_count));

    DBMS_OUTPUT.PUT_LINE('Unique establishment IDs: ' ||
        TO_CHAR(v_unique_ids));

    DBMS_OUTPUT.PUT_LINE('Unique source IDs: ' ||
        TO_CHAR(v_unique_sources));

    DBMS_OUTPUT.PUT_LINE('Missing establishment IDs: ' ||
        TO_CHAR(v_missing_ids));

    DBMS_OUTPUT.PUT_LINE('Orphan source records: ' ||
        TO_CHAR(v_orphan_sources));

    -- --------------------------------------------------------
    -- PART 2: PROFILE ALL 13 ESTABLISHMENT ATTRIBUTES
    -- --------------------------------------------------------

    v_columns(1)  := 'PROVINCE_CODE';
    v_columns(2)  := 'DISTRICT_CODE';
    v_columns(3)  := 'VILLAGE_TYPE_CODE';
    v_columns(4)  := 'WORKING_PLACE_CODE';
    v_columns(5)  := 'WORKING_STATUS_CODE';
    v_columns(6)  := 'MANAGER_SEX_CODE';
    v_columns(7)  := 'MANAGER_AGE';
    v_columns(8)  := 'START_MONTH';
    v_columns(9)  := 'START_YEAR';
    v_columns(10) := 'ECONOMIC_ACTIVITY_CODE';
    v_columns(11) := 'INSTITUTIONAL_SECTOR_CODE';
    v_columns(12) := 'LEGAL_STATUS_CODE';
    v_columns(13) := 'ESTABLISHMENT_TYPE_CODE';

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'PART 2: COLUMN QUALITY SUMMARY');
    DBMS_OUTPUT.PUT_LINE(
        'Column | Total | Missing | Distinct | Invalid Numeric'
    );
    DBMS_OUTPUT.PUT_LINE('------------------------------------------------------');

    FOR i IN 1..13 LOOP

        EXECUTE IMMEDIATE
            'SELECT COUNT(*),
                    SUM(CASE WHEN TRIM(' || v_columns(i) ||
                    ') IS NULL THEN 1 ELSE 0 END),
                    COUNT(DISTINCT TRIM(' || v_columns(i) || ')),
                    MIN(TRIM(' || v_columns(i) || ')),
                    MAX(TRIM(' || v_columns(i) || '))
             FROM establishments'
        INTO
            v_total,
            v_missing,
            v_distinct,
            v_minimum,
            v_maximum;

        v_non_null := v_total - v_missing;

        IF v_columns(i) IN
            ('MANAGER_AGE', 'START_MONTH', 'START_YEAR')
        THEN
            EXECUTE IMMEDIATE
                'SELECT COUNT(*)
                 FROM establishments
                 WHERE TRIM(' || v_columns(i) || ') IS NOT NULL
                   AND NOT REGEXP_LIKE(
                       TRIM(' || v_columns(i) || '),
                       ''^[0-9]+([.]0+)?$''
                   )'
            INTO v_invalid;
        ELSE
            v_invalid := -1;
        END IF;

        DBMS_OUTPUT.PUT_LINE(
            RPAD(v_columns(i), 30) ||
            ' Total=' || v_total ||
            ' Missing=' || v_missing ||
            ' Distinct=' || v_distinct ||
            ' InvalidNumeric=' ||
            CASE
                WHEN v_invalid = -1 THEN 'N/A'
                ELSE TO_CHAR(v_invalid)
            END
        );

        DBMS_OUTPUT.PUT_LINE(
            '   Minimum value: ' || NVL(v_minimum, '[NONE]') ||
            ' | Maximum value: ' || NVL(v_maximum, '[NONE]')
        );

    END LOOP;

    -- --------------------------------------------------------
    -- PART 3: DISTRIBUTION OF ALL 13 ATTRIBUTES
    -- --------------------------------------------------------

    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'PART 3: VALUE DISTRIBUTIONS');
    DBMS_OUTPUT.PUT_LINE('======================================================');

    FOR i IN 1..13 LOOP

        DBMS_OUTPUT.PUT_LINE(CHR(10) ||
            'COLUMN: ' || v_columns(i));

        DBMS_OUTPUT.PUT_LINE(
            RPAD('VALUE', 35) || 'RECORD COUNT'
        );

        DBMS_OUTPUT.PUT_LINE('----------------------------------------------');

        OPEN v_cursor FOR
            'SELECT NVL(TRIM(' || v_columns(i) ||
            '), ''[NULL]''), COUNT(*)
             FROM establishments
             GROUP BY TRIM(' || v_columns(i) || ')
             ORDER BY 1';

        LOOP
            FETCH v_cursor INTO v_value, v_count;
            EXIT WHEN v_cursor%NOTFOUND;

            DBMS_OUTPUT.PUT_LINE(
                RPAD(v_value, 35) || TO_CHAR(v_count)
            );
        END LOOP;

        CLOSE v_cursor;

    END LOOP;

    -- --------------------------------------------------------
    -- PART 4: COMPLETION SUMMARY
    -- --------------------------------------------------------

    DBMS_OUTPUT.PUT_LINE(CHR(10) ||
        '======================================================');

    DBMS_OUTPUT.PUT_LINE('PROFILING COMPLETED SUCCESSFULLY');

    DBMS_OUTPUT.PUT_LINE(
        'Records examined: ' || TO_CHAR(v_establishment_count)
    );

    DBMS_OUTPUT.PUT_LINE(
        'Attributes examined: 13'
    );

    DBMS_OUTPUT.PUT_LINE(
        'Database changes made: NONE'
    );

    DBMS_OUTPUT.PUT_LINE(
        '======================================================');

EXCEPTION
    WHEN OTHERS THEN
        IF v_cursor%ISOPEN THEN
            CLOSE v_cursor;
        END IF;

        DBMS_OUTPUT.PUT_LINE('PROFILING ERROR: ' || SQLERRM);
        RAISE;
END;
/

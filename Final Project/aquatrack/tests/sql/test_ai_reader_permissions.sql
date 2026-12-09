SET SERVEROUTPUT ON
/*
 * File:    test_ai_reader_permissions.sql
 * Purpose: Verify least-privilege access for AI_READER: SELECT on v_ai_* views works,
 *          and direct INSERT into AQUATRACK.WATER_POINT fails.
 * Run As:  AI_READER in SQL Developer (F5)
 */
DECLARE
    v_cnt       NUMBER;
    v_blocked   BOOLEAN := FALSE;
BEGIN
    IF USER <> 'AI_READER' THEN
        RAISE_APPLICATION_ERROR(
            -20998,
            'Wrong connection (' || USER || '). Switch SQL Developer connection to AI_READER before running this test.'
        );
    END IF;

    SELECT COUNT(*) INTO v_cnt FROM aquatrack.v_ai_district_summary;
    DBMS_OUTPUT.PUT_LINE('PASS AI_READER SELECT: v_ai_district_summary rows=' || v_cnt);

    BEGIN
        EXECUTE IMMEDIATE
            'INSERT INTO aquatrack.water_point (source_code, district_id, type_id, imported_status_id, latitude, longitude, data_origin) ' ||
            'VALUES (''PERM-CHECK'', 1, 1, 1, -1.5, 30.0, ''APP_SUBMISSION'')';
    EXCEPTION
        WHEN OTHERS THEN
            v_blocked := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS AI_READER INSERT BLOCKED: ' || SQLERRM);
    END;

    IF NOT v_blocked THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL: AI_READER was able to insert into WATER_POINT');
    END IF;
END;
/

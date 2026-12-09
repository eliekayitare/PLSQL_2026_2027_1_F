SET SERVEROUTPUT ON
/*
 * File:    test_br11_wpdx_import_locked.sql
 * Purpose: Test BR11 / TR7 - WPDX_IMPORT rows cannot be modified or deleted outside pkg_load (ORA-20014).
 * Run As:  AQUATRACK in SQL Developer (F5) after data load
 */
DECLARE
    v_wp_id    NUMBER;
    v_admin_id NUMBER;
    v_got_upd  BOOLEAN := FALSE;
    v_got_del  BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br11;
    SELECT u.user_id
      INTO v_admin_id
      FROM app_user u
      JOIN role r ON r.role_id = u.role_id
     WHERE r.role_code = 'ADMIN'
       AND u.is_active = 'Y'
     FETCH FIRST 1 ROW ONLY;
    SELECT point_id
      INTO v_wp_id
      FROM water_point
     WHERE data_origin = 'WPDX_IMPORT'
     FETCH FIRST 1 ROW ONLY;

    BEGIN
        UPDATE water_point SET latitude = -1.500000 WHERE point_id = v_wp_id;
    EXCEPTION
        WHEN pkg_errors.ex_imported_row_locked THEN
            v_got_upd := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR11 (bad update): Caught expected ORA-20014 (' || SQLERRM || ')');
    END;

    BEGIN
        DELETE FROM water_point WHERE point_id = v_wp_id;
    EXCEPTION
        WHEN pkg_errors.ex_imported_row_locked THEN
            v_got_del := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR11 (bad delete): Caught expected ORA-20014 (' || SQLERRM || ')');
    END;

    IF NOT (v_got_upd AND v_got_del) THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR11: WPDX_IMPORT row update/delete was not blocked with ORA-20014');
    END IF;

    -- Allowed path: ADMIN updating reported_status_id (BR9) while imported attributes stay locked
    pkg_points.set_reported_status(v_admin_id, v_wp_id, 'PARTIAL', 'Confirmed workflow reported status update');
    DBMS_OUTPUT.PUT_LINE('PASS BR11 (good workflow): Admin reported_status update succeeded on point_id=' || v_wp_id);
    ROLLBACK TO sp_br11;
END;
/

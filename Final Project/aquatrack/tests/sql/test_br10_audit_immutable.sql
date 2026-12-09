SET SERVEROUTPUT ON
/*
 * File:    test_br10_audit_immutable.sql
 * Purpose: Test BR10 / TR6 - AUDIT_LOG rows cannot be updated or deleted (ORA-20008).
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_admin_id  NUMBER;
    v_dist_id   NUMBER;
    v_type_id   NUMBER;
    v_point_id  NUMBER;
    v_audit_id  NUMBER;
    v_got_upd   BOOLEAN := FALSE;
    v_got_del   BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br10;
    SELECT u.user_id
      INTO v_admin_id
      FROM app_user u
      JOIN role r ON r.role_id = u.role_id
     WHERE r.role_code = 'ADMIN'
       AND u.is_active = 'Y'
     FETCH FIRST 1 ROW ONLY;
    SELECT district_id INTO v_dist_id FROM district WHERE district_name = 'Rulindo';
    SELECT type_id INTO v_type_id FROM water_source_type WHERE type_code = 'BOREHOLE';

    pkg_points.register_point(v_admin_id, v_dist_id, v_type_id, 'BR10 Audit Point', 2022, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id);
    SELECT MAX(audit_id) INTO v_audit_id FROM audit_log WHERE table_name = 'WATER_POINT' AND record_id = v_point_id;

    IF v_audit_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR10: TR5 did not write an AUDIT_LOG row on insert');
    END IF;
    DBMS_OUTPUT.PUT_LINE('PASS BR10/TR5 (good input): Audit row created audit_id=' || v_audit_id);

    BEGIN
        UPDATE audit_log SET new_value = 'tampered' WHERE audit_id = v_audit_id;
    EXCEPTION
        WHEN pkg_errors.ex_audit_immutable THEN
            v_got_upd := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR10 (bad update): Caught expected ORA-20008 (' || SQLERRM || ')');
    END;

    BEGIN
        DELETE FROM audit_log WHERE audit_id = v_audit_id;
    EXCEPTION
        WHEN pkg_errors.ex_audit_immutable THEN
            v_got_del := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR10 (bad delete): Caught expected ORA-20008 (' || SQLERRM || ')');
    END;

    IF NOT (v_got_upd AND v_got_del) THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR10: AUDIT_LOG update or delete was not blocked');
    END IF;
    ROLLBACK TO sp_br10;
END;
/

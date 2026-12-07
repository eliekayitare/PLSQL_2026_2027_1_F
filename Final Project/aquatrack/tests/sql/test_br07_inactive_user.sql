SET SERVEROUTPUT ON
/*
 * File:    test_br07_inactive_user.sql
 * Purpose: Test BR7 - inactive user cannot perform any action (ORA-20001).
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_admin_id  NUMBER;
    v_cit_id    NUMBER;
    v_dist_id   NUMBER;
    v_type_id   NUMBER;
    v_point_id  NUMBER;
    v_req_id    NUMBER;
    v_got_error BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br07;
    SELECT user_id INTO v_admin_id FROM app_user WHERE email = 'admin.demo@aquatrack.test';
    SELECT user_id INTO v_cit_id FROM app_user WHERE email = 'citizen.demo@aquatrack.test';
    SELECT district_id INTO v_dist_id FROM district WHERE district_name = 'Rulindo';
    SELECT type_id INTO v_type_id FROM water_source_type WHERE type_code = 'BOREHOLE';

    pkg_points.register_point(v_admin_id, v_dist_id, v_type_id, 'BR7 Test Point', 2020, -1.750000, 30.010000, 'TEST_DATA', v_point_id);
    pkg_security.set_user_active(v_admin_id, v_cit_id, 'N');

    BEGIN
        pkg_requests.open_request(v_cit_id, v_point_id, 'Inactive user attempt', 'TEST_DATA', v_req_id);
    EXCEPTION
        WHEN pkg_errors.ex_inactive_user THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR7 (bad input): Caught expected ORA-20001 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR7: Inactive user was not blocked with ORA-20001');
    END IF;

    pkg_security.set_user_active(v_admin_id, v_cit_id, 'Y');
    pkg_requests.open_request(v_cit_id, v_point_id, 'Reactivated user valid request', 'TEST_DATA', v_req_id);
    DBMS_OUTPUT.PUT_LINE('PASS BR7 (good input): Active user opened request_id=' || v_req_id);
    ROLLBACK TO sp_br07;
END;
/

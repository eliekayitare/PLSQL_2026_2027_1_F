SET SERVEROUTPUT ON
/*
 * File:    test_br05_citizen_district.sql
 * Purpose: Test BR5 - citizen can only open requests in own district (ORA-20005 outside).
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_cit_id     NUMBER;
    v_admin_id   NUMBER;
    v_rulindo_id NUMBER;
    v_gicumbi_id NUMBER;
    v_type_id    NUMBER;
    v_pt_out     NUMBER;
    v_pt_in      NUMBER;
    v_req_id     NUMBER;
    v_got_error  BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br05;
    SELECT u.user_id
      INTO v_admin_id
      FROM app_user u
      JOIN role r ON r.role_id = u.role_id
     WHERE r.role_code = 'ADMIN'
       AND u.is_active = 'Y'
     FETCH FIRST 1 ROW ONLY;
    SELECT district_id INTO v_rulindo_id FROM district WHERE district_name = 'Rulindo';
    SELECT district_id INTO v_gicumbi_id FROM district WHERE district_name = 'Gicumbi';
    SELECT type_id INTO v_type_id FROM water_source_type WHERE type_code = 'BOREHOLE';

    pkg_security.create_user(
        v_admin_id, 'CITIZEN', v_rulindo_id, 'BR5 Verification Citizen',
        'br05.citizen@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_cit_id
    );

    pkg_points.register_point(v_admin_id, v_gicumbi_id, v_type_id, 'BR5 Outside Point', 2017, -1.600000, 30.060000, 'APP_SUBMISSION', v_pt_out);
    pkg_points.register_point(v_cit_id, v_rulindo_id, v_type_id, 'BR5 Inside Point', 2017, -1.750000, 30.010000, 'APP_SUBMISSION', v_pt_in);

    BEGIN
        pkg_requests.open_request(v_cit_id, v_pt_out, 'Outside district attempt', 'APP_SUBMISSION', v_req_id);
    EXCEPTION
        WHEN pkg_errors.ex_outside_district THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR5 (bad input): Caught expected ORA-20005 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR5: Outside-district citizen request did not raise ORA-20005');
    END IF;

    pkg_requests.open_request(v_cit_id, v_pt_in, 'Inside Rulindo district valid report', 'APP_SUBMISSION', v_req_id);
    DBMS_OUTPUT.PUT_LINE('PASS BR5 (good input): Opened request_id=' || v_req_id || ' inside citizen district');
    ROLLBACK TO sp_br05;
END;
/

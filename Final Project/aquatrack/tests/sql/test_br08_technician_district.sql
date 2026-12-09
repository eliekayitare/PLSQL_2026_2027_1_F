SET SERVEROUTPUT ON
/*
 * File:    test_br08_technician_district.sql
 * Purpose: Test BR8 - technician can only assign/close requests in own district (ORA-20005 outside).
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_admin_id   NUMBER;
    v_tech_id    NUMBER;
    v_rulindo_id NUMBER;
    v_gicumbi_id NUMBER;
    v_type_id    NUMBER;
    v_pt_out     NUMBER;
    v_pt_in      NUMBER;
    v_req_out    NUMBER;
    v_req_in     NUMBER;
    v_got_error  BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br08;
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
        v_admin_id, 'TECHNICIAN', v_rulindo_id, 'BR8 Verification Tech',
        'br08.tech@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_tech_id
    );

    pkg_points.register_point(v_admin_id, v_gicumbi_id, v_type_id, 'BR8 Outside Point', 2019, -1.600000, 30.060000, 'APP_SUBMISSION', v_pt_out);
    pkg_requests.open_request(v_admin_id, v_pt_out, 'Outside district request', 'APP_SUBMISSION', v_req_out);

    BEGIN
        pkg_requests.assign_technician(v_tech_id, v_req_out, v_tech_id);
    EXCEPTION
        WHEN pkg_errors.ex_outside_district THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR8 (bad input): Caught expected ORA-20005 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR8: Outside-district technician assign did not raise ORA-20005');
    END IF;

    pkg_points.register_point(v_admin_id, v_rulindo_id, v_type_id, 'BR8 Inside Point', 2019, -1.750000, 30.010000, 'APP_SUBMISSION', v_pt_in);
    pkg_requests.open_request(v_admin_id, v_pt_in, 'Inside district request', 'APP_SUBMISSION', v_req_in);
    pkg_requests.assign_technician(v_tech_id, v_req_in, v_tech_id);
    pkg_requests.close_request(v_tech_id, v_req_in, 'Completed repair inside technician district.');
    DBMS_OUTPUT.PUT_LINE('PASS BR8 (good input): Technician assigned and closed request_id=' || v_req_in);
    ROLLBACK TO sp_br08;
END;
/

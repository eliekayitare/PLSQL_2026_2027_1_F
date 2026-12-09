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
    SELECT u.user_id
      INTO v_admin_id
      FROM app_user u
      JOIN role r ON r.role_id = u.role_id
     WHERE r.role_code = 'ADMIN'
       AND u.is_active = 'Y'
     FETCH FIRST 1 ROW ONLY;
    SELECT district_id INTO v_dist_id FROM district WHERE district_name = 'Rulindo';
    SELECT type_id INTO v_type_id FROM water_source_type WHERE type_code = 'BOREHOLE';

    pkg_security.create_user(
        v_admin_id, 'CITIZEN', v_dist_id, 'BR7 Verification Citizen',
        'br07.citizen@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_cit_id
    );

    pkg_points.register_point(v_admin_id, v_dist_id, v_type_id, 'BR7 Check Point', 2020, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id);
    pkg_security.set_user_active(v_admin_id, v_cit_id, 'N');

    BEGIN
        pkg_requests.open_request(v_cit_id, v_point_id, 'Inactive user attempt', 'APP_SUBMISSION', v_req_id);
    EXCEPTION
        WHEN pkg_errors.ex_inactive_user THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR7 (bad input): Caught expected ORA-20001 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR7: Inactive user was not blocked with ORA-20001');
    END IF;

    pkg_security.set_user_active(v_admin_id, v_cit_id, 'Y');
    pkg_requests.open_request(v_cit_id, v_point_id, 'Reactivated user valid request', 'APP_SUBMISSION', v_req_id);
    DBMS_OUTPUT.PUT_LINE('PASS BR7 (good input): Active user opened request_id=' || v_req_id);
    ROLLBACK TO sp_br07;
END;
/

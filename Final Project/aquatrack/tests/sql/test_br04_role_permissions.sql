SET SERVEROUTPUT ON
/*
 * File:    test_br04_role_permissions.sql
 * Purpose: Test BR4 - only CITIZEN/ADMIN open requests; only TECHNICIAN assigns/closes (ORA-20002).
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_admin_id  NUMBER;
    v_cit_id    NUMBER;
    v_tech_id   NUMBER;
    v_dist_id   NUMBER;
    v_type_id   NUMBER;
    v_point_id  NUMBER;
    v_req_id    NUMBER;
    v_bad_req   NUMBER;
    v_got_t_err BOOLEAN := FALSE;
    v_got_c_err BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br04;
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
        v_admin_id, 'CITIZEN', v_dist_id, 'BR4 Verification Citizen',
        'br04.citizen@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_cit_id
    );
    pkg_security.create_user(
        v_admin_id, 'TECHNICIAN', v_dist_id, 'BR4 Verification Tech',
        'br04.tech@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_tech_id
    );

    pkg_points.register_point(
        v_cit_id, v_dist_id, v_type_id, 'BR4 Check Point', 2019, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id
    );

    BEGIN
        pkg_requests.open_request(v_tech_id, v_point_id, 'Technician trying to open', 'APP_SUBMISSION', v_bad_req);
    EXCEPTION
        WHEN pkg_errors.ex_wrong_role THEN
            v_got_t_err := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR4 (bad open by tech): Caught expected ORA-20002 (' || SQLERRM || ')');
    END;

    pkg_requests.open_request(v_cit_id, v_point_id, 'Citizen valid request', 'APP_SUBMISSION', v_req_id);

    BEGIN
        pkg_requests.close_request(v_cit_id, v_req_id, 'Citizen trying to close request');
    EXCEPTION
        WHEN pkg_errors.ex_wrong_role THEN
            v_got_c_err := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR4 (bad close by citizen): Caught expected ORA-20002 (' || SQLERRM || ')');
    END;

    IF NOT (v_got_t_err AND v_got_c_err) THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR4: Role violation did not raise ORA-20002');
    END IF;

    pkg_requests.close_request(v_tech_id, v_req_id, 'Technician replaced valve seal and tested flow.');
    DBMS_OUTPUT.PUT_LINE('PASS BR4 (good flow): Citizen opened and technician closed request_id=' || v_req_id);
    ROLLBACK TO sp_br04;
END;
/

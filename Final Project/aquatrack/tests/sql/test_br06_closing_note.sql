SET SERVEROUTPUT ON
/*
 * File:    test_br06_closing_note.sql
 * Purpose: Test BR6 - closing note shorter than 10 characters must raise ORA-20006.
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
    v_got_error BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br06;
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
        v_admin_id, 'CITIZEN', v_dist_id, 'BR6 Verification Citizen',
        'br06.citizen@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_cit_id
    );
    pkg_security.create_user(
        v_admin_id, 'TECHNICIAN', v_dist_id, 'BR6 Verification Tech',
        'br06.tech@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_tech_id
    );

    pkg_points.register_point(v_cit_id, v_dist_id, v_type_id, 'BR6 Check Point', 2020, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id);
    pkg_requests.open_request(v_cit_id, v_point_id, 'Pump rod broken', 'APP_SUBMISSION', v_req_id);

    BEGIN
        pkg_requests.close_request(v_tech_id, v_req_id, 'Fixed');
    EXCEPTION
        WHEN pkg_errors.ex_missing_closing_note THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR6 (bad input): Caught expected ORA-20006 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR6: Short closing note did not raise ORA-20006');
    END IF;

    pkg_requests.close_request(v_tech_id, v_req_id, 'Replaced broken pump rod and tested flow.');
    DBMS_OUTPUT.PUT_LINE('PASS BR6 (good input): Closed request_id=' || v_req_id);
    ROLLBACK TO sp_br06;
END;
/

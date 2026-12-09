SET SERVEROUTPUT ON
/*
 * File:    test_br03_one_open_request.sql
 * Purpose: Test BR3 - at most one OPEN/ASSIGNED request per point (ORA-20004 on second open).
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_admin_id  NUMBER;
    v_cit_id    NUMBER;
    v_dist_id   NUMBER;
    v_type_id   NUMBER;
    v_point_id  NUMBER;
    v_req1_id   NUMBER;
    v_req2_id   NUMBER;
    v_got_error BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br03;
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
        v_admin_id, 'CITIZEN', v_dist_id, 'BR3 Verification Citizen',
        'br03.citizen@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_cit_id
    );

    pkg_points.register_point(
        v_cit_id, v_dist_id, v_type_id, 'BR3 Check Point', 2018, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id
    );
    pkg_requests.open_request(v_cit_id, v_point_id, 'First pump failure report', 'APP_SUBMISSION', v_req1_id);
    DBMS_OUTPUT.PUT_LINE('PASS BR3 (good input): Opened first request_id=' || v_req1_id);

    BEGIN
        pkg_requests.open_request(v_cit_id, v_point_id, 'Duplicate fault report', 'APP_SUBMISSION', v_req2_id);
    EXCEPTION
        WHEN pkg_errors.ex_open_request_exists THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR3 (bad input): Caught expected ORA-20004 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR3: Second open request did not raise ORA-20004');
    END IF;
    ROLLBACK TO sp_br03;
END;
/

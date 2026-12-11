SET SERVEROUTPUT ON

DECLARE
    v_viewer_id NUMBER;
    v_point_id  NUMBER;
    v_req_id    NUMBER;
BEGIN
    SAVEPOINT sp_step14_retry;

    SELECT user_id INTO v_viewer_id FROM app_user WHERE email = 'demo_viewer@aquatrack.rw';
    SELECT wp.point_id
      INTO v_point_id
      FROM water_point wp
      JOIN district d ON d.district_id = wp.district_id
     WHERE d.district_name = 'Rulindo'
     FETCH FIRST 1 ROW ONLY;

    pkg_requests.open_request(v_viewer_id, v_point_id, 'Broken', 'APP_SUBMISSION', v_req_id);
    DBMS_OUTPUT.PUT_LINE('SQL retry succeeded! request_id=' || v_req_id || ' accepted for "Broken" (6 chars).');

    ROLLBACK TO sp_step14_retry;
END;
/

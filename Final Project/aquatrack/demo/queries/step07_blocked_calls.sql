SET SERVEROUTPUT ON

DECLARE
    v_inactive_id NUMBER;
    v_viewer_id   NUMBER;
    v_point_id    NUMBER;
    v_req_id      NUMBER;
BEGIN
    SELECT user_id INTO v_inactive_id FROM app_user WHERE email = 'demo_inactive@aquatrack.rw';
    SELECT user_id INTO v_viewer_id FROM app_user WHERE email = 'demo_viewer@aquatrack.rw';
    SELECT point_id INTO v_point_id FROM water_point WHERE district_id = (SELECT district_id FROM district WHERE district_name = 'Rulindo') FETCH FIRST 1 ROW ONLY;

    DBMS_OUTPUT.PUT_LINE('--- Calling pkg_requests.open_request as demo_inactive ---');
    BEGIN
        pkg_requests.open_request(v_inactive_id, v_point_id, 'Inactive user test request', 'APP_SUBMISSION', v_req_id);
    EXCEPTION
        WHEN pkg_errors.ex_inactive_user THEN
            DBMS_OUTPUT.PUT_LINE('BLOCKED (' || SQLCODE || '): ' || SQLERRM);
    END;

    DBMS_OUTPUT.PUT_LINE('--- Calling pkg_points.set_reported_status as demo_viewer (CITIZEN) ---');
    BEGIN
        pkg_points.set_reported_status(v_viewer_id, v_point_id, 'FUNCTIONAL', 'Citizen trying admin status update');
    EXCEPTION
        WHEN pkg_errors.ex_wrong_role THEN
            DBMS_OUTPUT.PUT_LINE('BLOCKED (' || SQLCODE || '): ' || SQLERRM);
    END;
END;
/

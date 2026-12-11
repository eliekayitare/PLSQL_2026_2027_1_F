SET SERVEROUTPUT ON

DECLARE
    v_viewer_id  NUMBER;
    v_point_id   NUMBER;
    v_req_id     NUMBER;
    v_rep_status VARCHAR2(30);
    v_alerts_cnt NUMBER;
    v_audit_cnt  NUMBER;
BEGIN
    SAVEPOINT sp_step8_demo;

    SELECT user_id INTO v_viewer_id FROM app_user WHERE email = 'demo_viewer@aquatrack.rw';
    SELECT wp.point_id
      INTO v_point_id
      FROM water_point wp
      JOIN district d ON d.district_id = wp.district_id
     WHERE d.district_name = 'Rulindo'
     FETCH FIRST 1 ROW ONLY;

    -- Fires TR1 (sets reported_status_id = NON_FUNCTIONAL), TR2 (STATUS_NON_FUNCTIONAL alert),
    -- TR5a (WATER_POINT audit), and TR5b (MAINTENANCE_REQUEST audit)
    pkg_requests.open_request(
        v_viewer_id, v_point_id, 'Pump handle loose during Step 8 transaction test', 'APP_SUBMISSION', v_req_id
    );

    SELECT fs.code
      INTO v_rep_status
      FROM water_point wp
      JOIN functionality_status fs ON fs.status_id = wp.reported_status_id
     WHERE wp.point_id = v_point_id;

    SELECT COUNT(*) INTO v_alerts_cnt
      FROM alert WHERE point_id = v_point_id AND alert_type = 'STATUS_NON_FUNCTIONAL';

    SELECT COUNT(*) INTO v_audit_cnt
      FROM audit_log
     WHERE app_user_id = v_viewer_id
       AND table_name IN ('MAINTENANCE_REQUEST', 'WATER_POINT');

    DBMS_OUTPUT.PUT_LINE('Opened request_id=' || v_req_id || ' on point_id=' || v_point_id);
    DBMS_OUTPUT.PUT_LINE('TR1 WATER_POINT.reported_status=' || v_rep_status);
    DBMS_OUTPUT.PUT_LINE('TR2 STATUS_NON_FUNCTIONAL alerts created=' || v_alerts_cnt);
    DBMS_OUTPUT.PUT_LINE('TR5 AUDIT_LOG rows for app_user_id=' || v_viewer_id || ': ' || v_audit_cnt);

    ROLLBACK TO sp_step8_demo;
    SELECT COUNT(*) INTO v_audit_cnt FROM maintenance_request WHERE request_id = v_req_id;
    DBMS_OUTPUT.PUT_LINE('After ROLLBACK: remaining rows for request_id=' || v_req_id || ' -> ' || v_audit_cnt);
END;
/

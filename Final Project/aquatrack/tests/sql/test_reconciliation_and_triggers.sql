SET SERVEROUTPUT ON
/*
 * File:    test_reconciliation_and_triggers.sql
 * Purpose: Verify LOAD_RUN reconciliation (rows_read = rows_loaded + rows_rejected),
 *          zero duplicate source_code values, and triggers TR1..TR5 end-to-end.
 * Run As:  AQUATRACK in SQL Developer (F5) after pkg_load.run_load
 */
DECLARE
    v_run_cnt   NUMBER;
    v_mismatch  NUMBER;
    v_dup_cnt   NUMBER;
    v_admin_id  NUMBER;
    v_cit_id    NUMBER;
    v_tech_id   NUMBER;
    v_dist_id   NUMBER;
    v_type_id   NUMBER;
    v_point_id  NUMBER;
    v_req_id    NUMBER;
    v_rep_code  VARCHAR2(30);
    v_alert_cnt NUMBER;
    v_audit_cnt NUMBER;
BEGIN
    SELECT COUNT(*),
           SUM(CASE WHEN rows_read <> (rows_loaded + rows_rejected) THEN 1 ELSE 0 END)
      INTO v_run_cnt, v_mismatch
      FROM load_run
     WHERE status = 'COMPLETED';

    IF v_run_cnt = 0 OR NVL(v_mismatch, 0) > 0 THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL Reconciliation: No completed LOAD_RUN or count mismatch');
    END IF;
    DBMS_OUTPUT.PUT_LINE('PASS Reconciliation: All completed LOAD_RUN rows satisfy rows_read = rows_loaded + rows_rejected.');

    SELECT COUNT(*)
      INTO v_dup_cnt
      FROM (
          SELECT source_code FROM water_point GROUP BY source_code HAVING COUNT(*) > 1
      );
    IF v_dup_cnt > 0 THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL Uniqueness: Duplicate source_code found in WATER_POINT');
    END IF;
    DBMS_OUTPUT.PUT_LINE('PASS Uniqueness: Zero duplicate source_code values in WATER_POINT.');

    -- Trigger lifecycle test (TR1, TR2, TR3, TR5) rolled back cleanly at end
    SAVEPOINT sp_trg;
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
        v_admin_id, 'CITIZEN', v_dist_id, 'TR Verification Citizen',
        'trg.citizen@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_cit_id
    );
    pkg_security.create_user(
        v_admin_id, 'TECHNICIAN', v_dist_id, 'TR Verification Tech',
        'trg.tech@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_tech_id
    );

    pkg_points.register_point(v_cit_id, v_dist_id, v_type_id, 'TR Lifecycle Point', 2021, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id);
    pkg_requests.open_request(v_cit_id, v_point_id, 'Trigger lifecycle check', 'APP_SUBMISSION', v_req_id);

    SELECT fs.code
      INTO v_rep_code
      FROM water_point wp
      JOIN functionality_status fs ON fs.status_id = wp.reported_status_id
     WHERE wp.point_id = v_point_id;
    IF v_rep_code <> 'NON_FUNCTIONAL' THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL TR1: reported_status_id was not set to NON_FUNCTIONAL');
    END IF;
    DBMS_OUTPUT.PUT_LINE('PASS TR1: reported_status_id set to NON_FUNCTIONAL on request open.');

    SELECT COUNT(*)
      INTO v_alert_cnt
      FROM alert
     WHERE point_id = v_point_id AND alert_type = 'STATUS_NON_FUNCTIONAL';
    IF v_alert_cnt = 0 THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL TR2: STATUS_NON_FUNCTIONAL alert not created');
    END IF;
    DBMS_OUTPUT.PUT_LINE('PASS TR2: STATUS_NON_FUNCTIONAL alert generated automatically.');

    pkg_requests.close_request(v_tech_id, v_req_id, 'Replaced worn pump seals and restored water flow.');
    SELECT fs.code
      INTO v_rep_code
      FROM water_point wp
      JOIN functionality_status fs ON fs.status_id = wp.reported_status_id
     WHERE wp.point_id = v_point_id;
    IF v_rep_code <> 'FUNCTIONAL' THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL TR3: reported_status_id not restored to FUNCTIONAL after close');
    END IF;
    DBMS_OUTPUT.PUT_LINE('PASS TR3: reported_status_id restored to FUNCTIONAL via compound trigger on close.');

    SELECT COUNT(*)
      INTO v_audit_cnt
      FROM audit_log
     WHERE table_name IN ('WATER_POINT', 'MAINTENANCE_REQUEST')
       AND record_id IN (v_point_id, v_req_id);
    IF v_audit_cnt < 4 THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL TR5: Expected audit rows missing');
    END IF;
    DBMS_OUTPUT.PUT_LINE('PASS TR5: Audit rows recorded (' || v_audit_cnt || ' entries).');

    ROLLBACK TO sp_trg;
END;
/

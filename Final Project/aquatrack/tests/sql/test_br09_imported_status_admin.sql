SET SERVEROUTPUT ON
/*
 * File:    test_br09_imported_status_admin.sql
 * Purpose: Test BR9 - only ADMIN can set reported_status_id manually with reason (ORA-20002),
 *          and imported_status_id never changes.
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_admin_id   NUMBER;
    v_tech_id    NUMBER;
    v_dist_id    NUMBER;
    v_type_id    NUMBER;
    v_point_id   NUMBER;
    v_imp_before NUMBER;
    v_imp_after  NUMBER;
    v_rep_after  NUMBER;
    v_got_error  BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br09;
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
        v_admin_id, 'TECHNICIAN', v_dist_id, 'BR9 Verification Tech',
        'br09.tech@aquatrack.rw', 'ora_sha256$verify$0', 'APP_SUBMISSION', v_tech_id
    );

    pkg_points.register_point(v_admin_id, v_dist_id, v_type_id, 'BR9 Check Point', 2020, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id);
    SELECT imported_status_id INTO v_imp_before FROM water_point WHERE point_id = v_point_id;

    BEGIN
        pkg_points.set_reported_status(v_tech_id, v_point_id, 'PARTIAL', 'Tech attempting override');
    EXCEPTION
        WHEN pkg_errors.ex_wrong_role THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR9 (bad input): Caught expected ORA-20002 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR9: Non-admin status override did not raise ORA-20002');
    END IF;

    pkg_points.set_reported_status(v_admin_id, v_point_id, 'PARTIAL', 'Field inspection confirmed partial flow');
    SELECT imported_status_id, reported_status_id
      INTO v_imp_after, v_rep_after
      FROM water_point
     WHERE point_id = v_point_id;

    IF v_imp_before <> v_imp_after THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR9: imported_status_id changed unexpectedly');
    END IF;

    DBMS_OUTPUT.PUT_LINE('PASS BR9 (good input): Admin updated reported_status_id=' || v_rep_after || ' while imported_status_id remained ' || v_imp_after);
    ROLLBACK TO sp_br09;
END;
/

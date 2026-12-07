SET SERVEROUTPUT ON
/*
 * File:    test_br01_coordinates.sql
 * Purpose: Test BR1 - coordinates outside Rwanda must raise ORA-20003; valid coordinates succeed.
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_admin_id  NUMBER;
    v_dist_id   NUMBER;
    v_type_id   NUMBER;
    v_point_id  NUMBER;
    v_got_error BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br01;
    SELECT user_id INTO v_admin_id FROM app_user WHERE email = 'admin.demo@aquatrack.test';
    SELECT district_id INTO v_dist_id FROM district WHERE district_name = 'Rulindo';
    SELECT type_id INTO v_type_id FROM water_source_type WHERE type_code = 'BOREHOLE';

    BEGIN
        pkg_points.register_point(
            v_admin_id, v_dist_id, v_type_id, 'BR1 Bad Point', 2020, 5.0, 30.0, 'TEST_DATA', v_point_id
        );
    EXCEPTION
        WHEN pkg_errors.ex_invalid_coordinates THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR1 (bad input): Caught expected ORA-20003 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR1: Outside-Rwanda coordinates did not raise ORA-20003');
    END IF;

    pkg_points.register_point(
        v_admin_id, v_dist_id, v_type_id, 'BR1 Good Point', 2020, -1.750000, 30.010000, 'TEST_DATA', v_point_id
    );
    DBMS_OUTPUT.PUT_LINE('PASS BR1 (good input): Registered point_id=' || v_point_id);
    ROLLBACK TO sp_br01;
END;
/

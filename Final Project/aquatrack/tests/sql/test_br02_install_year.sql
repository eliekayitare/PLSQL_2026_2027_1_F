SET SERVEROUTPUT ON
/*
 * File:    test_br02_install_year.sql
 * Purpose: Test BR2 - install_year outside 1950..current year must raise ORA-20007; valid year succeeds.
 * Run As:  AQUATRACK in SQL Developer (F5)
 */
DECLARE
    v_admin_id  NUMBER;
    v_dist_id   NUMBER;
    v_type_id   NUMBER;
    v_point_id  NUMBER;
    v_got_error BOOLEAN := FALSE;
BEGIN
    SAVEPOINT sp_br02;
    SELECT u.user_id
      INTO v_admin_id
      FROM app_user u
      JOIN role r ON r.role_id = u.role_id
     WHERE r.role_code = 'ADMIN'
       AND u.is_active = 'Y'
     FETCH FIRST 1 ROW ONLY;
    SELECT district_id INTO v_dist_id FROM district WHERE district_name = 'Rulindo';
    SELECT type_id INTO v_type_id FROM water_source_type WHERE type_code = 'BOREHOLE';

    BEGIN
        pkg_points.register_point(
            v_admin_id, v_dist_id, v_type_id, 'BR2 Bad Year', 1940, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id
        );
    EXCEPTION
        WHEN pkg_errors.ex_invalid_install_year THEN
            v_got_error := TRUE;
            DBMS_OUTPUT.PUT_LINE('PASS BR2 (bad input): Caught expected ORA-20007 (' || SQLERRM || ')');
    END;

    IF NOT v_got_error THEN
        RAISE_APPLICATION_ERROR(-20999, 'FAIL BR2: Pre-1950 install_year did not raise ORA-20007');
    END IF;

    pkg_points.register_point(
        v_admin_id, v_dist_id, v_type_id, 'BR2 Good Year', 2021, -1.750000, 30.010000, 'APP_SUBMISSION', v_point_id
    );
    DBMS_OUTPUT.PUT_LINE('PASS BR2 (good input): Registered point_id=' || v_point_id);
    ROLLBACK TO sp_br02;
END;
/

SET SERVEROUTPUT ON
SET VERIFY OFF
/*
 * File:    demo/reset_demo.sql
 * Purpose: Idempotently reset AquaTrack demo state (clear transient requests,
 *          demo water points, non-ML alerts; reset reported_status_id to NULL;
 *          and recreate/reset demo_inactive and demo_viewer accounts).
 *          Safe to run multiple times without errors.
 * Run As:  AQUATRACK (via demo/reset_demo.sh or SQL Developer with &demo_password)
 */

DECLARE
    v_demo_pwd     VARCHAR2(128) := '&demo_password';
    v_admin_id     NUMBER;
    v_rulindo_id   NUMBER;
    v_cit_role_id  NUMBER;
    v_inactive_id  NUMBER;
    v_viewer_id    NUMBER;
    v_hash         VARCHAR2(255);

    FUNCTION hash_password(p_plain IN VARCHAR2) RETURN VARCHAR2 IS
        v_salt   VARCHAR2(64);
        v_digest VARCHAR2(128);
    BEGIN
        IF p_plain IS NULL OR LENGTH(TRIM(p_plain)) < 8 THEN
            RAISE_APPLICATION_ERROR(-20000, 'Demo password must be at least 8 characters.');
        END IF;
        v_salt := LOWER(RAWTOHEX(SYS_GUID()));
        SELECT LOWER(RAWTOHEX(STANDARD_HASH(v_salt || ':' || p_plain, 'SHA256')))
          INTO v_digest
          FROM DUAL;
        RETURN 'ora_sha256$' || v_salt || '$' || v_digest;
    END hash_password;

    FUNCTION find_user(p_email IN VARCHAR2) RETURN NUMBER IS
        v_uid NUMBER;
    BEGIN
        SELECT user_id INTO v_uid FROM app_user WHERE LOWER(email) = LOWER(p_email);
        RETURN v_uid;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END find_user;
BEGIN
    SELECT u.user_id
      INTO v_admin_id
      FROM app_user u
      JOIN role r ON r.role_id = u.role_id
     WHERE r.role_code = 'ADMIN'
       AND u.is_active = 'Y'
     ORDER BY u.user_id
     FETCH FIRST 1 ROW ONLY;

    SELECT district_id INTO v_rulindo_id FROM district WHERE district_name = 'Rulindo';
    SELECT role_id INTO v_cit_role_id FROM role WHERE role_code = 'CITIZEN';

    -- 1. Remove transient maintenance workflow rows and non-ML alerts
    DELETE FROM closure;
    DELETE FROM assignment;
    DELETE FROM maintenance_request;
    DELETE FROM alert WHERE alert_type <> 'PREDICTED_RISK';

    -- Remove predictions/alerts/points created during live UI tests (preserve WPDX_IMPORT)
    DELETE FROM alert
     WHERE point_id IN (SELECT point_id FROM water_point WHERE data_origin <> 'WPDX_IMPORT');
    DELETE FROM prediction
     WHERE point_id IN (SELECT point_id FROM water_point WHERE data_origin <> 'WPDX_IMPORT');
    DELETE FROM water_point WHERE data_origin <> 'WPDX_IMPORT';

    -- 2. Clear any transient reported_status_id changes on imported WPdx rows safely via pkg_points
    pkg_points.begin_status_sync;
    UPDATE water_point
       SET reported_status_id = NULL,
           last_reported_at   = NULL
     WHERE reported_status_id IS NOT NULL
        OR last_reported_at IS NOT NULL;
    pkg_points.end_status_sync;

    -- 3. Ensure demo_inactive and demo_viewer exist cleanly in expected roles/states
    pkg_security.set_current_user(v_admin_id);
    v_hash := hash_password(v_demo_pwd);

    v_inactive_id := find_user('demo_inactive@aquatrack.rw');
    IF v_inactive_id IS NULL THEN
        pkg_security.create_user(
            p_admin_id      => v_admin_id,
            p_role_code     => 'CITIZEN',
            p_district_id   => v_rulindo_id,
            p_full_name     => 'Demo Inactive Account',
            p_email         => 'demo_inactive@aquatrack.rw',
            p_password_hash => v_hash,
            p_data_origin   => 'TEST_DATA',
            p_user_id       => v_inactive_id
        );
    ELSE
        UPDATE app_user
           SET role_id = v_cit_role_id,
               district_id = v_rulindo_id,
               password_hash = v_hash,
               data_origin = 'TEST_DATA'
         WHERE user_id = v_inactive_id;
    END IF;
    pkg_security.set_user_active(v_admin_id, v_inactive_id, 'N');

    v_viewer_id := find_user('demo_viewer@aquatrack.rw');
    v_hash := hash_password(v_demo_pwd);
    IF v_viewer_id IS NULL THEN
        pkg_security.create_user(
            p_admin_id      => v_admin_id,
            p_role_code     => 'CITIZEN',
            p_district_id   => v_rulindo_id,
            p_full_name     => 'Demo Citizen Viewer',
            p_email         => 'demo_viewer@aquatrack.rw',
            p_password_hash => v_hash,
            p_data_origin   => 'TEST_DATA',
            p_user_id       => v_viewer_id
        );
    ELSE
        UPDATE app_user
           SET role_id = v_cit_role_id,
               district_id = v_rulindo_id,
               password_hash = v_hash,
               data_origin = 'TEST_DATA'
         WHERE user_id = v_viewer_id;
        pkg_security.set_user_active(v_admin_id, v_viewer_id, 'Y');
    END IF;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE(
        'RESET_DEMO OK: WPDX points intact, open requests cleared, ' ||
        'demo_inactive (id=' || v_inactive_id || ', N) and demo_viewer (id=' || v_viewer_id || ', Y) ready.'
    );
EXCEPTION
    WHEN OTHERS THEN
        pkg_points.end_status_sync;
        ROLLBACK;
        RAISE;
END;
/

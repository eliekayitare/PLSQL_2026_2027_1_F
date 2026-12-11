SET SERVEROUTPUT ON
/*
 * File:      05_points_requests.sql
 * Purpose:   Create pkg_points (water point registration, validation functions,
 *            admin reported-status update, trigger sync helpers) and pkg_requests
 *            (open, assign, close maintenance requests, alert resolution).
 * Run Order: 05 (Run in SQL Developer with F5 connected as AQUATRACK)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

CREATE OR REPLACE PACKAGE pkg_points AS
    PROCEDURE begin_status_sync;
    PROCEDURE end_status_sync;
    FUNCTION is_status_sync_active RETURN BOOLEAN;
    FUNCTION f_last_status_reason RETURN VARCHAR2;

    FUNCTION f_is_valid_coordinate(p_lat IN NUMBER, p_lon IN NUMBER) RETURN CHAR;
    FUNCTION f_is_valid_install_year(p_year IN NUMBER) RETURN CHAR;

    PROCEDURE sync_reported_status(
        p_point_id    IN NUMBER,
        p_status_code IN VARCHAR2
    );

    PROCEDURE register_point(
        p_user_id      IN  NUMBER,
        p_district_id  IN  NUMBER,
        p_type_id      IN  NUMBER,
        p_point_name   IN  VARCHAR2,
        p_install_year IN  NUMBER,
        p_latitude     IN  NUMBER,
        p_longitude    IN  NUMBER,
        p_data_origin  IN  VARCHAR2 DEFAULT 'APP_SUBMISSION',
        p_point_id     OUT NUMBER
    );

    PROCEDURE set_reported_status(
        p_admin_id    IN NUMBER,
        p_point_id    IN NUMBER,
        p_status_code IN VARCHAR2,
        p_reason      IN VARCHAR2
    );
END pkg_points;
/

CREATE OR REPLACE PACKAGE BODY pkg_points AS
    g_status_sync_depth  PLS_INTEGER := 0;
    g_last_status_reason VARCHAR2(300);

    PROCEDURE begin_status_sync IS
    BEGIN
        g_status_sync_depth := g_status_sync_depth + 1;
    END begin_status_sync;

    PROCEDURE end_status_sync IS
    BEGIN
        IF g_status_sync_depth > 0 THEN
            g_status_sync_depth := g_status_sync_depth - 1;
        END IF;
        IF g_status_sync_depth = 0 THEN
            g_last_status_reason := NULL;
        END IF;
    END end_status_sync;

    FUNCTION is_status_sync_active RETURN BOOLEAN IS
    BEGIN
        RETURN g_status_sync_depth > 0;
    END is_status_sync_active;

    FUNCTION f_last_status_reason RETURN VARCHAR2 IS
    BEGIN
        RETURN g_last_status_reason;
    END f_last_status_reason;

    FUNCTION f_is_valid_coordinate(p_lat IN NUMBER, p_lon IN NUMBER) RETURN CHAR IS
    BEGIN
        IF p_lat IS NULL OR p_lon IS NULL THEN
            RETURN 'N';
        END IF;
        IF p_lat BETWEEN -2.9 AND -1.0 AND p_lon BETWEEN 28.8 AND 30.9 THEN
            RETURN 'Y';
        END IF;
        RETURN 'N';
    END f_is_valid_coordinate;

    FUNCTION f_is_valid_install_year(p_year IN NUMBER) RETURN CHAR IS
        v_curr_year NUMBER(4);
    BEGIN
        IF p_year IS NULL THEN
            RETURN 'N';
        END IF;
        v_curr_year := EXTRACT(YEAR FROM SYSDATE);
        IF p_year = TRUNC(p_year) AND p_year >= 1950 AND p_year <= v_curr_year THEN
            RETURN 'Y';
        END IF;
        RETURN 'N';
    END f_is_valid_install_year;

    PROCEDURE sync_reported_status(
        p_point_id    IN NUMBER,
        p_status_code IN VARCHAR2
    ) IS
        v_status_id functionality_status.status_id%TYPE;
    BEGIN
        SELECT status_id
          INTO v_status_id
          FROM functionality_status
         WHERE code = UPPER(TRIM(p_status_code));

        begin_status_sync;
        UPDATE water_point
           SET reported_status_id = v_status_id,
               last_reported_at   = SYSTIMESTAMP
         WHERE point_id = p_point_id;

        IF SQL%ROWCOUNT = 0 THEN
            end_status_sync;
            pkg_errors.raise_error(pkg_errors.c_point_not_found);
        END IF;
        end_status_sync;
    EXCEPTION
        WHEN OTHERS THEN
            end_status_sync;
            RAISE;
    END sync_reported_status;

    PROCEDURE register_point(
        p_user_id      IN  NUMBER,
        p_district_id  IN  NUMBER,
        p_type_id      IN  NUMBER,
        p_point_name   IN  VARCHAR2,
        p_install_year IN  NUMBER,
        p_latitude     IN  NUMBER,
        p_longitude    IN  NUMBER,
        p_data_origin  IN  VARCHAR2 DEFAULT 'APP_SUBMISSION',
        p_point_id     OUT NUMBER
    ) IS
        v_role_code     VARCHAR2(30);
        v_user_district NUMBER;
        v_unknown_id    functionality_status.status_id%TYPE;
        v_func_id       functionality_status.status_id%TYPE;
        v_origin        VARCHAR2(20);
        v_source_code   VARCHAR2(60);
    BEGIN
        pkg_security.set_current_user(p_user_id);
        pkg_security.assert_active(p_user_id);
        pkg_security.assert_role(p_user_id, 'CITIZEN,TECHNICIAN,ADMIN');

        v_role_code     := pkg_security.f_role_code(p_user_id);
        v_user_district := pkg_security.f_user_district(p_user_id);

        IF v_role_code <> 'ADMIN' AND NVL(v_user_district, -1) <> NVL(p_district_id, -2) THEN
            pkg_errors.raise_error(pkg_errors.c_outside_district);
        END IF;

        IF f_is_valid_coordinate(p_latitude, p_longitude) <> 'Y' THEN
            pkg_errors.raise_error(pkg_errors.c_invalid_coordinates);
        END IF;

        IF f_is_valid_install_year(p_install_year) <> 'Y' THEN
            pkg_errors.raise_error(pkg_errors.c_invalid_install_year);
        END IF;

        v_origin := UPPER(TRIM(NVL(p_data_origin, 'APP_SUBMISSION')));
        IF v_origin NOT IN ('APP_SUBMISSION', 'TEST_DATA') THEN
            pkg_errors.raise_error(pkg_errors.c_imported_row_locked, 'App cannot create WPDX_IMPORT rows');
        END IF;

        SELECT status_id INTO v_unknown_id FROM functionality_status WHERE code = 'UNKNOWN';
        SELECT status_id INTO v_func_id FROM functionality_status WHERE code = 'FUNCTIONAL';

        v_source_code := 'APP-' || SUBSTR(RAWTOHEX(SYS_GUID()), 1, 12);

        INSERT INTO water_point (
            source_code,
            source_id,
            district_id,
            type_id,
            imported_status_id,
            reported_status_id,
            point_name,
            install_year,
            latitude,
            longitude,
            data_origin,
            last_reported_at
        ) VALUES (
            v_source_code,
            NULL,
            p_district_id,
            p_type_id,
            v_unknown_id,
            v_func_id,
            NULLIF(TRIM(p_point_name), ''),
            p_install_year,
            ROUND(p_latitude, 6),
            ROUND(p_longitude, 6),
            v_origin,
            SYSTIMESTAMP
        )
        RETURNING point_id INTO p_point_id;
    END register_point;

    PROCEDURE set_reported_status(
        p_admin_id    IN NUMBER,
        p_point_id    IN NUMBER,
        p_status_code IN VARCHAR2,
        p_reason      IN VARCHAR2
    ) IS
        v_status_id functionality_status.status_id%TYPE;
        v_exists    NUMBER;
    BEGIN
        pkg_security.set_current_user(p_admin_id);
        pkg_security.assert_active(p_admin_id);
        pkg_security.assert_role(p_admin_id, 'ADMIN');

        IF p_reason IS NULL OR LENGTH(TRIM(p_reason)) < 5 THEN
            pkg_errors.raise_error(
                pkg_errors.c_missing_closing_note,
                'Admin status override requires a reason of at least 5 characters'
            );
        END IF;

        SELECT COUNT(*) INTO v_exists FROM water_point WHERE point_id = p_point_id;
        IF v_exists = 0 THEN
            pkg_errors.raise_error(pkg_errors.c_point_not_found);
        END IF;

        SELECT status_id
          INTO v_status_id
          FROM functionality_status
         WHERE code = UPPER(TRIM(p_status_code));

        begin_status_sync;
        g_last_status_reason := SUBSTR(TRIM(p_reason), 1, 300);

        UPDATE water_point
           SET reported_status_id = v_status_id,
               last_reported_at   = SYSTIMESTAMP
         WHERE point_id = p_point_id;

        end_status_sync;
    EXCEPTION
        WHEN OTHERS THEN
            end_status_sync;
            RAISE;
    END set_reported_status;
END pkg_points;
/

CREATE OR REPLACE PACKAGE pkg_requests AS
    FUNCTION f_open_request_count(p_point_id IN NUMBER) RETURN NUMBER;

    PROCEDURE open_request(
        p_user_id     IN  NUMBER,
        p_point_id    IN  NUMBER,
        p_description IN  VARCHAR2,
        p_data_origin IN  VARCHAR2 DEFAULT 'APP_SUBMISSION',
        p_request_id  OUT NUMBER
    );

    PROCEDURE assign_technician(
        p_actor_id      IN NUMBER,
        p_request_id    IN NUMBER,
        p_technician_id IN NUMBER
    );

    PROCEDURE close_request(
        p_technician_id IN NUMBER,
        p_request_id    IN NUMBER,
        p_closing_note  IN VARCHAR2
    );

    PROCEDURE resolve_alert(
        p_user_id  IN NUMBER,
        p_alert_id IN NUMBER
    );
END pkg_requests;
/

CREATE OR REPLACE PACKAGE BODY pkg_requests AS
    c_min_desc_len CONSTANT PLS_INTEGER := 10;

    FUNCTION f_open_request_count(p_point_id IN NUMBER) RETURN NUMBER IS
        v_cnt NUMBER;
    BEGIN
        SELECT COUNT(*)
          INTO v_cnt
          FROM maintenance_request
         WHERE point_id = p_point_id
           AND status IN ('OPEN', 'ASSIGNED');
        RETURN v_cnt;
    END f_open_request_count;

    PROCEDURE open_request(
        p_user_id     IN  NUMBER,
        p_point_id    IN  NUMBER,
        p_description IN  VARCHAR2,
        p_data_origin IN  VARCHAR2 DEFAULT 'APP_SUBMISSION',
        p_request_id  OUT NUMBER
    ) IS
        v_role_code      VARCHAR2(30);
        v_user_district  NUMBER;
        v_point_district NUMBER;
        v_origin         VARCHAR2(20);
    BEGIN
        pkg_security.set_current_user(p_user_id);
        pkg_security.assert_active(p_user_id);
        pkg_security.assert_role(p_user_id, 'CITIZEN,ADMIN');

        BEGIN
            SELECT district_id
              INTO v_point_district
              FROM water_point
             WHERE point_id = p_point_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pkg_errors.raise_error(pkg_errors.c_point_not_found);
        END;

        v_role_code     := pkg_security.f_role_code(p_user_id);
        v_user_district := pkg_security.f_user_district(p_user_id);

        IF v_role_code = 'CITIZEN' AND NVL(v_user_district, -1) <> v_point_district THEN
            pkg_errors.raise_error(pkg_errors.c_outside_district);
        END IF;

        IF f_open_request_count(p_point_id) > 0 THEN
            pkg_errors.raise_error(pkg_errors.c_open_request_exists);
        END IF;

        IF p_description IS NULL OR LENGTH(TRIM(p_description)) < c_min_desc_len THEN
            pkg_errors.raise_error(
                pkg_errors.c_missing_closing_note,
                'Fault description must be at least ' || c_min_desc_len || ' characters'
            );
        END IF;

        v_origin := UPPER(TRIM(NVL(p_data_origin, 'APP_SUBMISSION')));
        IF v_origin NOT IN ('APP_SUBMISSION', 'TEST_DATA') THEN
            v_origin := 'APP_SUBMISSION';
        END IF;

        INSERT INTO maintenance_request (
            point_id, opened_by, description, status, data_origin, opened_at
        ) VALUES (
            p_point_id, p_user_id, TRIM(p_description), 'OPEN', v_origin, SYSTIMESTAMP
        )
        RETURNING request_id INTO p_request_id;
    END open_request;

    PROCEDURE assign_technician(
        p_actor_id      IN NUMBER,
        p_request_id    IN NUMBER,
        p_technician_id IN NUMBER
    ) IS
        v_actor_district NUMBER;
        v_tech_district  NUMBER;
        v_tech_role      VARCHAR2(30);
        v_point_district NUMBER;
        v_req_status     maintenance_request.status%TYPE;
    BEGIN
        pkg_security.set_current_user(p_actor_id);
        pkg_security.assert_active(p_actor_id);
        pkg_security.assert_role(p_actor_id, 'TECHNICIAN');

        BEGIN
            SELECT r.status, wp.district_id
              INTO v_req_status, v_point_district
              FROM maintenance_request r
              JOIN water_point wp ON wp.point_id = r.point_id
             WHERE r.request_id = p_request_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pkg_errors.raise_error(pkg_errors.c_request_not_open);
        END;

        IF v_req_status NOT IN ('OPEN', 'ASSIGNED') THEN
            pkg_errors.raise_error(pkg_errors.c_request_not_open);
        END IF;

        v_actor_district := pkg_security.f_user_district(p_actor_id);
        IF NVL(v_actor_district, -1) <> v_point_district THEN
            pkg_errors.raise_error(pkg_errors.c_outside_district);
        END IF;

        pkg_security.assert_active(p_technician_id);
        v_tech_role := pkg_security.f_role_code(p_technician_id);
        IF v_tech_role <> 'TECHNICIAN' THEN
            pkg_errors.raise_error(pkg_errors.c_wrong_role);
        END IF;

        v_tech_district := pkg_security.f_user_district(p_technician_id);
        IF NVL(v_tech_district, -1) <> v_point_district THEN
            pkg_errors.raise_error(pkg_errors.c_outside_district);
        END IF;

        UPDATE assignment
           SET is_active = 'N'
         WHERE request_id = p_request_id
           AND is_active = 'Y';

        INSERT INTO assignment (
            request_id, technician_id, assigned_by, is_active, assigned_at
        ) VALUES (
            p_request_id, p_technician_id, p_actor_id, 'Y', SYSTIMESTAMP
        );

        UPDATE maintenance_request
           SET status = 'ASSIGNED'
         WHERE request_id = p_request_id;
    END assign_technician;

    PROCEDURE close_request(
        p_technician_id IN NUMBER,
        p_request_id    IN NUMBER,
        p_closing_note  IN VARCHAR2
    ) IS
        v_tech_district  NUMBER;
        v_point_district NUMBER;
        v_req_status     maintenance_request.status%TYPE;
    BEGIN
        pkg_security.set_current_user(p_technician_id);
        pkg_security.assert_active(p_technician_id);
        pkg_security.assert_role(p_technician_id, 'TECHNICIAN');

        IF p_closing_note IS NULL OR LENGTH(TRIM(p_closing_note)) < 10 THEN
            pkg_errors.raise_error(pkg_errors.c_missing_closing_note);
        END IF;

        BEGIN
            SELECT r.status, wp.district_id
              INTO v_req_status, v_point_district
              FROM maintenance_request r
              JOIN water_point wp ON wp.point_id = r.point_id
             WHERE r.request_id = p_request_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                pkg_errors.raise_error(pkg_errors.c_request_not_open);
        END;

        IF v_req_status NOT IN ('OPEN', 'ASSIGNED') THEN
            pkg_errors.raise_error(pkg_errors.c_request_not_open);
        END IF;

        v_tech_district := pkg_security.f_user_district(p_technician_id);
        IF NVL(v_tech_district, -1) <> v_point_district THEN
            pkg_errors.raise_error(pkg_errors.c_outside_district);
        END IF;

        INSERT INTO closure (
            request_id, closed_by, closing_note, closed_at
        ) VALUES (
            p_request_id, p_technician_id, TRIM(p_closing_note), SYSTIMESTAMP
        );

        UPDATE assignment
           SET is_active = 'N'
         WHERE request_id = p_request_id
           AND is_active = 'Y';

        UPDATE maintenance_request
           SET status    = 'CLOSED',
               closed_at = SYSTIMESTAMP
         WHERE request_id = p_request_id;
    END close_request;

    PROCEDURE resolve_alert(
        p_user_id  IN NUMBER,
        p_alert_id IN NUMBER
    ) IS
        v_role_code      VARCHAR2(30);
        v_user_district  NUMBER;
        v_point_district NUMBER;
    BEGIN
        pkg_security.set_current_user(p_user_id);
        pkg_security.assert_active(p_user_id);
        pkg_security.assert_role(p_user_id, 'TECHNICIAN,ADMIN');

        SELECT wp.district_id
          INTO v_point_district
          FROM alert a
          JOIN water_point wp ON wp.point_id = a.point_id
         WHERE a.alert_id = p_alert_id;

        v_role_code     := pkg_security.f_role_code(p_user_id);
        v_user_district := pkg_security.f_user_district(p_user_id);

        IF v_role_code = 'TECHNICIAN' AND NVL(v_user_district, -1) <> v_point_district THEN
            pkg_errors.raise_error(pkg_errors.c_outside_district);
        END IF;

        UPDATE alert
           SET is_resolved = 'Y',
               resolved_by = p_user_id,
               resolved_at = SYSTIMESTAMP
         WHERE alert_id = p_alert_id
           AND is_resolved = 'N';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            pkg_errors.raise_error(pkg_errors.c_point_not_found, 'Alert does not exist');
    END resolve_alert;
END pkg_requests;
/

GRANT EXECUTE ON pkg_points TO aquatrack_app;
GRANT EXECUTE ON pkg_requests TO aquatrack_app;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN ('PKG_POINTS', 'PKG_REQUESTS')
ORDER BY object_name, object_type;

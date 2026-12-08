SET DEFINE OFF;
-- ============================================================================
-- FILE: sql/05_driver_portal_pkg.sql
-- PROJECT: Rwanda Electric Vehicle Station & Energy Management System
-- STUDENT: Cynthia Uwase (29582) | COURSE: INSY 8311
-- DESCRIPTION: Driver Onboarding & Nearest Station Finder Package
-- ============================================================================

CREATE OR REPLACE PACKAGE pkg_driver_portal AS
    PROCEDURE register_or_login_driver(
        p_full_name      IN  VARCHAR2,
        p_email          IN  VARCHAR2,
        p_phone_rw       IN  VARCHAR2,
        p_plate_number   IN  VARCHAR2,
        p_vehicle_model  IN  VARCHAR2,
        p_vehicle_type   IN  VARCHAR2,
        p_user_id        OUT NUMBER,
        p_vehicle_id     OUT NUMBER,
        p_wallet_rwf     OUT NUMBER
    );

    PROCEDURE get_nearest_stations(
        p_district_name  IN  VARCHAR2,
        p_cursor         OUT SYS_REFCURSOR
    );
END pkg_driver_portal;
/

CREATE OR REPLACE PACKAGE BODY pkg_driver_portal AS

    PROCEDURE register_or_login_driver(
        p_full_name      IN  VARCHAR2,
        p_email          IN  VARCHAR2,
        p_phone_rw       IN  VARCHAR2,
        p_plate_number   IN  VARCHAR2,
        p_vehicle_model  IN  VARCHAR2,
        p_vehicle_type   IN  VARCHAR2,
        p_user_id        OUT NUMBER,
        p_vehicle_id     OUT NUMBER,
        p_wallet_rwf     OUT NUMBER
    ) IS
        v_driver_role_id NUMBER;
        v_clean_email    VARCHAR2(120);
        v_clean_plate    VARCHAR2(30);
        v_next_user_id   NUMBER;
    BEGIN
        IF TRIM(p_full_name) IS NULL OR TRIM(p_email) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20030, 'Full name and email are required.');
        END IF;

        v_clean_email := LOWER(TRIM(p_email));
        v_clean_plate := UPPER(NVL(TRIM(p_plate_number), 'RAE ' || TRUNC(DBMS_RANDOM.VALUE(100, 999)) || 'K'));

        SELECT role_id INTO v_driver_role_id FROM roles WHERE role_code = 'DRIVER';

        -- Check if driver already exists by email
        BEGIN
            SELECT user_id, wallet_balance_rwf
            INTO p_user_id, p_wallet_rwf
            FROM users
            WHERE LOWER(email) = v_clean_email;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                SELECT NVL(MAX(user_id), 10000) + 1 INTO v_next_user_id FROM users;
                p_user_id    := v_next_user_id;
                p_wallet_rwf := 25000.00;

                INSERT INTO users (
                    user_id, role_id, full_name, email, phone_rw, wallet_balance_rwf, account_status
                ) VALUES (
                    p_user_id,
                    v_driver_role_id,
                    TRIM(p_full_name),
                    v_clean_email,
                    NVL(TRIM(p_phone_rw), '+250788000099'),
                    p_wallet_rwf,
                    'ACTIVE'
                );

                INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
                VALUES (p_user_id, 'USERS', TO_CHAR(p_user_id), 'REGISTER_DRIVER', NULL, 'New EV Driver: ' || TRIM(p_full_name));
        END;

        -- Retrieve or create vehicle for this driver
        BEGIN
            SELECT MIN(vehicle_id)
            INTO p_vehicle_id
            FROM vehicles
            WHERE owner_id = p_user_id;

            IF p_vehicle_id IS NULL THEN
                RAISE NO_DATA_FOUND;
            END IF;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                INSERT INTO vehicles (
                    owner_id, plate_number, vehicle_model, vehicle_type, battery_capacity_kwh
                ) VALUES (
                    p_user_id,
                    v_clean_plate,
                    NVL(TRIM(p_vehicle_model), 'BYD Atto 3'),
                    CASE WHEN UPPER(p_vehicle_type) = 'MOTO' THEN 'MOTO' ELSE 'CAR' END,
                    CASE WHEN UPPER(p_vehicle_type) = 'MOTO' THEN 4.50 ELSE 64.00 END
                )
                RETURNING vehicle_id INTO p_vehicle_id;
        END;

        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END register_or_login_driver;

    PROCEDURE get_nearest_stations(
        p_district_name  IN  VARCHAR2,
        p_cursor         OUT SYS_REFCURSOR
    ) IS
    BEGIN
        OPEN p_cursor FOR
            SELECT
                s.station_id,
                s.station_name,
                d.district_name,
                d.province,
                s.location_category,
                s.max_capacity_kw,
                NVL(s.current_load_kw, 0) AS current_load_kw,
                ROUND((NVL(s.current_load_kw, 0) / NULLIF(s.max_capacity_kw, 0)) * 100, 1) AS load_pct,
                COUNT(c.charger_id) AS total_chargers,
                SUM(CASE WHEN c.charger_status = 'AVAILABLE' THEN 1 ELSE 0 END) AS available_chargers,
                CASE
                    WHEN UPPER(d.district_name) = UPPER(TRIM(p_district_name)) THEN '0.8 km (In Your District)'
                    WHEN d.province = 'Kigali City' THEN '4.2 km (Kigali Metro)'
                    ELSE '18.5 km (Regional Hub)'
                END AS estimated_distance,
                CASE
                    WHEN UPPER(d.district_name) = UPPER(TRIM(p_district_name)) THEN 1
                    ELSE 2
                END AS proximity_rank
            FROM stations s
            JOIN districts d ON d.district_id = s.district_id
            LEFT JOIN chargers c ON c.station_id = s.station_id
            WHERE s.station_status = 'ONLINE'
            GROUP BY
                s.station_id, s.station_name, d.district_name, d.province,
                s.location_category, s.max_capacity_kw, s.current_load_kw
            ORDER BY proximity_rank ASC, available_chargers DESC, s.station_name ASC;
    END get_nearest_stations;

END pkg_driver_portal;
/
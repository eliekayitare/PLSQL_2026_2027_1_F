SET DEFINE OFF;
-- ============================================================================
-- FILE: sql/06_proposal_rules_pkg.sql
-- PROJECT: Rwanda Electric Vehicle Station & Energy Management System
-- STUDENT: Cynthia Uwase (29582) | COURSE: INSY 8311
-- DESCRIPTION: Enforces all 3 Proposal Roles (Rider/Driver, Station Operator,
--              Admin) and all 6 Proposal Business Rules inside Oracle PL/SQL.
-- ============================================================================

CREATE OR REPLACE PACKAGE pkg_rwandaev_portal AS
    -- ROLE 1: RIDER / DRIVER
    PROCEDURE register_or_login_driver(
        p_full_name      IN  VARCHAR2,
        p_email          IN  VARCHAR2,
        p_phone_rw       IN  VARCHAR2,
        p_plate_number   IN  VARCHAR2,
        p_vehicle_model  IN  VARCHAR2,
        p_vehicle_type   IN  VARCHAR2,
        p_user_id        OUT NUMBER,
        p_vehicle_id     OUT NUMBER,
        p_wallet_rwf     OUT NUMBER,
        p_account_status OUT VARCHAR2
    );

    PROCEDURE get_nearest_stations(
        p_district_name  IN  VARCHAR2,
        p_cursor         OUT SYS_REFCURSOR
    );

    PROCEDURE book_charging_slot(
        p_user_id         IN  NUMBER,
        p_vehicle_id      IN  NUMBER,
        p_charger_id      IN  NUMBER,
        p_slot_start      IN  TIMESTAMP,
        p_duration_mins   IN  NUMBER,
        p_session_id      OUT NUMBER
    );

    PROCEDURE cancel_booking(
        p_session_id      IN  NUMBER,
        p_minutes_past    IN  NUMBER,
        p_penalty_charged OUT NUMBER
    );

    PROCEDURE complete_session_with_peak_rule(
        p_session_id      IN  NUMBER,
        p_energy_kwh      IN  NUMBER,
        p_is_peak_hour    IN  NUMBER,
        p_total_billed    OUT NUMBER
    );

    PROCEDURE get_driver_history(
        p_user_id         IN  NUMBER,
        p_cursor          OUT SYS_REFCURSOR
    );

    -- ROLE 2: STATION OPERATOR
    PROCEDURE update_station_status(
        p_operator_id     IN  NUMBER,
        p_station_id      IN  NUMBER,
        p_new_status      IN  VARCHAR2
    );

    PROCEDURE update_dock_status(
        p_operator_id     IN  NUMBER,
        p_charger_id      IN  NUMBER,
        p_new_status      IN  VARCHAR2
    );

    PROCEDURE log_maintenance_event(
        p_operator_id     IN  NUMBER,
        p_charger_id      IN  NUMBER,
        p_category        IN  VARCHAR2,
        p_description     IN  VARCHAR2
    );

    -- ROLE 3: ADMIN
    PROCEDURE update_user_account_status(
        p_admin_id        IN  NUMBER,
        p_target_user_id  IN  NUMBER,
        p_new_status      IN  VARCHAR2
    );

    PROCEDURE adjust_tariff_tier(
        p_admin_id        IN  NUMBER,
        p_tariff_id       IN  NUMBER,
        p_new_rate_rwf    IN  NUMBER,
        p_peak_multiplier IN  NUMBER
    );
END pkg_rwandaev_portal;
/

CREATE OR REPLACE PACKAGE BODY pkg_rwandaev_portal AS

    -- ========================================================================
    -- ROLE 1: RIDER / DRIVER PROCEDURES
    -- ========================================================================
    PROCEDURE register_or_login_driver(
        p_full_name      IN  VARCHAR2,
        p_email          IN  VARCHAR2,
        p_phone_rw       IN  VARCHAR2,
        p_plate_number   IN  VARCHAR2,
        p_vehicle_model  IN  VARCHAR2,
        p_vehicle_type   IN  VARCHAR2,
        p_user_id        OUT NUMBER,
        p_vehicle_id     OUT NUMBER,
        p_wallet_rwf     OUT NUMBER,
        p_account_status OUT VARCHAR2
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

        BEGIN
            SELECT user_id, wallet_balance_rwf, account_status
            INTO p_user_id, p_wallet_rwf, p_account_status
            FROM users
            WHERE LOWER(email) = v_clean_email;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                SELECT NVL(MAX(user_id), 10000) + 1 INTO v_next_user_id FROM users;
                p_user_id        := v_next_user_id;
                p_wallet_rwf     := 25000.00;
                p_account_status := 'ACTIVE';

                INSERT INTO users (
                    user_id, role_id, full_name, email, phone_rw, wallet_balance_rwf, account_status
                ) VALUES (
                    p_user_id, v_driver_role_id, TRIM(p_full_name), v_clean_email,
                    NVL(TRIM(p_phone_rw), '+250788000099'), p_wallet_rwf, p_account_status
                );

                INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
                VALUES (p_user_id, 'USERS', TO_CHAR(p_user_id), 'REGISTER_DRIVER', NULL, 'New Rider: ' || TRIM(p_full_name));
        END;

        BEGIN
            SELECT MIN(vehicle_id) INTO p_vehicle_id FROM vehicles WHERE owner_id = p_user_id;
            IF p_vehicle_id IS NULL THEN RAISE NO_DATA_FOUND; END IF;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                INSERT INTO vehicles (
                    owner_id, plate_number, vehicle_model, vehicle_type, battery_capacity_kwh
                ) VALUES (
                    p_user_id, v_clean_plate, NVL(TRIM(p_vehicle_model), 'BYD Atto 3'),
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
                s.station_status,
                s.max_capacity_kw,
                NVL(s.current_load_kw, 0) AS current_load_kw,
                ROUND((NVL(s.current_load_kw, 0) / NULLIF(s.max_capacity_kw, 0)) * 100, 1) AS load_pct,
                COUNT(c.charger_id) AS total_docks,
                SUM(CASE WHEN c.charger_status = 'AVAILABLE' THEN 1 ELSE 0 END) AS available_docks,
                CASE
                    WHEN UPPER(d.district_name) = UPPER(TRIM(p_district_name)) THEN '0.8 km (In District)'
                    WHEN d.province = 'Kigali City' THEN '4.2 km (Kigali Metro)'
                    ELSE '18.5 km (Regional Hub)'
                END AS estimated_distance,
                CASE WHEN UPPER(d.district_name) = UPPER(TRIM(p_district_name)) THEN 1 ELSE 2 END AS proximity_rank
            FROM stations s
            JOIN districts d ON d.district_id = s.district_id
            LEFT JOIN chargers c ON c.station_id = s.station_id
            GROUP BY
                s.station_id, s.station_name, d.district_name, d.province,
                s.station_status, s.max_capacity_kw, s.current_load_kw
            ORDER BY proximity_rank ASC, available_docks DESC, s.station_name ASC;
    END get_nearest_stations;

    PROCEDURE book_charging_slot(
        p_user_id         IN  NUMBER,
        p_vehicle_id      IN  NUMBER,
        p_charger_id      IN  NUMBER,
        p_slot_start      IN  TIMESTAMP,
        p_duration_mins   IN  NUMBER,
        p_session_id      OUT NUMBER
    ) IS
        v_balance         NUMBER;
        v_acc_status      VARCHAR2(20);
        v_charger_status  VARCHAR2(20);
        v_station_id      NUMBER;
        v_station_status  VARCHAR2(20);
        v_power_kw        NUMBER;
        v_cur_load        NUMBER;
        v_max_cap         NUMBER;
        v_overlap_count   NUMBER;
        v_tariff_id       NUMBER;
        v_slot_end        TIMESTAMP;
    BEGIN
        v_slot_end := p_slot_start + NUMTODSINTERVAL(NVL(p_duration_mins, 60), 'MINUTE');

        -- BUSINESS RULE 1 & 2: Check Account Status & Minimum 1,000 RWF Balance
        SELECT wallet_balance_rwf, account_status
        INTO v_balance, v_acc_status
        FROM users
        WHERE user_id = p_user_id;

        IF v_acc_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20032, 'Business Rule 2 Violation: Inactive or suspended user account cannot initiate a charging session.');
        END IF;

        IF v_balance < 1000 THEN
            RAISE_APPLICATION_ERROR(-20031, 'Business Rule 1 Violation: Rider cannot book a charging slot because wallet balance (' || v_balance || ' RWF) is below 1,000 RWF.');
        END IF;

        -- Check station & charger status
        SELECT c.charger_status, c.station_id, c.power_rating_kw, s.station_status, NVL(s.current_load_kw, 0), s.max_capacity_kw
        INTO v_charger_status, v_station_id, v_power_kw, v_station_status, v_cur_load, v_max_cap
        FROM chargers c
        JOIN stations s ON s.station_id = c.station_id
        WHERE c.charger_id = p_charger_id;

        IF v_station_status <> 'ONLINE' OR v_charger_status <> 'AVAILABLE' THEN
            RAISE_APPLICATION_ERROR(-20034, 'Selected dock or station is currently unavailable or under MAINTENANCE.');
        END IF;

        -- BUSINESS RULE 3: Prevent Double-Booking for Overlapping Time Slots
        SELECT COUNT(*)
        INTO v_overlap_count
        FROM charging_sessions
        WHERE charger_id = p_charger_id
          AND session_status = 'IN_PROGRESS'
          AND p_slot_start < NVL(end_time, start_time + INTERVAL '60' MINUTE)
          AND v_slot_end   > start_time;

        IF v_overlap_count > 0 THEN
            RAISE_APPLICATION_ERROR(-20033, 'Business Rule 3 Violation: Charging dock cannot be double-booked for overlapping time slots.');
        END IF;

        -- BUSINESS RULE 4: Transformer Max Capacity Check
        IF (v_cur_load + v_power_kw) > v_max_cap THEN
            RAISE_APPLICATION_ERROR(-20010, 'Business Rule 4 Violation: Adding ' || v_power_kw || ' kW exceeds station transformer max capacity (' || v_max_cap || ' kW).');
        END IF;

        SELECT MIN(tariff_id) INTO v_tariff_id FROM tariff_plans WHERE is_active = 'Y';

        INSERT INTO charging_sessions (
            user_id, vehicle_id, charger_id, tariff_id, order_created_at,
            start_time, end_time, energy_kwh, actual_payment_rwf, session_status
        ) VALUES (
            p_user_id, p_vehicle_id, p_charger_id, v_tariff_id, SYSTIMESTAMP,
            p_slot_start, v_slot_end, 0, 0, 'IN_PROGRESS'
        )
        RETURNING session_id INTO p_session_id;

        UPDATE stations
        SET current_load_kw = NVL(current_load_kw, 0) + v_power_kw
        WHERE station_id = v_station_id;

        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END book_charging_slot;

    -- BUSINESS RULE 5: Late Cancellation Penalty (> 15 minutes past start time)
    PROCEDURE cancel_booking(
        p_session_id      IN  NUMBER,
        p_minutes_past    IN  NUMBER,
        p_penalty_charged OUT NUMBER
    ) IS
        v_user_id    NUMBER;
        v_charger_id NUMBER;
        v_station_id NUMBER;
        v_power_kw   NUMBER;
    BEGIN
        SELECT cs.user_id, cs.charger_id, c.station_id, c.power_rating_kw
        INTO v_user_id, v_charger_id, v_station_id, v_power_kw
        FROM charging_sessions cs
        JOIN chargers c ON c.charger_id = cs.charger_id
        WHERE cs.session_id = p_session_id
          AND cs.session_status = 'IN_PROGRESS';

        IF NVL(p_minutes_past, 0) > 15 THEN
            p_penalty_charged := 500.00;
            UPDATE users
            SET wallet_balance_rwf = GREATEST(0, wallet_balance_rwf - p_penalty_charged)
            WHERE user_id = v_user_id;
        ELSE
            p_penalty_charged := 0;
        END IF;

        UPDATE charging_sessions
        SET session_status     = 'ABORTED',
            end_time           = SYSTIMESTAMP,
            actual_payment_rwf = p_penalty_charged
        WHERE session_id = p_session_id;

        UPDATE chargers SET charger_status = 'AVAILABLE' WHERE charger_id = v_charger_id;
        UPDATE stations SET current_load_kw = GREATEST(0, NVL(current_load_kw, 0) - v_power_kw) WHERE station_id = v_station_id;

        INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
        VALUES (v_user_id, 'CHARGING_SESSIONS', TO_CHAR(p_session_id), 'CANCEL_BOOKING',
                'Minutes past start: ' || p_minutes_past, 'Penalty charged: ' || p_penalty_charged || ' RWF');

        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END cancel_booking;

    -- BUSINESS RULE 6: Automatic +20% Peak Hour Surcharge (6:00 PM - 9:00 PM)
    PROCEDURE complete_session_with_peak_rule(
        p_session_id      IN  NUMBER,
        p_energy_kwh      IN  NUMBER,
        p_is_peak_hour    IN  NUMBER,
        p_total_billed    OUT NUMBER
    ) IS
        v_user_id       NUMBER;
        v_charger_id    NUMBER;
        v_station_id    NUMBER;
        v_power_kw      NUMBER;
        v_tariff_id     NUMBER;
        v_base_rate     NUMBER;
        v_service_fee   NUMBER;
        v_multiplier    NUMBER := 1.00;
    BEGIN
        SELECT cs.user_id, cs.charger_id, cs.tariff_id, c.station_id, c.power_rating_kw
        INTO v_user_id, v_charger_id, v_tariff_id, v_station_id, v_power_kw
        FROM charging_sessions cs
        JOIN chargers c ON c.charger_id = cs.charger_id
        WHERE cs.session_id = p_session_id;

        SELECT base_rate_rwf_kwh, NVL(service_fee_rwf, 0)
        INTO v_base_rate, v_service_fee
        FROM tariff_plans
        WHERE tariff_id = v_tariff_id;

        IF p_is_peak_hour = 1 OR EXTRACT(HOUR FROM SYSTIMESTAMP) BETWEEN 18 AND 20 THEN
            v_multiplier := 1.20;
        END IF;

        p_total_billed := ROUND(((p_energy_kwh * v_base_rate) + v_service_fee) * v_multiplier, 2);

        UPDATE charging_sessions
        SET end_time           = SYSTIMESTAMP,
            energy_kwh         = p_energy_kwh,
            actual_payment_rwf = p_total_billed,
            session_status     = 'COMPLETED'
        WHERE session_id = p_session_id;

        UPDATE users
        SET wallet_balance_rwf = GREATEST(0, wallet_balance_rwf - p_total_billed)
        WHERE user_id = v_user_id;

        UPDATE stations
        SET current_load_kw = GREATEST(0, NVL(current_load_kw, 0) - v_power_kw)
        WHERE station_id = v_station_id;

        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END complete_session_with_peak_rule;

    PROCEDURE get_driver_history(
        p_user_id         IN  NUMBER,
        p_cursor          OUT SYS_REFCURSOR
    ) IS
    BEGIN
        OPEN p_cursor FOR
            SELECT
                cs.session_id,
                s.station_name,
                c.charger_code,
                cs.start_time,
                cs.energy_kwh,
                cs.actual_payment_rwf,
                cs.session_status
            FROM charging_sessions cs
            JOIN chargers c ON c.charger_id = cs.charger_id
            JOIN stations s ON s.station_id = c.station_id
            WHERE cs.user_id = p_user_id
            ORDER BY cs.session_id DESC
            FETCH FIRST 15 ROWS ONLY;
    END get_driver_history;

    -- ========================================================================
    -- ROLE 2: STATION OPERATOR PROCEDURES
    -- ========================================================================
    PROCEDURE update_station_status(
        p_operator_id     IN  NUMBER,
        p_station_id      IN  NUMBER,
        p_new_status      IN  VARCHAR2
    ) IS
        v_old_status VARCHAR2(20);
    BEGIN
        SELECT station_status INTO v_old_status FROM stations WHERE station_id = p_station_id;

        UPDATE stations
        SET station_status = UPPER(TRIM(p_new_status))
        WHERE station_id = p_station_id;

        INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
        VALUES (p_operator_id, 'STATIONS', TO_CHAR(p_station_id), 'OP_STATION_STATUS', v_old_status, UPPER(TRIM(p_new_status)));

        COMMIT;
    END update_station_status;

    PROCEDURE update_dock_status(
        p_operator_id     IN  NUMBER,
        p_charger_id      IN  NUMBER,
        p_new_status      IN  VARCHAR2
    ) IS
        v_old_status VARCHAR2(20);
    BEGIN
        SELECT charger_status INTO v_old_status FROM chargers WHERE charger_id = p_charger_id;

        UPDATE chargers
        SET charger_status = UPPER(TRIM(p_new_status))
        WHERE charger_id = p_charger_id;

        INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
        VALUES (p_operator_id, 'CHARGERS', TO_CHAR(p_charger_id), 'OPERATOR_DOCK_STATUS', v_old_status, UPPER(TRIM(p_new_status)));

        COMMIT;
    END update_dock_status;

    PROCEDURE log_maintenance_event(
        p_operator_id     IN  NUMBER,
        p_charger_id      IN  NUMBER,
        p_category        IN  VARCHAR2,
        p_description     IN  VARCHAR2
    ) IS
    BEGIN
        INSERT INTO fault_incidents (
            charger_id, fault_category, is_charger_fault, resolution_status
        ) VALUES (
            p_charger_id, UPPER(TRIM(p_category)), 1, 'OPEN'
        );

        UPDATE chargers SET charger_status = 'FAULTY' WHERE charger_id = p_charger_id;

        INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
        VALUES (p_operator_id, 'FAULT_INCIDENTS', TO_CHAR(p_charger_id), 'LOG_MAINTENANCE', NULL, TRIM(p_description));

        COMMIT;
    END log_maintenance_event;

    -- ========================================================================
    -- ROLE 3: ADMIN PROCEDURES
    -- ========================================================================
    PROCEDURE update_user_account_status(
        p_admin_id        IN  NUMBER,
        p_target_user_id  IN  NUMBER,
        p_new_status      IN  VARCHAR2
    ) IS
        v_old_status VARCHAR2(20);
    BEGIN
        SELECT account_status INTO v_old_status FROM users WHERE user_id = p_target_user_id;

        UPDATE users
        SET account_status = UPPER(TRIM(p_new_status))
        WHERE user_id = p_target_user_id;

        INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
        VALUES (p_admin_id, 'USERS', TO_CHAR(p_target_user_id), 'ADMIN_USER_STATUS', v_old_status, UPPER(TRIM(p_new_status)));

        COMMIT;
    END update_user_account_status;

    PROCEDURE adjust_tariff_tier(
        p_admin_id        IN  NUMBER,
        p_tariff_id       IN  NUMBER,
        p_new_rate_rwf    IN  NUMBER,
        p_peak_multiplier IN  NUMBER
    ) IS
    BEGIN
        UPDATE tariff_plans
        SET base_rate_rwf_kwh = p_new_rate_rwf,
            peak_multiplier   = p_peak_multiplier
        WHERE tariff_id = p_tariff_id;

        COMMIT;
    END adjust_tariff_tier;

END pkg_rwandaev_portal;
/
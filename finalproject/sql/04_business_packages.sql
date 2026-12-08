SET DEFINE OFF;
-- ============================================================================
-- FILE: sql/04_business_packages.sql
-- PROJECT: Rwanda Electric Vehicle Station & Energy Management System
-- STUDENT: Cynthia Uwase (29582) | COURSE: INSY 8311
-- DESCRIPTION: Core PL/SQL Business Packages (Session Lifecycle, Billing,
--              Fault Management, and District KPI Analytics)
-- ============================================================================

-- ============================================================================
-- PACKAGE 1: PKG_STATION_OPERATIONS (Transactional Business Logic)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_station_operations AS
    c_min_wallet_rwf CONSTANT NUMBER := 2000.00;

    PROCEDURE start_charging_session(
        p_user_id    IN  NUMBER,
        p_vehicle_id IN  NUMBER,
        p_charger_id IN  NUMBER,
        p_session_id OUT NUMBER
    );

    PROCEDURE complete_charging_session(
        p_session_id    IN  NUMBER,
        p_energy_kwh    IN  NUMBER,
        p_is_full       IN  NUMBER DEFAULT 1,
        p_is_user_stop  IN  NUMBER DEFAULT 0,
        p_total_billed  OUT NUMBER
    );

    PROCEDURE resolve_fault_incident(
        p_incident_id     IN NUMBER,
        p_operator_id     IN NUMBER,
        p_resolution_note IN VARCHAR2
    );
END pkg_station_operations;
/

CREATE OR REPLACE PACKAGE BODY pkg_station_operations AS

    PROCEDURE start_charging_session(
        p_user_id    IN  NUMBER,
        p_vehicle_id IN  NUMBER,
        p_charger_id IN  NUMBER,
        p_session_id OUT NUMBER
    ) IS
        v_acct_status    users.account_status%TYPE;
        v_wallet_rwf     users.wallet_balance_rwf%TYPE;
        v_charger_status chargers.charger_status%TYPE;
        v_power_kw       chargers.power_rating_kw%TYPE;
        v_station_id     chargers.station_id%TYPE;
        v_station_status stations.station_status%TYPE;
        v_tariff_id      tariff_plans.tariff_id%TYPE;
    BEGIN
        -- 1. Validate EV Driver account & wallet balance
        SELECT account_status, wallet_balance_rwf
        INTO v_acct_status, v_wallet_rwf
        FROM users
        WHERE user_id = p_user_id
        FOR UPDATE;

        IF v_acct_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20020, 'User account ' || p_user_id || ' is not ACTIVE.');
        END IF;

        IF v_wallet_rwf < c_min_wallet_rwf THEN
            RAISE_APPLICATION_ERROR(-20021, 'Insufficient wallet balance (' || v_wallet_rwf || ' RWF). Minimum required: ' || c_min_wallet_rwf || ' RWF.');
        END IF;

        -- 2. Validate Charger & Parent Station
        SELECT c.charger_status, c.power_rating_kw, c.station_id, s.station_status
        INTO v_charger_status, v_power_kw, v_station_id, v_station_status
        FROM chargers c
        JOIN stations s ON s.station_id = c.station_id
        WHERE c.charger_id = p_charger_id
        FOR UPDATE OF c.charger_status, s.current_load_kw;

        IF v_station_status <> 'ONLINE' THEN
            RAISE_APPLICATION_ERROR(-20022, 'Station ' || v_station_id || ' is currently ' || v_station_status || '.');
        END IF;

        IF v_charger_status <> 'AVAILABLE' THEN
            RAISE_APPLICATION_ERROR(-20023, 'Charger ' || p_charger_id || ' is unavailable (Status: ' || v_charger_status || ').');
        END IF;

        -- 3. Reserve grid load on Station (fires trg_station_load_guard for 85% alert / 100% block)
        UPDATE stations
        SET current_load_kw = NVL(current_load_kw, 0) + v_power_kw
        WHERE station_id = v_station_id;

        -- 4. Select active tariff plan
        SELECT MIN(tariff_id) INTO v_tariff_id FROM tariff_plans WHERE is_active = 'Y';

        -- 5. Insert IN_PROGRESS session (fires trg_session_lifecycle -> marks charger OCCUPIED)
        INSERT INTO charging_sessions (
            user_id, vehicle_id, charger_id, tariff_id,
            order_created_at, start_time, energy_kwh,
            electricity_cost_rwf, service_charge_rwf,
            total_amount_rwf, actual_payment_rwf,
            is_full_charge, is_user_stop, session_status
        ) VALUES (
            p_user_id, p_vehicle_id, p_charger_id, v_tariff_id,
            SYSTIMESTAMP, SYSTIMESTAMP, 0,
            0, 0, 0, 0,
            0, 0, 'IN_PROGRESS'
        )
        RETURNING session_id INTO p_session_id;

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20024, 'Invalid User ID, Vehicle ID, or Charger ID supplied.');
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END start_charging_session;

    PROCEDURE complete_charging_session(
        p_session_id    IN  NUMBER,
        p_energy_kwh    IN  NUMBER,
        p_is_full       IN  NUMBER DEFAULT 1,
        p_is_user_stop  IN  NUMBER DEFAULT 0,
        p_total_billed  OUT NUMBER
    ) IS
        v_user_id        charging_sessions.user_id%TYPE;
        v_charger_id     charging_sessions.charger_id%TYPE;
        v_tariff_id      charging_sessions.tariff_id%TYPE;
        v_sess_status    charging_sessions.session_status%TYPE;
        v_start_time     charging_sessions.start_time%TYPE;
        v_base_rate      tariff_plans.base_rate_rwf_kwh%TYPE;
        v_svc_fee        tariff_plans.service_fee_rwf%TYPE;
        v_peak_mult      tariff_plans.peak_multiplier%TYPE;
        v_power_kw       chargers.power_rating_kw%TYPE;
        v_station_id     chargers.station_id%TYPE;
        v_start_hour     NUMBER;
        v_effective_rate NUMBER;
        v_elec_cost_rwf  NUMBER;
        v_end_cause      VARCHAR2(80);
    BEGIN
        IF p_energy_kwh IS NULL OR p_energy_kwh <= 0 THEN
            RAISE_APPLICATION_ERROR(-20025, 'Delivered energy (kWh) must be greater than zero.');
        END IF;

        -- 1. Lock active session
        SELECT user_id, charger_id, tariff_id, session_status, start_time
        INTO v_user_id, v_charger_id, v_tariff_id, v_sess_status, v_start_time
        FROM charging_sessions
        WHERE session_id = p_session_id
        FOR UPDATE;

        IF v_sess_status <> 'IN_PROGRESS' THEN
            RAISE_APPLICATION_ERROR(-20026, 'Session ' || p_session_id || ' is already ' || v_sess_status || '.');
        END IF;

        -- 2. Fetch tariff rates & apply Kigali evening peak multiplier (18:00 - 22:00)
        SELECT base_rate_rwf_kwh, service_fee_rwf, peak_multiplier
        INTO v_base_rate, v_svc_fee, v_peak_mult
        FROM tariff_plans
        WHERE tariff_id = v_tariff_id;

        v_start_hour := EXTRACT(HOUR FROM v_start_time);
        IF v_start_hour BETWEEN 18 AND 21 THEN
            v_effective_rate := v_base_rate * v_peak_mult;
        ELSE
            v_effective_rate := v_base_rate;
        END IF;

        v_elec_cost_rwf := ROUND(p_energy_kwh * v_effective_rate, 2);
        p_total_billed  := ROUND(v_elec_cost_rwf + v_svc_fee, 2);

        v_end_cause := CASE
            WHEN p_is_user_stop = 1 THEN 'User Manual Stop'
            WHEN p_is_full = 1      THEN 'Battery Full (100% SOC)'
            ELSE 'Normal Completion'
        END;

        -- 3. Deduct payment from driver wallet
        UPDATE users
        SET wallet_balance_rwf = wallet_balance_rwf - p_total_billed
        WHERE user_id = v_user_id;

        -- 4. Release station grid load
        SELECT station_id, power_rating_kw
        INTO v_station_id, v_power_kw
        FROM chargers
        WHERE charger_id = v_charger_id;

        UPDATE stations
        SET current_load_kw = GREATEST(0, NVL(current_load_kw, 0) - v_power_kw)
        WHERE station_id = v_station_id;

        -- 5. Complete session (fires trg_session_lifecycle -> marks charger AVAILABLE & audits)
        UPDATE charging_sessions
        SET end_time             = SYSTIMESTAMP,
            payment_time         = SYSTIMESTAMP,
            energy_kwh           = ROUND(p_energy_kwh, 3),
            electricity_cost_rwf = v_elec_cost_rwf,
            service_charge_rwf   = v_svc_fee,
            total_amount_rwf     = p_total_billed,
            actual_payment_rwf   = p_total_billed,
            end_cause            = v_end_cause,
            is_full_charge       = NVL(p_is_full, 1),
            is_user_stop         = NVL(p_is_user_stop, 0),
            session_status       = 'COMPLETED'
        WHERE session_id = p_session_id;

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20027, 'Session ID ' || p_session_id || ' not found.');
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END complete_charging_session;

    PROCEDURE resolve_fault_incident(
        p_incident_id     IN NUMBER,
        p_operator_id     IN NUMBER,
        p_resolution_note IN VARCHAR2
    ) IS
        v_charger_id NUMBER;
        v_status     VARCHAR2(20);
    BEGIN
        SELECT charger_id, resolution_status
        INTO v_charger_id, v_status
        FROM fault_incidents
        WHERE incident_id = p_incident_id
        FOR UPDATE;

        IF v_status = 'RESOLVED' THEN
            RAISE_APPLICATION_ERROR(-20028, 'Incident ' || p_incident_id || ' is already RESOLVED.');
        END IF;

        UPDATE fault_incidents
        SET resolution_status = 'RESOLVED',
            resolved_by       = p_operator_id,
            resolved_at       = SYSTIMESTAMP
        WHERE incident_id = p_incident_id;

        UPDATE chargers
        SET charger_status = 'AVAILABLE'
        WHERE charger_id = v_charger_id
          AND charger_status = 'FAULTY';

        INSERT INTO audit_history (performed_by, table_name, record_id, action_type, old_value, new_value)
        VALUES (p_operator_id, 'FAULT_INCIDENTS', TO_CHAR(p_incident_id), 'RESOLVE_FAULT', v_status, 'RESOLVED: ' || SUBSTR(p_resolution_note, 1, 200));

        COMMIT;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20029, 'Incident ID ' || p_incident_id || ' does not exist.');
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END resolve_fault_incident;

END pkg_station_operations;
/

-- ============================================================================
-- PACKAGE 2: PKG_ENERGY_ANALYTICS (Read-Only Reporting & KPI Functions)
-- ============================================================================
CREATE OR REPLACE PACKAGE pkg_energy_analytics AS
    FUNCTION get_station_load_pct(p_station_id IN NUMBER) RETURN NUMBER;
    FUNCTION calculate_session_bill_rwf(
        p_energy_kwh IN NUMBER,
        p_tariff_id  IN NUMBER,
        p_is_peak    IN VARCHAR2 DEFAULT 'N'
    ) RETURN NUMBER;

    PROCEDURE get_district_kpi_report(p_cursor OUT SYS_REFCURSOR);
END pkg_energy_analytics;
/

CREATE OR REPLACE PACKAGE BODY pkg_energy_analytics AS

    FUNCTION get_station_load_pct(p_station_id IN NUMBER) RETURN NUMBER IS
        v_pct NUMBER(6, 2);
    BEGIN
        SELECT ROUND((NVL(current_load_kw, 0) / NULLIF(max_capacity_kw, 0)) * 100, 2)
        INTO v_pct
        FROM stations
        WHERE station_id = p_station_id;

        RETURN NVL(v_pct, 0);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END get_station_load_pct;

    FUNCTION calculate_session_bill_rwf(
        p_energy_kwh IN NUMBER,
        p_tariff_id  IN NUMBER,
        p_is_peak    IN VARCHAR2 DEFAULT 'N'
    ) RETURN NUMBER IS
        v_base_rate NUMBER;
        v_svc_fee   NUMBER;
        v_peak_mult NUMBER;
        v_mult      NUMBER := 1.0;
    BEGIN
        SELECT base_rate_rwf_kwh, service_fee_rwf, peak_multiplier
        INTO v_base_rate, v_svc_fee, v_peak_mult
        FROM tariff_plans
        WHERE tariff_id = p_tariff_id;

        IF UPPER(NVL(p_is_peak, 'N')) = 'Y' THEN
            v_mult := v_peak_mult;
        END IF;

        RETURN ROUND((NVL(p_energy_kwh, 0) * v_base_rate * v_mult) + v_svc_fee, 2);
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN NULL;
    END calculate_session_bill_rwf;

    PROCEDURE get_district_kpi_report(p_cursor OUT SYS_REFCURSOR) IS
    BEGIN
        OPEN p_cursor FOR
            SELECT
                d.district_name,
                d.province,
                COUNT(DISTINCT s.station_id)                         AS total_stations,
                COUNT(DISTINCT cs.session_id)                        AS total_sessions,
                ROUND(NVL(SUM(cs.energy_kwh), 0), 2)                 AS total_energy_kwh,
                ROUND(NVL(SUM(cs.actual_payment_rwf), 0), 2)         AS total_revenue_rwf,
                ROUND(NVL(AVG(cs.energy_kwh), 0), 2)                 AS avg_session_kwh
            FROM districts d
            LEFT JOIN stations s           ON s.district_id = d.district_id
            LEFT JOIN chargers c           ON c.station_id = s.station_id
            LEFT JOIN charging_sessions cs ON cs.charger_id = c.charger_id
            GROUP BY d.district_name, d.province
            ORDER BY total_revenue_rwf DESC;
    END get_district_kpi_report;

END pkg_energy_analytics;
/
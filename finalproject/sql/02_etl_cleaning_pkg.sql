SET DEFINE OFF;
-- ============================================================================
-- FILE: sql/02_etl_cleaning_pkg.sql
-- PROJECT: Rwanda Electric Vehicle Station & Energy Management System
-- STUDENT: Cynthia Uwase (29582) | COURSE: INSY 8311
-- DESCRIPTION: PL/SQL ETL Cleaning Package using BULK COLLECT & FORALL
-- ============================================================================

CREATE OR REPLACE PACKAGE pkg_etl_cleaning AS
    c_yuan_to_rwf CONSTANT NUMBER := 190.00;
    PROCEDURE seed_reference_data;
    PROCEDURE run_etl_pipeline(p_batch_limit IN NUMBER DEFAULT 25000);
END pkg_etl_cleaning;
/

CREATE OR REPLACE PACKAGE BODY pkg_etl_cleaning AS

    FUNCTION safe_to_num(p_str IN VARCHAR2) RETURN NUMBER IS
    BEGIN
        IF p_str IS NULL OR TRIM(p_str) IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN TO_NUMBER(TRIM(p_str));
    EXCEPTION
        WHEN OTHERS THEN
            RETURN NULL;
    END safe_to_num;

    FUNCTION safe_to_ts(p_str IN VARCHAR2) RETURN TIMESTAMP IS
    BEGIN
        IF p_str IS NULL OR TRIM(p_str) IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN TO_TIMESTAMP(TRIM(p_str), 'YYYY-MM-DD HH24:MI:SS');
    EXCEPTION
        WHEN OTHERS THEN
            RETURN NULL;
    END safe_to_ts;

    FUNCTION normalize_flag(p_str IN VARCHAR2) RETURN NUMBER IS
        v_num NUMBER;
    BEGIN
        v_num := safe_to_num(p_str);
        IF v_num = 1 THEN
            RETURN 1;
        ELSE
            RETURN 0;
        END IF;
    END normalize_flag;

    PROCEDURE seed_reference_data IS
        v_driver_role_id   NUMBER;
        v_operator_role_id NUMBER;
        v_analyst_role_id  NUMBER;
        v_admin_role_id    NUMBER;
        v_default_dist_id  NUMBER;
    BEGIN
        -- 1. Seed ROLES
        MERGE INTO roles r
        USING (
            SELECT 'DRIVER'   AS code, 'EV Driver'        AS name, 'Standard EV owner initiating charging sessions' AS descr FROM dual UNION ALL
            SELECT 'OPERATOR' AS code, 'Station Operator' AS name, 'Manages station load, chargers, and faults'      AS descr FROM dual UNION ALL
            SELECT 'ANALYST'  AS code, 'Energy Analyst'   AS name, 'Analyzes energy demand, tariffs, and weather'   AS descr FROM dual UNION ALL
            SELECT 'ADMIN'    AS code, 'System Admin'     AS name, 'Full system governance, users, and audit access' AS descr FROM dual
        ) src
        ON (r.role_code = src.code)
        WHEN NOT MATCHED THEN
            INSERT (role_code, role_name, role_description)
            VALUES (src.code, src.name, src.descr);

        SELECT role_id INTO v_driver_role_id   FROM roles WHERE role_code = 'DRIVER';
        SELECT role_id INTO v_operator_role_id FROM roles WHERE role_code = 'OPERATOR';
        SELECT role_id INTO v_analyst_role_id  FROM roles WHERE role_code = 'ANALYST';
        SELECT role_id INTO v_admin_role_id    FROM roles WHERE role_code = 'ADMIN';

        -- 2. Seed Rwandan DISTRICTS mapped from distinct staging districts
        MERGE INTO districts d
        USING (
            SELECT DISTINCT
                NVL(TRIM(raw_district_name), 'Nyarugenge') AS src_code,
                CASE MOD(ORA_HASH(NVL(TRIM(raw_district_name), 'Nyarugenge')), 5)
                    WHEN 0 THEN 'Nyarugenge'
                    WHEN 1 THEN 'Gasabo'
                    WHEN 2 THEN 'Kicukiro'
                    WHEN 3 THEN 'Musanze'
                    ELSE 'Rubavu'
                END AS rw_district,
                CASE MOD(ORA_HASH(NVL(TRIM(raw_district_name), 'Nyarugenge')), 5)
                    WHEN 0 THEN 'Kigali City'
                    WHEN 1 THEN 'Kigali City'
                    WHEN 2 THEN 'Kigali City'
                    WHEN 3 THEN 'Northern Province'
                    ELSE 'Western Province'
                END AS rw_province
            FROM stg_charging_raw
        ) src
        ON (d.district_name = src.rw_district)
        WHEN NOT MATCHED THEN
            INSERT (district_name, province, source_district_code)
            VALUES (src.rw_district, src.rw_province, src.src_code);

        SELECT MIN(district_id) INTO v_default_dist_id FROM districts;

        -- 3. Seed TARIFF_PLANS
        MERGE INTO tariff_plans t
        USING (
            SELECT 'Standard Urban AC/DC' AS plan_name, 285.00 AS base_rate, 500.00 AS svc_fee, 1.20 AS peak_mult FROM dual UNION ALL
            SELECT 'Commercial Fast DC'     AS plan_name, 340.00 AS base_rate, 800.00 AS svc_fee, 1.25 AS peak_mult FROM dual
        ) src
        ON (t.plan_name = src.plan_name)
        WHEN NOT MATCHED THEN
            INSERT (plan_name, base_rate_rwf_kwh, service_fee_rwf, peak_multiplier, is_active)
            VALUES (src.plan_name, src.base_rate, src.svc_fee, src.peak_mult, 'Y');

        -- 4. Seed System Staff Accounts (using usr_id instead of reserved keyword uid)
        MERGE INTO users u
        USING (
            SELECT 9001 AS usr_id, v_admin_role_id    AS rid, 'Cynthia Uwase (Admin)'    AS fname, 'admin@rwandaev.rw'    AS mail, '+250788000001' AS phone, 500000 AS bal FROM dual UNION ALL
            SELECT 9002 AS usr_id, v_operator_role_id AS rid, 'Jean Bosco (Operator)'    AS fname, 'operator@rwandaev.rw' AS mail, '+250788000002' AS phone, 100000 AS bal FROM dual UNION ALL
            SELECT 9003 AS usr_id, v_analyst_role_id  AS rid, 'Alice Mukamana (Analyst)' AS fname, 'analyst@rwandaev.rw'  AS mail, '+250788000003' AS phone, 100000 AS bal FROM dual
        ) src
        ON (u.user_id = src.usr_id)
        WHEN NOT MATCHED THEN
            INSERT (user_id, role_id, full_name, email, phone_rw, wallet_balance_rwf, account_status)
            VALUES (src.usr_id, src.rid, src.fname, src.mail, src.phone, src.bal, 'ACTIVE');

        -- 5. Seed EV Drivers from distinct numeric RAW_USER_ID
        MERGE INTO users u
        USING (
            SELECT DISTINCT TRUNC(TO_NUMBER(TRIM(raw_user_id) DEFAULT NULL ON CONVERSION ERROR)) AS usr_id
            FROM stg_charging_raw
            WHERE TO_NUMBER(TRIM(raw_user_id) DEFAULT NULL ON CONVERSION ERROR) IS NOT NULL
              AND TRUNC(TO_NUMBER(TRIM(raw_user_id) DEFAULT NULL ON CONVERSION ERROR)) > 0
        ) src
        ON (u.user_id = src.usr_id)
        WHEN NOT MATCHED THEN
            INSERT (user_id, role_id, full_name, email, phone_rw, wallet_balance_rwf, account_status)
            VALUES (
                src.usr_id,
                v_driver_role_id,
                'EV Driver #' || src.usr_id,
                'driver' || src.usr_id || '@rwandaev.rw',
                '+25078' || LPAD(MOD(src.usr_id, 10000000), 7, '0'),
                25000.00,
                'ACTIVE'
            );

        -- 6. Seed Default EV Vehicles for each Driver
        MERGE INTO vehicles v
        USING (
            SELECT user_id FROM users WHERE role_id = v_driver_role_id
        ) src
        ON (v.owner_id = src.user_id)
        WHEN NOT MATCHED THEN
            INSERT (owner_id, plate_number, vehicle_model, vehicle_type, battery_capacity_kwh)
            VALUES (
                src.user_id,
                'RAE ' || LPAD(MOD(src.user_id, 999), 3, '0') || CHR(65 + MOD(src.user_id, 26)),
                CASE MOD(src.user_id, 4)
                    WHEN 0 THEN 'BYD Atto 3'
                    WHEN 1 THEN 'Volkswagen ID.4'
                    WHEN 2 THEN 'Hyundai Kona Electric'
                    ELSE 'Ampersand E-Moto'
                END,
                CASE WHEN MOD(src.user_id, 4) = 3 THEN 'MOTO' ELSE 'CAR' END,
                CASE WHEN MOD(src.user_id, 4) = 3 THEN 4.50 ELSE 64.00 END
            );

        -- 7. Seed Stations from distinct Location Information
        MERGE INTO stations s
        USING (
            SELECT DISTINCT NVL(SUBSTR(TRIM(raw_location_info), 1, 80), 'Kigali Central Hub') AS loc_cat
            FROM stg_charging_raw
        ) src
        ON (s.location_category = src.loc_cat)
        WHEN NOT MATCHED THEN
            INSERT (district_id, operator_id, station_name, location_category, max_capacity_kw, current_load_kw, station_status)
            VALUES (
                v_default_dist_id,
                9002,
                'RwandaEV - ' || src.loc_cat,
                src.loc_cat,
                300.00,
                0.00,
                'ONLINE'
            );

        -- 8. Seed Chargers from distinct numeric RAW_CHARGING_POST_ID
        MERGE INTO chargers c
        USING (
            SELECT DISTINCT
                TRUNC(TO_NUMBER(TRIM(raw_charging_post_id) DEFAULT NULL ON CONVERSION ERROR)) AS chg_id,
                NVL(SUBSTR(TRIM(FIRST_VALUE(raw_location_info) OVER (
                    PARTITION BY TRUNC(TO_NUMBER(TRIM(raw_charging_post_id) DEFAULT NULL ON CONVERSION ERROR))
                    ORDER BY stg_id
                )), 1, 80), 'Kigali Central Hub') AS loc_cat
            FROM stg_charging_raw
            WHERE TO_NUMBER(TRIM(raw_charging_post_id) DEFAULT NULL ON CONVERSION ERROR) IS NOT NULL
              AND TRUNC(TO_NUMBER(TRIM(raw_charging_post_id) DEFAULT NULL ON CONVERSION ERROR)) > 0
        ) src
        ON (c.charger_id = src.chg_id)
        WHEN NOT MATCHED THEN
            INSERT (charger_id, station_id, charger_code, connector_type, power_rating_kw, charger_status)
            VALUES (
                src.chg_id,
                (SELECT MIN(station_id) FROM stations WHERE location_category = src.loc_cat),
                'RW-CHG-' || LPAD(src.chg_id, 4, '0'),
                CASE MOD(src.chg_id, 3) WHEN 0 THEN 'CCS2' WHEN 1 THEN 'TYPE2' ELSE 'GBT' END,
                CASE MOD(src.chg_id, 2) WHEN 0 THEN 50.00 ELSE 22.00 END,
                'AVAILABLE'
            );

        COMMIT;
    END seed_reference_data;

    PROCEDURE run_etl_pipeline(p_batch_limit IN NUMBER DEFAULT 25000) IS
        CURSOR c_staging IS
            SELECT *
            FROM stg_charging_raw
            WHERE load_status = 'PENDING'
              AND ROWNUM <= p_batch_limit
            ORDER BY stg_id;

        TYPE t_stg_tab IS TABLE OF stg_charging_raw%ROWTYPE;
        v_raw_rows t_stg_tab;

        TYPE t_sess_tab IS TABLE OF charging_sessions%ROWTYPE INDEX BY PLS_INTEGER;
        v_clean_sessions t_sess_tab;

        TYPE t_weather_tab IS TABLE OF session_weather_logs%ROWTYPE INDEX BY PLS_INTEGER;
        v_weather_logs t_weather_tab;

        TYPE t_fault_tab IS TABLE OF fault_incidents%ROWTYPE INDEX BY PLS_INTEGER;
        v_faults t_fault_tab;

        TYPE t_rej_tab IS TABLE OF etl_rejected_rows%ROWTYPE INDEX BY PLS_INTEGER;
        v_rejected t_rej_tab;

        TYPE t_id_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
        v_processed_stg_ids t_id_tab;
        v_new_sess_ids      t_id_tab;

        TYPE t_status_tab IS TABLE OF VARCHAR2(20) INDEX BY PLS_INTEGER;
        v_stg_status_list t_status_tab;

        TYPE t_num_map IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
        v_user_vehicle_map  t_num_map;
        v_valid_charger_map t_num_map;

        v_default_tariff_id NUMBER;
        v_user_id           NUMBER;
        v_charger_id        NUMBER;
        v_energy_kwh        NUMBER;
        v_elec_rwf          NUMBER;
        v_svc_rwf           NUMBER;
        v_total_rwf         NUMBER;
        v_actual_rwf        NUMBER;
        v_order_ts          TIMESTAMP;
        v_start_ts          TIMESTAMP;
        v_end_ts            TIMESTAMP;
        v_pay_ts            TIMESTAMP;
        v_temp              NUMBER;
        v_hum               NUMBER;
        v_precip            NUMBER;
        v_f_nonsys          NUMBER(1);
        v_f_sys             NUMBER(1);
        v_f_ev              NUMBER(1);
        v_f_chg             NUMBER(1);
        v_f_abn             NUMBER(1);
        v_reject_reason     VARCHAR2(255);

        v_clean_idx         PLS_INTEGER := 0;
        v_fault_idx         PLS_INTEGER := 0;
        v_rej_idx           PLS_INTEGER := 0;
        v_total_fetched     NUMBER := 0;
        v_total_clean       NUMBER := 0;
        v_total_rejected    NUMBER := 0;
        v_total_faults      NUMBER := 0;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('=================================================================');
        DBMS_OUTPUT.PUT_LINE('STARTING RWANDA EV ETL DATA CLEANING PIPELINE');
        DBMS_OUTPUT.PUT_LINE('=================================================================');

        seed_reference_data;

        SELECT MIN(tariff_id) INTO v_default_tariff_id FROM tariff_plans WHERE is_active = 'Y';

        FOR rec IN (SELECT owner_id, MIN(vehicle_id) AS vid FROM vehicles GROUP BY owner_id) LOOP
            v_user_vehicle_map(rec.owner_id) := rec.vid;
        END LOOP;

        FOR rec IN (SELECT charger_id FROM chargers) LOOP
            v_valid_charger_map(rec.charger_id) := 1;
        END LOOP;

        OPEN c_staging;
        LOOP
            FETCH c_staging BULK COLLECT INTO v_raw_rows LIMIT 5000;
            EXIT WHEN v_raw_rows.COUNT = 0;

            v_clean_sessions.DELETE;
            v_weather_logs.DELETE;
            v_faults.DELETE;
            v_rejected.DELETE;
            v_processed_stg_ids.DELETE;
            v_stg_status_list.DELETE;
            v_new_sess_ids.DELETE;

            v_clean_idx := 0;
            v_fault_idx := 0;
            v_rej_idx   := 0;

            FOR i IN 1 .. v_raw_rows.COUNT LOOP
                v_total_fetched := v_total_fetched + 1;
                v_reject_reason := NULL;

                v_user_id    := TRUNC(safe_to_num(v_raw_rows(i).raw_user_id));
                v_charger_id := TRUNC(safe_to_num(v_raw_rows(i).raw_charging_post_id));
                v_energy_kwh := safe_to_num(v_raw_rows(i).raw_power_kwh);
                v_order_ts   := safe_to_ts(v_raw_rows(i).raw_order_time);
                v_start_ts   := safe_to_ts(v_raw_rows(i).raw_start_time);
                v_end_ts     := safe_to_ts(v_raw_rows(i).raw_end_time);
                v_pay_ts     := safe_to_ts(v_raw_rows(i).raw_payment_time);

                IF v_user_id IS NULL OR NOT v_user_vehicle_map.EXISTS(v_user_id) THEN
                    v_reject_reason := 'Invalid or missing UserID: ' || NVL(v_raw_rows(i).raw_user_id, 'NULL');
                ELSIF v_charger_id IS NULL OR NOT v_valid_charger_map.EXISTS(v_charger_id) THEN
                    v_reject_reason := 'Invalid or missing Charging Post ID: ' || NVL(v_raw_rows(i).raw_charging_post_id, 'NULL');
                ELSIF v_start_ts IS NULL THEN
                    v_reject_reason := 'Invalid or unparseable Start Time: ' || NVL(v_raw_rows(i).raw_start_time, 'NULL');
                ELSIF v_end_ts IS NOT NULL AND v_end_ts < v_start_ts THEN
                    v_reject_reason := 'Chronology violation: End Time precedes Start Time';
                ELSIF v_energy_kwh IS NULL OR v_energy_kwh <= 0 OR v_energy_kwh > 500 THEN
                    v_reject_reason := 'Out-of-range Energy (kWh): ' || NVL(v_raw_rows(i).raw_power_kwh, 'NULL');
                END IF;

                v_processed_stg_ids(i) := v_raw_rows(i).stg_id;

                IF v_reject_reason IS NOT NULL THEN
                    v_rej_idx := v_rej_idx + 1;
                    v_rejected(v_rej_idx).stg_id        := v_raw_rows(i).stg_id;
                    v_rejected(v_rej_idx).raw_user_id   := v_raw_rows(i).raw_user_id;
                    v_rejected(v_rej_idx).raw_post_id   := v_raw_rows(i).raw_charging_post_id;
                    v_rejected(v_rej_idx).reject_reason := v_reject_reason;
                    v_stg_status_list(i)                := 'REJECTED';
                    v_total_rejected                    := v_total_rejected + 1;
                ELSE
                    v_elec_rwf   := ROUND(NVL(safe_to_num(v_raw_rows(i).raw_elec_cost), v_energy_kwh * 1.5) * c_yuan_to_rwf, 2);
                    v_svc_rwf    := ROUND(NVL(safe_to_num(v_raw_rows(i).raw_service_charge), 2.5) * c_yuan_to_rwf, 2);
                    v_total_rwf  := ROUND(NVL(safe_to_num(v_raw_rows(i).raw_trans_amount), (v_elec_rwf + v_svc_rwf) / c_yuan_to_rwf) * c_yuan_to_rwf, 2);
                    v_actual_rwf := ROUND(NVL(safe_to_num(v_raw_rows(i).raw_actual_payment), v_total_rwf / c_yuan_to_rwf) * c_yuan_to_rwf, 2);

                    v_temp   := NVL(safe_to_num(v_raw_rows(i).raw_temperature), 22.0);
                    v_hum    := LEAST(100, GREATEST(0, NVL(safe_to_num(v_raw_rows(i).raw_humidity), 60.0)));
                    v_precip := GREATEST(0, NVL(safe_to_num(v_raw_rows(i).raw_precipitation), 0.0));

                    v_clean_idx := v_clean_idx + 1;
                    v_clean_sessions(v_clean_idx).user_id              := v_user_id;
                    v_clean_sessions(v_clean_idx).vehicle_id           := v_user_vehicle_map(v_user_id);
                    v_clean_sessions(v_clean_idx).charger_id           := v_charger_id;
                    v_clean_sessions(v_clean_idx).tariff_id            := v_default_tariff_id;
                    v_clean_sessions(v_clean_idx).order_created_at     := NVL(v_order_ts, v_start_ts);
                    v_clean_sessions(v_clean_idx).start_time           := v_start_ts;
                    v_clean_sessions(v_clean_idx).end_time             := NVL(v_end_ts, v_start_ts + INTERVAL '30' MINUTE);
                    v_clean_sessions(v_clean_idx).payment_time         := NVL(v_pay_ts, NVL(v_end_ts, v_start_ts + INTERVAL '30' MINUTE));
                    v_clean_sessions(v_clean_idx).energy_kwh           := ROUND(v_energy_kwh, 3);
                    v_clean_sessions(v_clean_idx).electricity_cost_rwf := GREATEST(0, v_elec_rwf);
                    v_clean_sessions(v_clean_idx).service_charge_rwf   := GREATEST(0, v_svc_rwf);
                    v_clean_sessions(v_clean_idx).total_amount_rwf     := GREATEST(0, v_total_rwf);
                    v_clean_sessions(v_clean_idx).actual_payment_rwf   := GREATEST(0, v_actual_rwf);
                    v_clean_sessions(v_clean_idx).end_cause            := NVL(SUBSTR(TRIM(v_raw_rows(i).raw_end_cause), 1, 80), 'Normal Completion');
                    v_clean_sessions(v_clean_idx).is_full_charge       := normalize_flag(v_raw_rows(i).raw_is_full_charge);
                    v_clean_sessions(v_clean_idx).is_user_stop         := normalize_flag(v_raw_rows(i).raw_is_user_stop);
                    v_clean_sessions(v_clean_idx).session_status       := 'COMPLETED';

                    v_weather_logs(v_clean_idx).temperature_c    := v_temp;
                    v_weather_logs(v_clean_idx).humidity_pct     := v_hum;
                    v_weather_logs(v_clean_idx).precipitation_mm := v_precip;

                    v_f_nonsys := normalize_flag(v_raw_rows(i).raw_is_nonsys_fault);
                    v_f_sys    := normalize_flag(v_raw_rows(i).raw_is_sys_issue);
                    v_f_ev     := normalize_flag(v_raw_rows(i).raw_is_ev_fault);
                    v_f_chg    := normalize_flag(v_raw_rows(i).raw_is_charger_fault);
                    v_f_abn    := normalize_flag(v_raw_rows(i).raw_is_abnormal);

                    IF (v_f_nonsys + v_f_sys + v_f_ev + v_f_chg + v_f_abn) > 0 THEN
                        v_fault_idx := v_fault_idx + 1;
                        v_faults(v_fault_idx).charger_id         := v_charger_id;
                        v_faults(v_fault_idx).fault_category     := CASE
                            WHEN v_f_chg = 1 THEN 'CHARGER_HARDWARE'
                            WHEN v_f_ev  = 1 THEN 'EV_BATTERY_BMS'
                            WHEN v_f_sys = 1 THEN 'GRID_SYSTEM_ISSUE'
                            ELSE 'ABNORMAL_TERMINATION'
                        END;
                        v_faults(v_fault_idx).is_nonsystem_fault := v_f_nonsys;
                        v_faults(v_fault_idx).is_system_issue    := v_f_sys;
                        v_faults(v_fault_idx).is_ev_fault        := v_f_ev;
                        v_faults(v_fault_idx).is_charger_fault   := v_f_chg;
                        v_faults(v_fault_idx).is_abnormal        := v_f_abn;
                        v_faults(v_fault_idx).resolution_status  := 'OPEN';
                        v_faults(v_fault_idx).reported_at        := v_start_ts;
                        v_total_faults := v_total_faults + 1;
                    END IF;

                    v_stg_status_list(i) := 'LOADED';
                    v_total_clean        := v_total_clean + 1;
                END IF;
            END LOOP;

            IF v_clean_sessions.COUNT > 0 THEN
                FORALL idx IN 1 .. v_clean_sessions.COUNT
                    INSERT INTO charging_sessions (
                        user_id, vehicle_id, charger_id, tariff_id,
                        order_created_at, start_time, end_time, payment_time,
                        energy_kwh, electricity_cost_rwf, service_charge_rwf,
                        total_amount_rwf, actual_payment_rwf, end_cause,
                        is_full_charge, is_user_stop, session_status
                    ) VALUES (
                        v_clean_sessions(idx).user_id,
                        v_clean_sessions(idx).vehicle_id,
                        v_clean_sessions(idx).charger_id,
                        v_clean_sessions(idx).tariff_id,
                        v_clean_sessions(idx).order_created_at,
                        v_clean_sessions(idx).start_time,
                        v_clean_sessions(idx).end_time,
                        v_clean_sessions(idx).payment_time,
                        v_clean_sessions(idx).energy_kwh,
                        v_clean_sessions(idx).electricity_cost_rwf,
                        v_clean_sessions(idx).service_charge_rwf,
                        v_clean_sessions(idx).total_amount_rwf,
                        v_clean_sessions(idx).actual_payment_rwf,
                        v_clean_sessions(idx).end_cause,
                        v_clean_sessions(idx).is_full_charge,
                        v_clean_sessions(idx).is_user_stop,
                        v_clean_sessions(idx).session_status
                    )
                    RETURNING session_id BULK COLLECT INTO v_new_sess_ids;

                FORALL idx IN 1 .. v_new_sess_ids.COUNT
                    INSERT INTO session_weather_logs (
                        session_id, temperature_c, humidity_pct, precipitation_mm
                    ) VALUES (
                        v_new_sess_ids(idx),
                        v_weather_logs(idx).temperature_c,
                        v_weather_logs(idx).humidity_pct,
                        v_weather_logs(idx).precipitation_mm
                    );
            END IF;

            IF v_rejected.COUNT > 0 THEN
                FORALL idx IN 1 .. v_rejected.COUNT
                    INSERT INTO etl_rejected_rows (stg_id, raw_user_id, raw_post_id, reject_reason)
                    VALUES (
                        v_rejected(idx).stg_id,
                        v_rejected(idx).raw_user_id,
                        v_rejected(idx).raw_post_id,
                        v_rejected(idx).reject_reason
                    );
            END IF;

            IF v_faults.COUNT > 0 THEN
                FORALL idx IN 1 .. v_faults.COUNT
                    INSERT INTO fault_incidents (
                        charger_id, fault_category, is_nonsystem_fault,
                        is_system_issue, is_ev_fault, is_charger_fault,
                        is_abnormal, resolution_status, reported_at
                    ) VALUES (
                        v_faults(idx).charger_id,
                        v_faults(idx).fault_category,
                        v_faults(idx).is_nonsystem_fault,
                        v_faults(idx).is_system_issue,
                        v_faults(idx).is_ev_fault,
                        v_faults(idx).is_charger_fault,
                        v_faults(idx).is_abnormal,
                        v_faults(idx).resolution_status,
                        v_faults(idx).reported_at
                    );
            END IF;

            IF v_processed_stg_ids.COUNT > 0 THEN
                FORALL idx IN 1 .. v_processed_stg_ids.COUNT
                    UPDATE stg_charging_raw
                    SET load_status = v_stg_status_list(idx)
                    WHERE stg_id = v_processed_stg_ids(idx);
            END IF;

            COMMIT;
        END LOOP;
        CLOSE c_staging;

        DBMS_OUTPUT.PUT_LINE('-----------------------------------------------------------------');
        DBMS_OUTPUT.PUT_LINE('ETL DATA CLEANING SUMMARY:');
        DBMS_OUTPUT.PUT_LINE('  Total Raw Staging Rows Processed : ' || v_total_fetched);
        DBMS_OUTPUT.PUT_LINE('  Clean Sessions Loaded (RWF)      : ' || v_total_clean);
        DBMS_OUTPUT.PUT_LINE('  Dirty Rows Rejected and Logged   : ' || v_total_rejected);
        DBMS_OUTPUT.PUT_LINE('  Fault Incidents Extracted        : ' || v_total_faults);
        DBMS_OUTPUT.PUT_LINE('=================================================================');
    END run_etl_pipeline;

END pkg_etl_cleaning;
/
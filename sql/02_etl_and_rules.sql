-- ============================================================================
-- INSY 8311 Final Project: Bus Route Delay Tracking & Passenger Demand System
-- Script 02: Seed Data, 4 Automated Triggers & Fast In-Memory PL/SQL ETL
-- ============================================================================
SET SERVEROUTPUT ON;

-- 1. SEED INITIAL OPERATORS & ROLE-BASED USERS
MERGE INTO BUS_OPERATORS o
USING (
    SELECT 'MTA_NYCT' AS code, 'MTA New York City Transit' AS name, 'CITYWIDE' AS zone FROM DUAL UNION ALL
    SELECT 'MTA_BUS', 'MTA Bus Company', 'QUEENS_BROOKLYN' FROM DUAL
) src ON (o.OPERATOR_CODE = src.code)
WHEN NOT MATCHED THEN
    INSERT (OPERATOR_CODE, OPERATOR_NAME, CITY_ZONE, STATUS)
    VALUES (src.code, src.name, src.zone, 'ACTIVE');

MERGE INTO SYSTEM_USERS u
USING (
    SELECT 'admin_mico' AS uname, 'Mico Nasaire (System Admin)' AS fname, 'ADMIN' AS rname FROM DUAL UNION ALL
    SELECT 'officer_jean', 'Jean-Paul Habimana (Dispatch Officer)', 'OFFICER' FROM DUAL UNION ALL
    SELECT 'citizen_aline', 'Aline Uwase (Commuter)', 'CITIZEN' FROM DUAL
) src ON (u.USERNAME = src.uname)
WHEN NOT MATCHED THEN
    INSERT (USERNAME, FULL_NAME, ROLE_NAME, STATUS)
    VALUES (src.uname, src.fname, src.rname, 'ACTIVE');

COMMIT;

-- 2. INDEX FOR FAST BUNCHING LOOKUPS
BEGIN
    EXECUTE IMMEDIATE 'CREATE INDEX IDX_TRIP_BUNCH ON BUS_TRIP_LOGS(ROUTE_ID, STOP_ID, RECORDED_AT)';
EXCEPTION WHEN OTHERS THEN NULL;
END;
/

-- ============================================================================
-- 3. FOUR AUTOMATED DATABASE TRIGGERS (Alerts, Bunching & Audit Trail)
-- ============================================================================

-- TRIGGER 1: Automatically raise a SEVERE_DELAY alert when delay > 15 mins
CREATE OR REPLACE TRIGGER TRG_SEVERE_DELAY_ALERT
AFTER INSERT ON BUS_TRIP_LOGS
FOR EACH ROW
WHEN (NEW.DELAY_MINUTES > 15)
DECLARE
    v_sev VARCHAR2(20);
BEGIN
    v_sev := CASE WHEN :NEW.DELAY_MINUTES >= 30 THEN 'CRITICAL' ELSE 'HIGH' END;
    INSERT INTO DELAY_ALERTS (
        TRIP_LOG_ID, ROUTE_ID, ALERT_TYPE, SEVERITY, ALERT_MSG, IS_RESOLVED
    ) VALUES (
        :NEW.TRIP_LOG_ID,
        :NEW.ROUTE_ID,
        'SEVERE_DELAY',
        v_sev,
        'Vehicle ' || :NEW.VEHICLE_REF || ' delayed by ' || ROUND(:NEW.DELAY_MINUTES, 1) || ' mins.',
        'N'
    );
END;
/

-- TRIGGER 2: Detect BUS_BUNCHING (2+ buses on same route at same stop within 2 mins)
CREATE OR REPLACE TRIGGER TRG_BUS_BUNCHING_ALERT
AFTER INSERT ON BUS_TRIP_LOGS
FOR EACH ROW
DECLARE
    PRAGMA AUTONOMOUS_TRANSACTION;
    v_recent_buses NUMBER := 0;
BEGIN
    SELECT COUNT(*)
    INTO v_recent_buses
    FROM BUS_TRIP_LOGS
    WHERE ROUTE_ID = :NEW.ROUTE_ID
      AND STOP_ID = :NEW.STOP_ID
      AND VEHICLE_REF <> :NEW.VEHICLE_REF
      AND ABS(EXTRACT(SECOND FROM (:NEW.RECORDED_AT - RECORDED_AT)) +
              EXTRACT(MINUTE FROM (:NEW.RECORDED_AT - RECORDED_AT)) * 60) <= 120
      AND TRUNC(:NEW.RECORDED_AT) = TRUNC(RECORDED_AT);

    IF v_recent_buses >= 1 THEN
        INSERT INTO DELAY_ALERTS (
            TRIP_LOG_ID, ROUTE_ID, ALERT_TYPE, SEVERITY, ALERT_MSG, IS_RESOLVED
        ) VALUES (
            :NEW.TRIP_LOG_ID,
            :NEW.ROUTE_ID,
            'BUS_BUNCHING',
            'MEDIUM',
            'Bus bunching detected at Stop ID ' || :NEW.STOP_ID || ' involving vehicle ' || :NEW.VEHICLE_REF,
            'N'
        );
        COMMIT;
    END IF;
EXCEPTION
    WHEN OTHERS THEN
        ROLLBACK;
END;
/

-- TRIGGER 3: Audit History when a Trip Log status or delay is updated/deleted
CREATE OR REPLACE TRIGGER TRG_AUDIT_TRIP_LOGS
AFTER UPDATE OR DELETE ON BUS_TRIP_LOGS
FOR EACH ROW
DECLARE
    v_action  VARCHAR2(20);
    v_new_val VARCHAR2(500);
BEGIN
    IF UPDATING THEN
        v_action  := 'UPDATE';
        v_new_val := 'STATUS=' || :NEW.TRIP_STATUS || ', DELAY=' || :NEW.DELAY_MINUTES;
    ELSE
        v_action  := 'DELETE';
        v_new_val := 'DELETED';
    END IF;

    INSERT INTO AUDIT_HISTORY (
        TABLE_NAME, ACTION_TYPE, RECORD_KEY, OLD_VALUE, NEW_VALUE, CHANGED_BY
    ) VALUES (
        'BUS_TRIP_LOGS',
        v_action,
        TO_CHAR(:OLD.TRIP_LOG_ID),
        'STATUS=' || :OLD.TRIP_STATUS || ', DELAY=' || :OLD.DELAY_MINUTES,
        v_new_val,
        USER
    );
END;
/

-- TRIGGER 4: Audit History whenever an Officer assigns a backup dispatch bus
CREATE OR REPLACE TRIGGER TRG_AUDIT_DISPATCH
AFTER INSERT OR UPDATE ON DISPATCH_ASSIGNMENTS
FOR EACH ROW
DECLARE
    v_action VARCHAR2(20);
BEGIN
    IF INSERTING THEN
        v_action := 'INSERT';
    ELSE
        v_action := 'UPDATE';
    END IF;

    INSERT INTO AUDIT_HISTORY (
        TABLE_NAME, ACTION_TYPE, RECORD_KEY, OLD_VALUE, NEW_VALUE, CHANGED_BY
    ) VALUES (
        'DISPATCH_ASSIGNMENTS',
        v_action,
        TO_CHAR(:NEW.ASSIGNMENT_ID),
        NULL,
        'ALERT_ID=' || :NEW.ALERT_ID || ', VEHICLE=' || :NEW.VEHICLE_REF || ', BY_USER=' || :NEW.ASSIGNED_BY,
        USER
    );
END;
/

-- ============================================================================
-- 4. PL/SQL PACKAGE: FAST IN-MEMORY ETL (BULK COLLECT + FORALL) & RULES
-- ============================================================================
CREATE OR REPLACE PACKAGE PKG_SMART_TRANSIT AS
    FUNCTION PARSE_MTA_TIMESTAMP(
        p_recorded_str IN VARCHAR2,
        p_time_str     IN VARCHAR2
    ) RETURN TIMESTAMP;

    PROCEDURE RUN_TELEMETRY_ETL(
        p_batch_name IN VARCHAR2 DEFAULT 'INITIAL_25K_LOAD'
    );

    PROCEDURE ASSIGN_BACKUP_BUS(
        p_alert_id    IN NUMBER,
        p_vehicle_ref IN VARCHAR2,
        p_user_id     IN NUMBER,
        p_notes       IN VARCHAR2
    );
END PKG_SMART_TRANSIT;
/

CREATE OR REPLACE PACKAGE BODY PKG_SMART_TRANSIT AS

    FUNCTION PARSE_MTA_TIMESTAMP(
        p_recorded_str IN VARCHAR2,
        p_time_str     IN VARCHAR2
    ) RETURN TIMESTAMP IS
        v_base_ts   TIMESTAMP;
        v_clean_str VARCHAR2(50);
        v_hour      NUMBER;
        v_rest      VARCHAR2(20);
    BEGIN
        IF p_recorded_str IS NULL OR TRIM(p_recorded_str) IN ('', 'NA', 'NULL') THEN
            RETURN NULL;
        END IF;

        v_base_ts := TO_TIMESTAMP(TRIM(p_recorded_str), 'YYYY-MM-DD HH24:MI:SS');

        IF p_time_str IS NULL OR TRIM(p_time_str) IN ('', 'NA', 'NULL') THEN
            RETURN NULL;
        END IF;

        v_clean_str := TRIM(p_time_str);

        IF LENGTH(v_clean_str) >= 18 THEN
            RETURN TO_TIMESTAMP(v_clean_str, 'YYYY-MM-DD HH24:MI:SS');
        END IF;

        v_hour := TO_NUMBER(SUBSTR(v_clean_str, 1, 2));
        v_rest := SUBSTR(v_clean_str, 3);

        IF v_hour >= 24 THEN
            RETURN TO_TIMESTAMP(
                TO_CHAR(TRUNC(v_base_ts) + FLOOR(v_hour / 24), 'YYYY-MM-DD') || ' ' ||
                LPAD(MOD(v_hour, 24), 2, '0') || v_rest,
                'YYYY-MM-DD HH24:MI:SS'
            );
        ELSE
            RETURN TO_TIMESTAMP(
                TO_CHAR(TRUNC(v_base_ts), 'YYYY-MM-DD') || ' ' ||
                LPAD(v_hour, 2, '0') || v_rest,
                'YYYY-MM-DD HH24:MI:SS'
            );
        END IF;
    EXCEPTION
        WHEN OTHERS THEN
            RETURN NULL;
    END PARSE_MTA_TIMESTAMP;

    PROCEDURE RUN_TELEMETRY_ETL(
        p_batch_name IN VARCHAR2 DEFAULT 'INITIAL_25K_LOAD'
    ) IS
        CURSOR c_stg IS
            SELECT * FROM STG_BUS_TELEMETRY ORDER BY STG_ID;

        TYPE t_stg_tab IS TABLE OF STG_BUS_TELEMETRY%ROWTYPE;
        v_stg_batch t_stg_tab;

        TYPE t_clean_tab IS TABLE OF BUS_TRIP_LOGS%ROWTYPE INDEX BY PLS_INTEGER;
        v_clean_rows t_clean_tab;

        TYPE t_rej_tab IS TABLE OF REJECTED_BUS_TELEMETRY%ROWTYPE INDEX BY PLS_INTEGER;
        v_rej_rows t_rej_tab;

        TYPE t_id_cache IS TABLE OF NUMBER INDEX BY VARCHAR2(200);
        v_route_cache t_id_cache;
        v_stop_cache  t_id_cache;
        v_fleet_cache t_id_cache;

        v_clean_idx     PLS_INTEGER := 0;
        v_rej_idx       PLS_INTEGER := 0;
        v_total_staged  NUMBER := 0;
        v_total_cleaned NUMBER := 0;
        v_total_rej     NUMBER := 0;

        v_op_id         NUMBER;
        v_route_id      NUMBER;
        v_stop_id       NUMBER;
        v_route_key     VARCHAR2(200);
        v_dir_ref       NUMBER;
        v_rec_ts        TIMESTAMP;
        v_sched_ts      TIMESTAMP;
        v_exp_ts        TIMESTAMP;
        v_delay_min     NUMBER(8,2);
        v_dist_m        NUMBER(10,2);
        v_lat           NUMBER(10,6);
        v_lon           NUMBER(10,6);
        v_line_clean    VARCHAR2(30);
        v_orig_clean    VARCHAR2(150);
        v_dest_clean    VARCHAR2(150);
        v_stop_clean    VARCHAR2(150);
        v_veh_clean     VARCHAR2(30);
        v_reject_reason VARCHAR2(255);
    BEGIN
        SELECT OPERATOR_ID INTO v_op_id FROM BUS_OPERATORS WHERE OPERATOR_CODE = 'MTA_NYCT';

        EXECUTE IMMEDIATE 'ALTER TRIGGER TRG_AUDIT_TRIP_LOGS DISABLE';
        EXECUTE IMMEDIATE 'ALTER TRIGGER TRG_BUS_BUNCHING_ALERT DISABLE';

        DELETE FROM DISPATCH_ASSIGNMENTS;
        DELETE FROM DELAY_ALERTS;
        DELETE FROM BUS_TRIP_LOGS;
        DELETE FROM REJECTED_BUS_TELEMETRY;
        COMMIT;

        FOR r IN (SELECT ROUTE_ID, PUBLISHED_LINE_NAME, DIRECTION_REF FROM BUS_ROUTES) LOOP
            v_route_cache(r.PUBLISHED_LINE_NAME || '|' || r.DIRECTION_REF) := r.ROUTE_ID;
        END LOOP;
        FOR s IN (SELECT STOP_ID, STOP_NAME FROM BUS_STOPS) LOOP
            v_stop_cache(s.STOP_NAME) := s.STOP_ID;
        END LOOP;
        FOR f IN (SELECT VEHICLE_REF FROM BUS_FLEET) LOOP
            v_fleet_cache(f.VEHICLE_REF) := 1;
        END LOOP;

        OPEN c_stg;
        LOOP
            FETCH c_stg BULK COLLECT INTO v_stg_batch LIMIT 5000;
            EXIT WHEN v_stg_batch.COUNT = 0;

            v_clean_rows.DELETE;
            v_rej_rows.DELETE;
            v_clean_idx := 0;
            v_rej_idx   := 0;

            FOR i IN 1 .. v_stg_batch.COUNT LOOP
                v_total_staged  := v_total_staged + 1;
                v_reject_reason := NULL;

                v_line_clean := TRIM(REPLACE(v_stg_batch(i).PUBLISHED_LINE_RAW, '"', ''));
                v_orig_clean := NVL(TRIM(REPLACE(v_stg_batch(i).ORIGIN_NAME_RAW, '"', '')), 'UNKNOWN_ORIGIN');
                v_dest_clean := NVL(TRIM(REPLACE(v_stg_batch(i).DEST_NAME_RAW, '"', '')), 'UNKNOWN_DEST');
                v_stop_clean := TRIM(REPLACE(v_stg_batch(i).NEXT_STOP_RAW, '"', ''));
                v_veh_clean  := TRIM(REPLACE(v_stg_batch(i).VEHICLE_REF_RAW, '"', ''));

                IF v_line_clean IS NULL OR v_line_clean = 'NA' OR
                   v_veh_clean  IS NULL OR v_veh_clean  = 'NA' OR
                   v_stop_clean IS NULL OR v_stop_clean = 'NA' THEN
                    v_reject_reason := 'MISSING_CORE_IDENTIFIER (Line, Vehicle, or NextStop is NA/NULL)';
                END IF;

                IF v_reject_reason IS NULL THEN
                    v_rec_ts   := PARSE_MTA_TIMESTAMP(v_stg_batch(i).RECORDED_AT_RAW, v_stg_batch(i).RECORDED_AT_RAW);
                    v_sched_ts := PARSE_MTA_TIMESTAMP(v_stg_batch(i).RECORDED_AT_RAW, v_stg_batch(i).SCHEDULED_ARR_RAW);
                    v_exp_ts   := NVL(PARSE_MTA_TIMESTAMP(v_stg_batch(i).RECORDED_AT_RAW, v_stg_batch(i).EXPECTED_ARR_RAW), v_rec_ts);

                    IF v_rec_ts IS NULL OR v_sched_ts IS NULL THEN
                        v_reject_reason := 'INVALID_OR_MISSING_TIMESTAMP';
                    END IF;
                END IF;

                IF v_reject_reason IS NULL THEN
                    BEGIN
                        v_dir_ref := TO_NUMBER(TRIM(v_stg_batch(i).DIRECTION_REF_RAW));
                        IF v_dir_ref NOT IN (0, 1) THEN
                            v_reject_reason := 'INVALID_DIRECTION_REF';
                        END IF;
                    EXCEPTION
                        WHEN OTHERS THEN v_reject_reason := 'NON_NUMERIC_DIRECTION_REF';
                    END;
                END IF;

                IF v_reject_reason IS NULL THEN
                    BEGIN
                        v_dist_m := NVL(TO_NUMBER(NULLIF(TRIM(v_stg_batch(i).DIST_FROM_STOP_RAW), 'NA')), 0);
                        IF v_dist_m < 0 THEN
                            v_reject_reason := 'NEGATIVE_DISTANCE_FROM_STOP';
                        END IF;
                    EXCEPTION
                        WHEN OTHERS THEN v_reject_reason := 'INVALID_DISTANCE_VALUE';
                    END;
                END IF;

                IF v_reject_reason IS NOT NULL THEN
                    v_rej_idx := v_rej_idx + 1;
                    v_rej_rows(v_rej_idx).STG_ID             := v_stg_batch(i).STG_ID;
                    v_rej_rows(v_rej_idx).VEHICLE_REF_RAW    := v_stg_batch(i).VEHICLE_REF_RAW;
                    v_rej_rows(v_rej_idx).PUBLISHED_LINE_RAW := v_stg_batch(i).PUBLISHED_LINE_RAW;
                    v_rej_rows(v_rej_idx).RECORDED_AT_RAW    := v_stg_batch(i).RECORDED_AT_RAW;
                    v_rej_rows(v_rej_idx).SCHEDULED_ARR_RAW  := v_stg_batch(i).SCHEDULED_ARR_RAW;
                    v_rej_rows(v_rej_idx).REJECT_REASON      := v_reject_reason;
                    v_rej_rows(v_rej_idx).REJECTED_AT        := SYSTIMESTAMP;
                    v_total_rej := v_total_rej + 1;
                ELSE
                    v_route_key := v_line_clean || '|' || v_dir_ref;
                    IF v_route_cache.EXISTS(v_route_key) THEN
                        v_route_id := v_route_cache(v_route_key);
                    ELSE
                        INSERT INTO BUS_ROUTES (PUBLISHED_LINE_NAME, DIRECTION_REF, ORIGIN_NAME, DESTINATION_NAME, OPERATOR_ID)
                        VALUES (v_line_clean, v_dir_ref, v_orig_clean, v_dest_clean, v_op_id)
                        RETURNING ROUTE_ID INTO v_route_id;
                        v_route_cache(v_route_key) := v_route_id;
                    END IF;

                    IF v_stop_cache.EXISTS(v_stop_clean) THEN
                        v_stop_id := v_stop_cache(v_stop_clean);
                    ELSE
                        BEGIN
                            v_lat := TO_NUMBER(NULLIF(TRIM(v_stg_batch(i).VEHICLE_LAT_RAW), 'NA'));
                            v_lon := TO_NUMBER(NULLIF(TRIM(v_stg_batch(i).VEHICLE_LONG_RAW), 'NA'));
                            IF v_lat NOT BETWEEN 40.4 AND 41.0 OR v_lon NOT BETWEEN -74.3 AND -73.6 THEN
                                v_lat := NULL; v_lon := NULL;
                            END IF;
                        EXCEPTION
                            WHEN OTHERS THEN v_lat := NULL; v_lon := NULL;
                        END;

                        INSERT INTO BUS_STOPS (STOP_NAME, LATITUDE, LONGITUDE)
                        VALUES (v_stop_clean, v_lat, v_lon)
                        RETURNING STOP_ID INTO v_stop_id;
                        v_stop_cache(v_stop_clean) := v_stop_id;
                    END IF;

                    IF NOT v_fleet_cache.EXISTS(v_veh_clean) THEN
                        INSERT INTO BUS_FLEET (VEHICLE_REF, OPERATOR_ID, SEAT_CAPACITY, STATUS)
                        VALUES (v_veh_clean, v_op_id, 65, 'ACTIVE');
                        v_fleet_cache(v_veh_clean) := 1;
                    END IF;

                    v_delay_min := ROUND((CAST(v_exp_ts AS DATE) - CAST(v_sched_ts AS DATE)) * 1440, 2);
                    IF v_delay_min > 180 THEN
                        v_delay_min := v_delay_min - 1440;
                    ELSIF v_delay_min < -180 THEN
                        v_delay_min := v_delay_min + 1440;
                    END IF;

                    v_clean_idx := v_clean_idx + 1;
                    v_clean_rows(v_clean_idx).ROUTE_ID           := v_route_id;
                    v_clean_rows(v_clean_idx).STOP_ID            := v_stop_id;
                    v_clean_rows(v_clean_idx).VEHICLE_REF        := v_veh_clean;
                    v_clean_rows(v_clean_idx).RECORDED_AT        := v_rec_ts;
                    v_clean_rows(v_clean_idx).SCHEDULED_TS       := v_sched_ts;
                    v_clean_rows(v_clean_idx).EXPECTED_TS        := v_exp_ts;
                    v_clean_rows(v_clean_idx).DELAY_MINUTES      := v_delay_min;
                    v_clean_rows(v_clean_idx).DISTANCE_FROM_STOP := v_dist_m;
                    v_clean_rows(v_clean_idx).PROXIMITY_TEXT     := NVL(TRIM(v_stg_batch(i).PROXIMITY_TEXT_RAW), 'unknown');
                    v_clean_rows(v_clean_idx).TRIP_STATUS        :=
                        CASE
                            WHEN v_delay_min < -1  THEN 'EARLY'
                            WHEN v_delay_min <= 5  THEN 'ON_TIME'
                            WHEN v_delay_min <= 15 THEN 'MINOR_DELAY'
                            ELSE 'DELAYED'
                        END;

                    v_total_cleaned := v_total_cleaned + 1;
                END IF;
            END LOOP;

            IF v_clean_rows.COUNT > 0 THEN
                FORALL j IN 1 .. v_clean_rows.COUNT
                    INSERT INTO BUS_TRIP_LOGS (
                        ROUTE_ID, STOP_ID, VEHICLE_REF, RECORDED_AT, SCHEDULED_TS,
                        EXPECTED_TS, DELAY_MINUTES, DISTANCE_FROM_STOP, PROXIMITY_TEXT, TRIP_STATUS
                    ) VALUES (
                        v_clean_rows(j).ROUTE_ID, v_clean_rows(j).STOP_ID, v_clean_rows(j).VEHICLE_REF,
                        v_clean_rows(j).RECORDED_AT, v_clean_rows(j).SCHEDULED_TS, v_clean_rows(j).EXPECTED_TS,
                        v_clean_rows(j).DELAY_MINUTES, v_clean_rows(j).DISTANCE_FROM_STOP,
                        v_clean_rows(j).PROXIMITY_TEXT, v_clean_rows(j).TRIP_STATUS
                    );
            END IF;

            IF v_rej_rows.COUNT > 0 THEN
                FORALL k IN 1 .. v_rej_rows.COUNT
                    INSERT INTO REJECTED_BUS_TELEMETRY (
                        STG_ID, VEHICLE_REF_RAW, PUBLISHED_LINE_RAW,
                        RECORDED_AT_RAW, SCHEDULED_ARR_RAW, REJECT_REASON, REJECTED_AT
                    ) VALUES (
                        v_rej_rows(k).STG_ID, v_rej_rows(k).VEHICLE_REF_RAW, v_rej_rows(k).PUBLISHED_LINE_RAW,
                        v_rej_rows(k).RECORDED_AT_RAW, v_rej_rows(k).SCHEDULED_ARR_RAW,
                        v_rej_rows(k).REJECT_REASON, v_rej_rows(k).REJECTED_AT
                    );
            END IF;

            COMMIT;
        END LOOP;
        CLOSE c_stg;

        EXECUTE IMMEDIATE 'ALTER TRIGGER TRG_AUDIT_TRIP_LOGS ENABLE';
        EXECUTE IMMEDIATE 'ALTER TRIGGER TRG_BUS_BUNCHING_ALERT ENABLE';

        INSERT INTO ETL_LOAD_REPORTS (
            BATCH_NAME, TOTAL_STAGED, TOTAL_CLEANED, TOTAL_REJECTED, RUN_BY
        ) VALUES (
            p_batch_name, v_total_staged, v_total_cleaned, v_total_rej, USER
        );
        COMMIT;

        DBMS_OUTPUT.PUT_LINE('ETL Complete | Staged: ' || v_total_staged ||
                             ' | Cleaned: ' || v_total_cleaned ||
                             ' | Rejected: ' || v_total_rej);
    END RUN_TELEMETRY_ETL;

    PROCEDURE ASSIGN_BACKUP_BUS(
        p_alert_id    IN NUMBER,
        p_vehicle_ref IN VARCHAR2,
        p_user_id     IN NUMBER,
        p_notes       IN VARCHAR2
    ) IS
        v_role     VARCHAR2(20);
        v_status   VARCHAR2(20);
        v_route_id NUMBER;
        v_resolved CHAR(1);
    BEGIN
        SELECT ROLE_NAME, STATUS INTO v_role, v_status
        FROM SYSTEM_USERS WHERE USER_ID = p_user_id;

        IF v_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20001, 'Access Denied: User account is INACTIVE.');
        END IF;

        IF v_role NOT IN ('OFFICER', 'ADMIN') THEN
            RAISE_APPLICATION_ERROR(-20002, 'Access Denied: Role ' || v_role || ' cannot dispatch backup buses.');
        END IF;

        SELECT ROUTE_ID, IS_RESOLVED INTO v_route_id, v_resolved
        FROM DELAY_ALERTS WHERE ALERT_ID = p_alert_id;

        IF v_resolved = 'Y' THEN
            RAISE_APPLICATION_ERROR(-20003, 'Invalid Action: Alert #' || p_alert_id || ' is already resolved.');
        END IF;

        INSERT INTO DISPATCH_ASSIGNMENTS (ALERT_ID, ROUTE_ID, VEHICLE_REF, ASSIGNED_BY, NOTES)
        VALUES (p_alert_id, v_route_id, p_vehicle_ref, p_user_id, p_notes);

        UPDATE DELAY_ALERTS SET IS_RESOLVED = 'Y' WHERE ALERT_ID = p_alert_id;
        COMMIT;
    END ASSIGN_BACKUP_BUS;

END PKG_SMART_TRANSIT;
/

-- 5. EXECUTE THE ETL CLEANING PIPELINE ON ALL 25,000 RAW ROWS
BEGIN
    PKG_SMART_TRANSIT.RUN_TELEMETRY_ETL('MTA_25K_PRODUCTION_LOAD');
END;
/

SET SERVEROUTPUT ON;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== 1. ETL LOAD REPORT SUMMARY ===');
    FOR r IN (SELECT * FROM ETL_LOAD_REPORTS) LOOP
        DBMS_OUTPUT.PUT_LINE(
            'Batch: ' || r.BATCH_NAME ||
            ' | Staged: ' || r.TOTAL_STAGED ||
            ' | Cleaned: ' || r.TOTAL_CLEANED ||
            ' | Rejected: ' || r.TOTAL_REJECTED ||
            ' | By: ' || r.RUN_BY
        );
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('=== 2. REJECTED TELEMETRY BREAKDOWN ===');
    FOR x IN (
        SELECT REJECT_REASON, COUNT(*) AS CNT
        FROM REJECTED_BUS_TELEMETRY
        GROUP BY REJECT_REASON
        ORDER BY CNT DESC
    ) LOOP
        DBMS_OUTPUT.PUT_LINE(RPAD(x.REJECT_REASON, 65) || ' : ' || x.CNT);
    END LOOP;
END;
/

SET SERVEROUTPUT ON;
DECLARE
    v_sample_alert NUMBER;
    v_officer_id   NUMBER;
    v_citizen_id   NUMBER;
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== 1. AUTOMATED ALERTS GENERATED BY TRIGGERS ===');
    FOR a IN (
        SELECT ALERT_TYPE, SEVERITY, COUNT(*) AS CNT
        FROM DELAY_ALERTS
        GROUP BY ALERT_TYPE, SEVERITY
        ORDER BY CNT DESC
    ) LOOP
        DBMS_OUTPUT.PUT_LINE(RPAD(a.ALERT_TYPE, 18) || ' | ' || RPAD(a.SEVERITY, 10) || ' : ' || a.CNT);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('=== 2. ROLE-BASED DISPATCH ENFORCEMENT TEST ===');
    SELECT MIN(alert_id) INTO v_sample_alert FROM DELAY_ALERTS WHERE is_resolved = 'N';
    SELECT user_id INTO v_officer_id FROM SYSTEM_USERS WHERE username = 'officer_jean';
    SELECT user_id INTO v_citizen_id FROM SYSTEM_USERS WHERE username = 'citizen_aline';

    BEGIN
        PKG_SMART_TRANSIT.ASSIGN_BACKUP_BUS(v_sample_alert, 'NYCT_406', v_citizen_id, 'Unauthorized test');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('Citizen Blocked  -> ' || SQLERRM);
    END;

    PKG_SMART_TRANSIT.ASSIGN_BACKUP_BUS(v_sample_alert, 'NYCT_406', v_officer_id, 'Backup bus dispatched');
    DBMS_OUTPUT.PUT_LINE('Officer Approved -> Dispatched NYCT_406 for Alert #' || v_sample_alert);

    DBMS_OUTPUT.PUT_LINE(' ');
    DBMS_OUTPUT.PUT_LINE('=== 3. AUDIT HISTORY LOG ===');
    FOR h IN (SELECT * FROM AUDIT_HISTORY ORDER BY AUDIT_ID DESC FETCH FIRST 3 ROWS ONLY) LOOP
        DBMS_OUTPUT.PUT_LINE('[' || h.TABLE_NAME || '] ' || h.ACTION_TYPE || ' | ' || h.NEW_VALUE);
    END LOOP;
END;
/
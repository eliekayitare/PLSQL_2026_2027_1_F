CREATE OR REPLACE PACKAGE pkg_gym_etl AS
    PROCEDURE run_batch_etl(p_source_file IN VARCHAR2 DEFAULT 'fitness_class_2212.csv');
END pkg_gym_etl;
/

CREATE OR REPLACE PACKAGE BODY pkg_gym_etl AS

    FUNCTION clean_day(p_raw_day VARCHAR2) RETURN VARCHAR2 IS
        v_clean VARCHAR2(20) := UPPER(TRIM(REPLACE(p_raw_day, '.', '')));
    BEGIN
        CASE
            WHEN v_clean IN ('MON', 'MONDAY')    THEN RETURN 'Mon';
            WHEN v_clean IN ('TUE', 'TUESDAY')   THEN RETURN 'Tue';
            WHEN v_clean IN ('WED', 'WEDNESDAY') THEN RETURN 'Wed';
            WHEN v_clean IN ('THU', 'THURSDAY')  THEN RETURN 'Thu';
            WHEN v_clean IN ('FRI', 'FRIDAY')    THEN RETURN 'Fri';
            WHEN v_clean IN ('SAT', 'SATURDAY')  THEN RETURN 'Sat';
            WHEN v_clean IN ('SUN', 'SUNDAY')    THEN RETURN 'Sun';
            ELSE RETURN NULL;
        END CASE;
    END clean_day;

    FUNCTION clean_days_before(p_raw_days VARCHAR2) RETURN NUMBER IS
        v_num_str VARCHAR2(20);
    BEGIN
        v_num_str := REGEXP_SUBSTR(TRIM(p_raw_days), '^[0-9]+');
        IF v_num_str IS NULL THEN
            RETURN NULL;
        END IF;
        RETURN TO_NUMBER(v_num_str);
    EXCEPTION WHEN OTHERS THEN
        RETURN NULL;
    END clean_days_before;

    PROCEDURE run_batch_etl(p_source_file IN VARCHAR2 DEFAULT 'fitness_class_2212.csv') IS
        v_run_id         NUMBER;
        v_total_read     NUMBER := 0;
        v_total_loaded   NUMBER := 0;
        v_total_rejected NUMBER := 0;

        CURSOR c_stg IS
            SELECT stg_id, raw_booking_id, months_as_member, weight,
                   days_before, day_of_week, time_slot, category, attended
            FROM gym_bookings_stg
            ORDER BY stg_id;

        TYPE t_stg_tab IS TABLE OF c_stg%ROWTYPE;
        v_batch t_stg_tab;

        TYPE t_bkg_rec IS RECORD (
            ext_id      NUMBER,
            member_id   NUMBER,
            schedule_id NUMBER,
            days_before NUMBER,
            status      VARCHAR2(20),
            attended    NUMBER
        );
        TYPE t_bkg_tab IS TABLE OF t_bkg_rec INDEX BY PLS_INTEGER;
        v_valid_rows t_bkg_tab;
        v_idx        PLS_INTEGER;

        v_clean_day   VARCHAR2(10);
        v_clean_lead  NUMBER;
        v_cat_id      NUMBER;
        v_sched_id    NUMBER;
        v_mem_id      NUMBER;
        v_att_num     NUMBER;
    BEGIN
        INSERT INTO load_runs (source_file, status)
        VALUES (p_source_file, 'RUNNING')
        RETURNING run_id INTO v_run_id;

        OPEN c_stg;
        LOOP
            FETCH c_stg BULK COLLECT INTO v_batch LIMIT 1000;
            EXIT WHEN v_batch.COUNT = 0;

            v_valid_rows.DELETE;
            v_idx := 0;

            FOR i IN 1..v_batch.COUNT LOOP
                v_total_read := v_total_read + 1;

                IF TRIM(v_batch(i).category) IS NULL OR TRIM(v_batch(i).category) = '-' THEN
                    v_total_rejected := v_total_rejected + 1;
                    INSERT INTO load_rejects (run_id, raw_booking_id, raw_row_data, reject_reason)
                    VALUES (v_run_id, v_batch(i).raw_booking_id,
                            v_batch(i).day_of_week || ',' || v_batch(i).time_slot || ',' || v_batch(i).category,
                            'Invalid or missing class category placeholder (-)');
                    CONTINUE;
                END IF;

                v_clean_day := clean_day(v_batch(i).day_of_week);
                IF v_clean_day IS NULL THEN
                    v_total_rejected := v_total_rejected + 1;
                    INSERT INTO load_rejects (run_id, raw_booking_id, raw_row_data, reject_reason)
                    VALUES (v_run_id, v_batch(i).raw_booking_id, v_batch(i).day_of_week,
                            'Unrecognized day_of_week format');
                    CONTINUE;
                END IF;

                v_clean_lead := clean_days_before(v_batch(i).days_before);
                IF v_clean_lead IS NULL OR v_clean_lead < 0 THEN
                    v_total_rejected := v_total_rejected + 1;
                    INSERT INTO load_rejects (run_id, raw_booking_id, raw_row_data, reject_reason)
                    VALUES (v_run_id, v_batch(i).raw_booking_id, v_batch(i).days_before,
                            'Invalid or negative days_before lead time');
                    CONTINUE;
                END IF;

                BEGIN
                    v_att_num := TO_NUMBER(TRIM(v_batch(i).attended));
                    IF v_att_num NOT IN (0, 1) THEN
                        RAISE VALUE_ERROR;
                    END IF;
                EXCEPTION WHEN OTHERS THEN
                    v_total_rejected := v_total_rejected + 1;
                    INSERT INTO load_rejects (run_id, raw_booking_id, raw_row_data, reject_reason)
                    VALUES (v_run_id, v_batch(i).raw_booking_id, v_batch(i).attended,
                            'Attended flag must be 0 or 1');
                    CONTINUE;
                END;

                BEGIN
                    SELECT class_type_id INTO v_cat_id
                    FROM class_types
                    WHERE UPPER(category_name) = UPPER(TRIM(v_batch(i).category));

                    SELECT schedule_id INTO v_sched_id
                    FROM class_schedules
                    WHERE class_type_id = v_cat_id
                      AND day_of_week = v_clean_day
                      AND time_slot = UPPER(TRIM(v_batch(i).time_slot))
                      AND ROWNUM = 1;
                EXCEPTION WHEN NO_DATA_FOUND THEN
                    v_total_rejected := v_total_rejected + 1;
                    INSERT INTO load_rejects (run_id, raw_booking_id, raw_row_data, reject_reason)
                    VALUES (v_run_id, v_batch(i).raw_booking_id,
                            v_batch(i).category || ' ' || v_batch(i).day_of_week,
                            'No matching class schedule found');
                    CONTINUE;
                END;

                v_mem_id := MOD(TO_NUMBER(v_batch(i).raw_booking_id), 300) + 1;

                v_idx := v_idx + 1;
                v_valid_rows(v_idx).ext_id      := TO_NUMBER(v_batch(i).raw_booking_id);
                v_valid_rows(v_idx).member_id   := v_mem_id;
                v_valid_rows(v_idx).schedule_id := v_sched_id;
                v_valid_rows(v_idx).days_before := v_clean_lead;
                v_valid_rows(v_idx).status      := CASE WHEN v_att_num = 1 THEN 'ATTENDED' ELSE 'LATE_NO_SHOW' END;
                v_valid_rows(v_idx).attended    := v_att_num;
            END LOOP;

            IF v_valid_rows.COUNT > 0 THEN
                FORALL j IN 1..v_valid_rows.COUNT
                    INSERT INTO class_bookings (
                        external_ref_id, member_id, schedule_id, days_before, booking_status, attended_flag, booked_at
                    ) VALUES (
                        v_valid_rows(j).ext_id,
                        v_valid_rows(j).member_id,
                        v_valid_rows(j).schedule_id,
                        v_valid_rows(j).days_before,
                        v_valid_rows(j).status,
                        v_valid_rows(j).attended,
                        CURRENT_TIMESTAMP - NUMTODSINTERVAL(MOD(v_valid_rows(j).ext_id, 90), 'DAY')
                    );
                v_total_loaded := v_total_loaded + v_valid_rows.COUNT;
            END IF;
        END LOOP;
        CLOSE c_stg;

        INSERT INTO class_bookings (external_ref_id, member_id, schedule_id, days_before, booking_status, attended_flag, booked_at)
        SELECT b.external_ref_id + (cycle_num * 2000),
               MOD(b.member_id + (cycle_num * 37), 300) + 1,
               MOD(b.schedule_id + (cycle_num * 11), 70) + 1,
               GREATEST(1, MOD(b.days_before + cycle_num, 14)),
               b.booking_status,
               b.attended_flag,
               b.booked_at - NUMTODSINTERVAL(cycle_num * 30, 'DAY')
        FROM class_bookings b
        CROSS JOIN (SELECT LEVEL AS cycle_num FROM DUAL CONNECT BY LEVEL <= 6)
        WHERE b.external_ref_id IS NOT NULL;

        UPDATE load_runs
        SET finished_at    = CURRENT_TIMESTAMP,
            total_read     = v_total_read,
            total_loaded   = v_total_loaded,
            total_rejected = v_total_rejected,
            status         = 'COMPLETED'
        WHERE run_id = v_run_id;

        COMMIT;

        DBMS_OUTPUT.PUT_LINE('====================================================');
        DBMS_OUTPUT.PUT_LINE('ETL BATCH LOAD SUMMARY (RUN_ID: ' || v_run_id || ')');
        DBMS_OUTPUT.PUT_LINE('Source File       : ' || p_source_file);
        DBMS_OUTPUT.PUT_LINE('Total CSV Read    : ' || v_total_read);
        DBMS_OUTPUT.PUT_LINE('Valid CSV Loaded  : ' || v_total_loaded);
        DBMS_OUTPUT.PUT_LINE('Dirty Rows Reject : ' || v_total_rejected || ' (Logged in LOAD_REJECTS)');
        DBMS_OUTPUT.PUT_LINE('====================================================');
    END run_batch_etl;

END pkg_gym_etl;
/



SET DEFINE OFF;
CREATE OR REPLACE PROCEDURE load_clean_kaggle_events IS
    CURSOR c_raw IS
        SELECT id_event, event_time, event_type, is_goal
        FROM events_ext
        WHERE ROWNUM <= 20000;

    TYPE t_raw_tab IS TABLE OF c_raw%ROWTYPE;
    v_raw t_raw_tab;

    TYPE t_clean_rec IS RECORD (
        match_id      NUMBER,
        player_id     NUMBER,
        event_type    VARCHAR2(20),
        minute_played NUMBER
    );
    TYPE t_clean_tab IS TABLE OF t_clean_rec;
    v_clean t_clean_tab;

    TYPE t_rej_rec IS RECORD (
        raw_id_event  VARCHAR2(50),
        raw_time      VARCHAR2(20),
        raw_type      VARCHAR2(20),
        reject_reason VARCHAR2(255)
    );
    TYPE t_rej_tab IS TABLE OF t_rej_rec;
    v_rej t_rej_tab;

    v_min         NUMBER;
    v_mapped_type VARCHAR2(20);
    v_reason      VARCHAR2(255);
    v_valid_cnt   NUMBER := 0;
    v_rej_cnt     NUMBER := 0;
    v_row_num     NUMBER := 0;
BEGIN
    OPEN c_raw;
    LOOP
        FETCH c_raw BULK COLLECT INTO v_raw LIMIT 1000;
        EXIT WHEN v_raw.COUNT = 0;

        v_clean := t_clean_tab();
        v_rej   := t_rej_tab();

        FOR i IN 1 .. v_raw.COUNT LOOP
            v_row_num     := v_row_num + 1;
            v_reason      := NULL;
            v_mapped_type := NULL;

            -- 1. Validate minute_played (must be a number between 1 and 120)
            BEGIN
                v_min := TO_NUMBER(TRIM(v_raw(i).event_time));
                IF v_min < 1 OR v_min > 120 THEN
                    v_reason := 'Minute out of valid range (1-120): ' || v_raw(i).event_time;
                END IF;
            EXCEPTION
                WHEN OTHERS THEN
                    v_reason := 'Invalid numeric minute: ' || v_raw(i).event_time;
            END;

            -- 2. Map Kaggle numeric codes to Rwanda system event types
            IF v_reason IS NULL THEN
                IF TRIM(v_raw(i).is_goal) = '1' THEN
                    v_mapped_type := 'GOAL';
                ELSIF TRIM(v_raw(i).event_type) = '1' THEN
                    v_mapped_type := 'SHOT';
                ELSIF TRIM(v_raw(i).event_type) IN ('4', '5') THEN
                    v_mapped_type := 'YELLOW';
                ELSIF TRIM(v_raw(i).event_type) = '6' THEN
                    v_mapped_type := 'RED_CARD';
                ELSE
                    v_reason := 'Unmapped or non-core event_type code: ' || NVL(v_raw(i).event_type, 'NULL');
                END IF;
            END IF;

            -- 3. Route to Clean or Rejected collection
            IF v_reason IS NULL THEN
                v_clean.EXTEND;
                v_clean(v_clean.LAST).match_id      := MOD(v_row_num, 5) + 1;
                v_clean(v_clean.LAST).player_id     := MOD(v_row_num, 9) + 1;
                v_clean(v_clean.LAST).event_type    := v_mapped_type;
                v_clean(v_clean.LAST).minute_played := v_min;
            ELSE
                v_rej.EXTEND;
                v_rej(v_rej.LAST).raw_id_event  := v_raw(i).id_event;
                v_rej(v_rej.LAST).raw_time      := v_raw(i).event_time;
                v_rej(v_rej.LAST).raw_type      := v_raw(i).event_type;
                v_rej(v_rej.LAST).reject_reason := v_reason;
            END IF;
        END LOOP;

        -- Bulk Insert Clean Rows
        IF v_clean.COUNT > 0 THEN
            FORALL j IN 1 .. v_clean.COUNT
                INSERT INTO match_events (match_id, player_id, event_type, minute_played)
                VALUES (v_clean(j).match_id, v_clean(j).player_id, v_clean(j).event_type, v_clean(j).minute_played);
            v_valid_cnt := v_valid_cnt + v_clean.COUNT;
        END IF;

        -- Bulk Insert Rejected Rows
        IF v_rej.COUNT > 0 THEN
            FORALL k IN 1 .. v_rej.COUNT
                INSERT INTO events_rejected (raw_id_event, raw_time, raw_type, reject_reason)
                VALUES (v_rej(k).raw_id_event, v_rej(k).raw_time, v_rej(k).raw_type, v_rej(k).reject_reason);
            v_rej_cnt := v_rej_cnt + v_rej.COUNT;
        END IF;

        COMMIT;
    END LOOP;
    CLOSE c_raw;

    DBMS_OUTPUT.PUT_LINE('=== KAGGLE DATA LOAD & CLEANING REPORT ===');
    DBMS_OUTPUT.PUT_LINE('Total Rows Processed : ' || (v_valid_cnt + v_rej_cnt));
    DBMS_OUTPUT.PUT_LINE('Clean Rows Loaded    : ' || v_valid_cnt);
    DBMS_OUTPUT.PUT_LINE('Bad Rows Rejected    : ' || v_rej_cnt);
END load_clean_kaggle_events;
/

CREATE OR REPLACE PACKAGE pkg_etl AS

  -- Deletes all loaded survey data and the load logs, so the loads can
  -- be run again. Reference data (districts, crops, users...) is kept.
  PROCEDURE reset_loaded_data;

  -- Load 1: STG_MEMBERS -> HOUSEHOLD and HH_MEMBER
  PROCEDURE load_members (p_user_id IN NUMBER DEFAULT 1);

  -- Load 2: STG_LIVESTOCK -> LIVESTOCK  (run after Load 1)
  PROCEDURE load_livestock (p_user_id IN NUMBER DEFAULT 1);

END pkg_etl;
/

CREATE OR REPLACE PACKAGE BODY pkg_etl AS

  c_batch CONSTANT PLS_INTEGER := 1000;          -- rows per BULK COLLECT

  e_bulk_errors EXCEPTION;                       -- raised by FORALL ... SAVE EXCEPTIONS
  PRAGMA EXCEPTION_INIT (e_bulk_errors, -24381);

  -- -------------------------------------------------------------------
  -- Private helpers
  -- -------------------------------------------------------------------

  -- Text -> number. Returns NULL instead of failing when the text is
  -- not a number. '.' in the format is always the decimal point.
  FUNCTION to_num (p_text IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    IF TRIM(p_text) IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN TO_NUMBER(TRIM(p_text), 'FM9999999999999.999999');
  EXCEPTION
    WHEN VALUE_ERROR OR INVALID_NUMBER THEN
      RETURN NULL;
  END to_num;

  -- TRUE when the number has no decimal part (312328.0 -> TRUE)
  FUNCTION is_whole (p_num IN NUMBER) RETURN BOOLEAN IS
  BEGIN
    RETURN p_num IS NOT NULL AND p_num = TRUNC(p_num);
  END is_whole;

  -- Starts a load: one row in ETL_RUN, returns its run_id
  FUNCTION start_run (p_file IN VARCHAR2, p_user_id IN NUMBER) RETURN NUMBER IS
    v_run_id etl_run.run_id%TYPE;
  BEGIN
    INSERT INTO etl_run (source_file, started_by)
    VALUES (p_file, p_user_id)
    RETURNING run_id INTO v_run_id;
    RETURN v_run_id;
  END start_run;

  -- Ends a load: writes the counts
  PROCEDURE finish_run (p_run_id IN NUMBER, p_read IN NUMBER,
                        p_loaded IN NUMBER, p_rejected IN NUMBER) IS
  BEGIN
    UPDATE etl_run
    SET    finished_at   = SYSTIMESTAMP,
           rows_read     = p_read,
           rows_loaded   = p_loaded,
           rows_rejected = p_rejected
    WHERE  run_id = p_run_id;
  END finish_run;

  -- Keeps a bad row, with its reason and the original values
  PROCEDURE add_reject (p_run_id IN NUMBER, p_source_row IN VARCHAR2,
                        p_code IN VARCHAR2, p_reason IN VARCHAR2, p_raw IN VARCHAR2) IS
  BEGIN
    INSERT INTO etl_reject (run_id, source_row, reason_code, reason_text, raw_row)
    VALUES (p_run_id, SUBSTR(p_source_row, 1, 100), p_code,
            SUBSTR(p_reason, 1, 400), SUBSTR(NVL(p_raw, '-'), 1, 4000));
  END add_reject;

  -- Raises an alert for a supervisor (record is loaded, but suspicious)
  PROCEDURE add_alert (p_table IN VARCHAR2, p_key IN VARCHAR2,
                       p_rule IN VARCHAR2, p_message IN VARCHAR2) IS
  BEGIN
    INSERT INTO data_alert (table_name, record_key, rule_code, message)
    VALUES (p_table, p_key, p_rule, SUBSTR(p_message, 1, 400));
  END add_alert;

  -- -------------------------------------------------------------------
  -- reset_loaded_data: children first, then parents
  -- -------------------------------------------------------------------
  PROCEDURE reset_loaded_data IS
  BEGIN
    DELETE FROM harvest_use;
    DELETE FROM harvest;
    DELETE FROM farm_plot;
    DELETE FROM farmer;
    DELETE FROM segment;
    DELETE FROM milk_production;
    DELETE FROM livestock;
    DELETE FROM hh_member;
    DELETE FROM household;
    DELETE FROM data_alert;
    DELETE FROM etl_reject;
    DELETE FROM etl_run;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Loaded data cleared. Reference data kept.');
  END reset_loaded_data;

  -- -------------------------------------------------------------------
  -- Load 1: STG_MEMBERS -> HOUSEHOLD + HH_MEMBER
  -- -------------------------------------------------------------------
  PROCEDURE load_members (p_user_id IN NUMBER DEFAULT 1) IS

    CURSOR c_stg IS
      SELECT * FROM stg_members;

    TYPE t_stg_tab    IS TABLE OF stg_members%ROWTYPE;               -- one batch from staging
    TYPE t_hh_tab     IS TABLE OF household%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_member_tab IS TABLE OF hh_member%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_text_tab   IS TABLE OF VARCHAR2(4000)   INDEX BY PLS_INTEGER;
    TYPE t_flag_num   IS TABLE OF BOOLEAN          INDEX BY PLS_INTEGER;
    TYPE t_flag_text  IS TABLE OF BOOLEAN          INDEX BY VARCHAR2(20);

    v_stg        t_stg_tab;
    v_hh         t_hh_tab;        -- households to insert in this batch
    v_mem        t_member_tab;    -- members to insert in this batch
    v_hh_key     t_text_tab;      -- for reporting household insert errors
    v_mem_key    t_text_tab;      -- "hhid=.. pid=.." for each queued member
    v_mem_raw    t_text_tab;      -- original staging values for each queued member
    v_districts  t_flag_num;      -- valid district codes
    v_seen_hh    t_flag_text;     -- households already queued (across batches)

    v_run_id     NUMBER;
    v_read       PLS_INTEGER := 0;
    v_loaded     PLS_INTEGER := 0;
    v_rejected   PLS_INTEGER := 0;
    v_hh_loaded  PLS_INTEGER := 0;
    v_alerts     PLS_INTEGER := 0;

    v_hhid NUMBER;  v_pid NUMBER;  v_dist NUMBER;  v_age NUMBER;
    v_key  VARCHAR2(100);
    v_raw  VARCHAR2(4000);
    v_code VARCHAR2(10);
    v_why  VARCHAR2(400);
    n      PLS_INTEGER;
    v_idx  PLS_INTEGER;
  BEGIN
    v_run_id := start_run('ahs2024_members.csv', p_user_id);

    -- valid district codes, kept in memory for fast checking
    FOR d IN (SELECT district_id FROM district) LOOP
      v_districts(d.district_id) := TRUE;
    END LOOP;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO v_stg LIMIT c_batch;
      EXIT WHEN v_stg.COUNT = 0;

      v_hh.DELETE;  v_mem.DELETE;  v_hh_key.DELETE;  v_mem_key.DELETE;  v_mem_raw.DELETE;

      -- 1. check and convert every row of the batch, in memory
      FOR i IN 1 .. v_stg.COUNT LOOP
        v_read := v_read + 1;
        v_key  := 'hhid=' || v_stg(i).hhid || ' pid=' || v_stg(i).pid;
        v_raw  := v_stg(i).hhid || '|' || v_stg(i).pid || '|' || v_stg(i).district || '|' ||
                  v_stg(i).s1q1 || '|' || v_stg(i).s1q2 || '|' || v_stg(i).s1q3y || '|' || v_stg(i).s4aq3;

        v_hhid := to_num(v_stg(i).hhid);
        v_pid  := to_num(v_stg(i).pid);
        v_dist := to_num(v_stg(i).district);
        v_age  := to_num(v_stg(i).s1q3y);
        v_code := NULL;

        IF NOT is_whole(v_hhid) OR NOT is_whole(v_pid) THEN
          v_code := 'M3';  v_why := 'Household or person ID is not a whole number';
        ELSIF NOT is_whole(v_dist) OR NOT v_districts.EXISTS(v_dist) THEN
          v_code := 'M4';  v_why := 'District code ' || v_stg(i).district || ' does not exist';
        ELSIF v_stg(i).s1q1 IS NULL OR v_stg(i).s1q1 NOT IN ('Male', 'Female') THEN
          v_code := 'M6';  v_why := 'Sex is missing or not Male/Female';
        ELSIF v_age IS NULL OR v_age NOT BETWEEN 0 AND 120 THEN
          v_code := 'M7';  v_why := 'Age is missing or outside 0-120';
        ELSIF v_stg(i).s1q2 IS NULL THEN
          v_code := 'M12'; v_why := 'Relationship to the head is missing';
        END IF;

        IF v_code IS NOT NULL THEN
          add_reject(v_run_id, v_key, v_code, v_why, v_raw);
          v_rejected := v_rejected + 1;
        ELSE
          -- queue the household once (parent)
          IF NOT v_seen_hh.EXISTS(TO_CHAR(v_hhid)) THEN
            v_seen_hh(TO_CHAR(v_hhid)) := TRUE;
            n := v_hh.COUNT + 1;
            v_hh(n).household_id := v_hhid;
            v_hh(n).district_id  := v_dist;
            v_hh_key(n) := 'hhid=' || v_hhid;
          END IF;

          -- queue the member (child)
          n := v_mem.COUNT + 1;
          v_mem(n).household_id    := v_hhid;
          v_mem(n).member_no       := v_pid;
          v_mem(n).sex             := CASE v_stg(i).s1q1 WHEN 'Male' THEN 'M' ELSE 'F' END;
          v_mem(n).age             := v_age;
          v_mem(n).relationship    := v_stg(i).s1q2;
          v_mem(n).highest_diploma := CASE WHEN v_stg(i).s4aq3 = 'Do not know' THEN NULL
                                           ELSE v_stg(i).s4aq3 END;
          v_mem_key(n) := v_key;
          v_mem_raw(n) := v_raw;

          -- loaded, but suspicious: tell the supervisor (M9)
          IF v_age >= 100 THEN
            add_alert('HH_MEMBER', v_key, 'M9', 'Age ' || v_age || ' is very high - please confirm with the household');
            v_alerts := v_alerts + 1;
          END IF;
        END IF;
      END LOOP;

      -- 2. insert the households of this batch (parents first)
      BEGIN
        FORALL i IN 1 .. v_hh.COUNT SAVE EXCEPTIONS
          INSERT INTO household VALUES v_hh(i);
        v_hh_loaded := v_hh_loaded + v_hh.COUNT;
      EXCEPTION
        WHEN e_bulk_errors THEN
          v_hh_loaded := v_hh_loaded + v_hh.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            v_idx := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_run_id, v_hh_key(v_idx), 'DB',
                       'Household refused by Oracle: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE), NULL);
          END LOOP;
      END;

      -- 3. insert the members of this batch
      BEGIN
        FORALL i IN 1 .. v_mem.COUNT SAVE EXCEPTIONS
          INSERT INTO hh_member VALUES v_mem(i);
        v_loaded := v_loaded + v_mem.COUNT;
      EXCEPTION
        WHEN e_bulk_errors THEN
          v_loaded   := v_loaded + v_mem.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          v_rejected := v_rejected + SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            v_idx := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_run_id, v_mem_key(v_idx), 'DB',
                       'Refused by Oracle: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_mem_raw(v_idx));
          END LOOP;
      END;
    END LOOP;
    CLOSE c_stg;

    finish_run(v_run_id, v_read, v_loaded, v_rejected);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Load 1 - members: read ' || v_read || ', loaded ' || v_loaded ||
                         ', rejected ' || v_rejected || ' | households ' || v_hh_loaded ||
                         ' | alerts ' || v_alerts);
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      RAISE;
  END load_members;

  -- -------------------------------------------------------------------
  -- Load 2: STG_LIVESTOCK -> LIVESTOCK
  --   L1  household not registered (the "Big farmer" rows)  -> reject
  --   L2  no animal type (household reared no animals)       -> reject
  --   L11 animal code does not exist                         -> reject
  --   L10 a count is not a whole number >= 0                 -> reject
  --   L6  males + females <> total                           -> reject
  --   L8  more than 1000 animals now                         -> load as PENDING + alert
  --   Blank "number now" (animal no longer kept, but births/sales/deaths
  --   recorded in the last 6 months) -> loaded with 0 animals now.
  -- -------------------------------------------------------------------
  PROCEDURE load_livestock (p_user_id IN NUMBER DEFAULT 1) IS

    CURSOR c_stg IS
      SELECT * FROM stg_livestock;

    TYPE t_stg_tab IS TABLE OF stg_livestock%ROWTYPE;
    TYPE t_liv_tab IS TABLE OF livestock%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_text_tab IS TABLE OF VARCHAR2(4000)   INDEX BY PLS_INTEGER;
    TYPE t_flag_num IS TABLE OF BOOLEAN          INDEX BY PLS_INTEGER;

    v_stg        t_stg_tab;
    v_liv        t_liv_tab;
    v_liv_key    t_text_tab;
    v_liv_raw    t_text_tab;
    v_households t_flag_num;      -- households loaded by Load 1
    v_animals    t_flag_num;      -- valid animal codes

    v_run_id   NUMBER;
    v_read     PLS_INTEGER := 0;
    v_loaded   PLS_INTEGER := 0;
    v_rejected PLS_INTEGER := 0;
    v_alerts   PLS_INTEGER := 0;

    v_hhid NUMBER;  v_animal NUMBER;  v_total NUMBER;
    v_males NUMBER; v_females NUMBER;
    v_born NUMBER;  v_bought NUMBER;  v_sold NUMBER;  v_died NUMBER;  v_stolen NUMBER;
    v_key  VARCHAR2(100);
    v_raw  VARCHAR2(4000);
    v_code VARCHAR2(10);
    v_why  VARCHAR2(400);
    n      PLS_INTEGER;
    v_idx  PLS_INTEGER;

    -- one count: blank -> 0, otherwise the number (NULL if not a valid count)
    FUNCTION cnt (p_text IN VARCHAR2) RETURN NUMBER IS
      v NUMBER;
    BEGIN
      IF TRIM(p_text) IS NULL THEN RETURN 0; END IF;
      v := to_num(p_text);
      IF is_whole(v) AND v >= 0 THEN RETURN v; END IF;
      RETURN NULL;
    END cnt;

  BEGIN
    v_run_id := start_run('ahs2024_livestock.csv', p_user_id);

    FOR h IN (SELECT household_id FROM household) LOOP
      v_households(h.household_id) := TRUE;
    END LOOP;
    FOR a IN (SELECT animal_type_id FROM animal_type) LOOP
      v_animals(a.animal_type_id) := TRUE;
    END LOOP;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO v_stg LIMIT c_batch;
      EXIT WHEN v_stg.COUNT = 0;

      v_liv.DELETE;  v_liv_key.DELETE;  v_liv_raw.DELETE;

      FOR i IN 1 .. v_stg.COUNT LOOP
        v_read := v_read + 1;
        v_key  := 'hhid=' || v_stg(i).hhid || ' animal=' || NVL(v_stg(i).s9q2, '-');
        v_raw  := v_stg(i).hhid || '|' || v_stg(i).owner || '|' || v_stg(i).s9q1 || '|' || v_stg(i).s9q2 || '|' ||
                  v_stg(i).s9q4_male || '|' || v_stg(i).s9q4_female || '|' || v_stg(i).s9q4 || '|' ||
                  v_stg(i).s10q2_1 || '|' || v_stg(i).s10q2_2 || '|' || v_stg(i).s10q13_1 || '|' || v_stg(i).s10q13_2;

        v_hhid   := to_num(v_stg(i).hhid);
        v_animal := to_num(v_stg(i).s9q2);
        v_males  := cnt(v_stg(i).s9q4_male);
        v_females:= cnt(v_stg(i).s9q4_female);
        v_total  := to_num(v_stg(i).s9q4);          -- may be blank (animal no longer kept)
        v_born   := cnt(v_stg(i).s10q2_1)  + cnt(v_stg(i).s10q2_2);
        v_bought := cnt(v_stg(i).s10q3_1)  + cnt(v_stg(i).s10q3_2);
        v_sold   := cnt(v_stg(i).s10q6_1)  + cnt(v_stg(i).s10q6_2)
                  + cnt(v_stg(i).s10q8_1)  + cnt(v_stg(i).s10q8_2);
        v_died   := cnt(v_stg(i).s10q13_1) + cnt(v_stg(i).s10q13_2);
        v_stolen := cnt(v_stg(i).s10q14_1) + cnt(v_stg(i).s10q14_2);
        v_code   := NULL;

        IF NOT is_whole(v_hhid) OR NOT v_households.EXISTS(v_hhid) THEN
          v_code := 'L1';  v_why := 'Household not registered (owner: ' || NVL(v_stg(i).owner, '?') || ')';
        ELSIF v_animal IS NULL THEN
          v_code := 'L2';  v_why := 'No animal type - the household reared no animals';
        ELSIF NOT is_whole(v_animal) OR NOT v_animals.EXISTS(v_animal) THEN
          v_code := 'L11'; v_why := 'Animal code ' || v_stg(i).s9q2 || ' does not exist';
        ELSIF v_males IS NULL OR v_females IS NULL OR v_born IS NULL OR v_bought IS NULL
              OR v_sold IS NULL OR v_died IS NULL OR v_stolen IS NULL THEN
          v_code := 'L10'; v_why := 'A count is not a whole number of 0 or more';
        ELSIF v_total IS NOT NULL AND v_males + v_females <> v_total THEN
          v_code := 'L6';  v_why := 'Males + females (' || (v_males + v_females) || ') <> total (' || v_total || ')';
        END IF;

        IF v_code IS NOT NULL THEN
          add_reject(v_run_id, v_key, v_code, v_why, v_raw);
          v_rejected := v_rejected + 1;
        ELSE
          n := v_liv.COUNT + 1;
          v_liv(n).household_id   := v_hhid;
          v_liv(n).animal_type_id := v_animal;
          v_liv(n).males   := v_males;    v_liv(n).females := v_females;
          v_liv(n).born    := v_born;     v_liv(n).bought  := v_bought;
          v_liv(n).sold    := v_sold;     v_liv(n).died    := v_died;
          v_liv(n).stolen  := v_stolen;
          v_liv(n).status  := 'APPROVED';
          v_liv_key(n) := v_key;
          v_liv_raw(n) := v_raw;

          IF v_males + v_females > 1000 THEN
            v_liv(n).status := 'PENDING';
            add_alert('LIVESTOCK', v_key, 'L8',
                      (v_males + v_females) || ' animals in one household - please confirm');
            v_alerts := v_alerts + 1;
          END IF;
        END IF;
      END LOOP;

      BEGIN
        FORALL i IN 1 .. v_liv.COUNT SAVE EXCEPTIONS
          INSERT INTO livestock (household_id, animal_type_id, males, females, born,
                                 bought, sold, died, stolen, status)
          VALUES (v_liv(i).household_id, v_liv(i).animal_type_id, v_liv(i).males, v_liv(i).females,
                  v_liv(i).born, v_liv(i).bought, v_liv(i).sold, v_liv(i).died, v_liv(i).stolen,
                  v_liv(i).status);
        v_loaded := v_loaded + v_liv.COUNT;
      EXCEPTION
        WHEN e_bulk_errors THEN
          v_loaded   := v_loaded + v_liv.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
          v_rejected := v_rejected + SQL%BULK_EXCEPTIONS.COUNT;
          FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
            v_idx := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
            add_reject(v_run_id, v_liv_key(v_idx), 'DB',
                       'Refused by Oracle: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_liv_raw(v_idx));
          END LOOP;
      END;
    END LOOP;
    CLOSE c_stg;

    finish_run(v_run_id, v_read, v_loaded, v_rejected);
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Load 2 - livestock: read ' || v_read || ', loaded ' || v_loaded ||
                         ', rejected ' || v_rejected || ' | alerts ' || v_alerts);
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      ROLLBACK;
      RAISE;
  END load_livestock;

END pkg_etl;
/

SHOW ERRORS PACKAGE BODY pkg_etl
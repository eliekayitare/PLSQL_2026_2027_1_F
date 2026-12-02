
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
CREATE OR REPLACE PROCEDURE load_livestock (p_user_id IN NUMBER DEFAULT 1) IS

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
    v := pkg_etl.to_num(p_text);
    IF pkg_etl.is_whole(v) AND v >= 0 THEN RETURN v; END IF;
    RETURN NULL;
  END cnt;

BEGIN
  v_run_id := pkg_etl.start_run('ahs2024_livestock.csv', p_user_id);

  FOR h IN (SELECT household_id FROM household) LOOP
    v_households(h.household_id) := TRUE;
  END LOOP;
  FOR a IN (SELECT animal_type_id FROM animal_type) LOOP
    v_animals(a.animal_type_id) := TRUE;
  END LOOP;

  OPEN c_stg;
  LOOP
    FETCH c_stg BULK COLLECT INTO v_stg LIMIT pkg_etl.c_batch;
    EXIT WHEN v_stg.COUNT = 0;

    v_liv.DELETE;  v_liv_key.DELETE;  v_liv_raw.DELETE;

    FOR i IN 1 .. v_stg.COUNT LOOP
      v_read := v_read + 1;
      v_key  := 'hhid=' || v_stg(i).hhid || ' animal=' || NVL(v_stg(i).s9q2, '-');
      v_raw  := v_stg(i).hhid || '|' || v_stg(i).owner || '|' || v_stg(i).s9q1 || '|' || v_stg(i).s9q2 || '|' ||
                v_stg(i).s9q4_male || '|' || v_stg(i).s9q4_female || '|' || v_stg(i).s9q4 || '|' ||
                v_stg(i).s10q2_1 || '|' || v_stg(i).s10q2_2 || '|' || v_stg(i).s10q13_1 || '|' || v_stg(i).s10q13_2;

      v_hhid   := pkg_etl.to_num(v_stg(i).hhid);
      v_animal := pkg_etl.to_num(v_stg(i).s9q2);
      v_males  := cnt(v_stg(i).s9q4_male);
      v_females:= cnt(v_stg(i).s9q4_female);
      v_total  := pkg_etl.to_num(v_stg(i).s9q4);          -- may be blank (animal no longer kept)
      v_born   := cnt(v_stg(i).s10q2_1)  + cnt(v_stg(i).s10q2_2);
      v_bought := cnt(v_stg(i).s10q3_1)  + cnt(v_stg(i).s10q3_2);
      v_sold   := cnt(v_stg(i).s10q6_1)  + cnt(v_stg(i).s10q6_2)
                + cnt(v_stg(i).s10q8_1)  + cnt(v_stg(i).s10q8_2);
      v_died   := cnt(v_stg(i).s10q13_1) + cnt(v_stg(i).s10q13_2);
      v_stolen := cnt(v_stg(i).s10q14_1) + cnt(v_stg(i).s10q14_2);
      v_code   := NULL;

      IF NOT pkg_etl.is_whole(v_hhid) OR NOT v_households.EXISTS(v_hhid) THEN
        v_code := 'L1';  v_why := 'Household not registered (owner: ' || NVL(v_stg(i).owner, '?') || ')';
      ELSIF v_animal IS NULL THEN
        v_code := 'L2';  v_why := 'No animal type - the household reared no animals';
      ELSIF NOT pkg_etl.is_whole(v_animal) OR NOT v_animals.EXISTS(v_animal) THEN
        v_code := 'L11'; v_why := 'Animal code ' || v_stg(i).s9q2 || ' does not exist';
      ELSIF v_males IS NULL OR v_females IS NULL OR v_born IS NULL OR v_bought IS NULL
            OR v_sold IS NULL OR v_died IS NULL OR v_stolen IS NULL THEN
        v_code := 'L10'; v_why := 'A count is not a whole number of 0 or more';
      ELSIF v_total IS NOT NULL AND v_males + v_females <> v_total THEN
        v_code := 'L6';  v_why := 'Males + females (' || (v_males + v_females) || ') <> total (' || v_total || ')';
      END IF;

      IF v_code IS NOT NULL THEN
        pkg_etl.add_reject(v_run_id, v_key, v_code, v_why, v_raw);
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
          pkg_etl.add_alert('LIVESTOCK', v_key, 'L8',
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
      WHEN pkg_etl.e_bulk_errors THEN
        v_loaded   := v_loaded + v_liv.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
        v_rejected := v_rejected + SQL%BULK_EXCEPTIONS.COUNT;
        FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
          v_idx := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
          pkg_etl.add_reject(v_run_id, v_liv_key(v_idx), 'DB',
                     'Refused by Oracle: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_liv_raw(v_idx));
        END LOOP;
    END;
  END LOOP;
  CLOSE c_stg;

  pkg_etl.finish_run(v_run_id, v_read, v_loaded, v_rejected);
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Load 2 - livestock: read ' || v_read || ', loaded ' || v_loaded ||
                       ', rejected ' || v_rejected || ' | alerts ' || v_alerts);
EXCEPTION
  WHEN OTHERS THEN
    IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
    ROLLBACK;
    RAISE;
END load_livestock;
/

SHOW ERRORS PROCEDURE load_livestock
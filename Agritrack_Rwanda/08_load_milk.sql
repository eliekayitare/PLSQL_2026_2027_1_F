
-- -------------------------------------------------------------------
-- Load 3: STG_MILK -> MILK_PRODUCTION
--   One staging row = one household x month, with 3 breed column groups
--   (_1 exotic, _2 cross, _3 local). 1NF: each breed with lactating
--   cows becomes its own MILK_PRODUCTION row (animal_type_id 1, 2, 3).
--   K1  no month (no milk produced)                -> reject (skipped)
--   K2  month given but no lactating cows          -> reject (skipped)
--   K9  household has no cattle in LIVESTOCK       -> reject (rule 9)
--   K12 a number is not valid                      -> reject
--   K7  cows lactating but 0 days                  -> reject
--   K6  more than 31 lactating days                -> reject
--   K5  uses do not add up to litres (> 1 litre)   -> reject (rule 9)
--   K8  same household + breed + month twice       -> reject
--   K10 more than 30 litres per cow per day        -> load PENDING + alert
--   K13 price "don't know" code (99, 999...)       -> load with price NULL
-- -------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE load_milk (p_user_id IN NUMBER DEFAULT 1) IS

  CURSOR c_stg IS
    SELECT * FROM stg_milk;

  TYPE t_stg_tab  IS TABLE OF stg_milk%ROWTYPE;
  TYPE t_milk_tab IS TABLE OF milk_production%ROWTYPE INDEX BY PLS_INTEGER;
  TYPE t_text_tab IS TABLE OF VARCHAR2(4000)          INDEX BY PLS_INTEGER;
  TYPE t_flag_num IS TABLE OF BOOLEAN                 INDEX BY PLS_INTEGER;
  TYPE t_flag_txt IS TABLE OF BOOLEAN                 INDEX BY VARCHAR2(40);

  v_stg        t_stg_tab;
  v_milk       t_milk_tab;
  v_milk_key   t_text_tab;
  v_milk_raw   t_text_tab;
  v_households t_flag_num;     -- households from Load 1
  v_cattle     t_flag_num;     -- households with cattle now (Load 2)
  v_seen       t_flag_txt;     -- household|breed|month already queued

  v_run_id   NUMBER;
  v_read     PLS_INTEGER := 0;
  v_loaded   PLS_INTEGER := 0;
  v_rejected PLS_INTEGER := 0;
  v_alerts   PLS_INTEGER := 0;

  v_hhid  NUMBER;
  v_month DATE;
  v_found BOOLEAN;
  v_idx   PLS_INTEGER;

  -- month code (1-12) -> first day of that month (from the NISR labels)
  FUNCTION month_of (p_code IN NUMBER) RETURN DATE IS
  BEGIN
    RETURN CASE p_code
             WHEN 1  THEN DATE '2024-02-01'  WHEN 2  THEN DATE '2024-01-01'
             WHEN 3  THEN DATE '2023-12-01'  WHEN 4  THEN DATE '2023-11-01'
             WHEN 5  THEN DATE '2023-10-01'  WHEN 6  THEN DATE '2023-09-01'
             WHEN 7  THEN DATE '2024-08-01'  WHEN 8  THEN DATE '2024-07-01'
             WHEN 9  THEN DATE '2024-06-01'  WHEN 10 THEN DATE '2024-05-01'
             WHEN 11 THEN DATE '2024-04-01'  WHEN 12 THEN DATE '2024-03-01'
           END;
  END month_of;

  -- blank -> 0 for the use columns
  FUNCTION zero_if_blank (p_text IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    IF TRIM(p_text) IS NULL THEN RETURN 0; END IF;
    RETURN pkg_etl.to_num(p_text);
  END zero_if_blank;

  -- handles one breed group of one staging row
  PROCEDURE handle_breed (p_breed IN NUMBER, p_breed_name IN VARCHAR2,
                          p_cows IN VARCHAR2, p_days IN VARCHAR2, p_litres IN VARCHAR2,
                          p_consumed IN VARCHAR2, p_sold IN VARCHAR2, p_price IN VARCHAR2,
                          p_gift IN VARCHAR2, p_other IN VARCHAR2, p_stg_hhid IN VARCHAR2,
                          p_stg_month IN VARCHAR2) IS
    v_cows NUMBER := pkg_etl.to_num(p_cows);
    v_days NUMBER := pkg_etl.to_num(p_days);
    v_lit  NUMBER := pkg_etl.to_num(p_litres);
    v_con  NUMBER := zero_if_blank(p_consumed);
    v_sol  NUMBER := zero_if_blank(p_sold);
    v_gif  NUMBER := zero_if_blank(p_gift);
    v_oth  NUMBER := zero_if_blank(p_other);
    v_pri  NUMBER := pkg_etl.to_num(p_price);
    v_key  VARCHAR2(100);
    v_raw  VARCHAR2(4000);
    v_seen_key VARCHAR2(40);
    v_code VARCHAR2(10);
    v_why  VARCHAR2(400);
    n      PLS_INTEGER;
  BEGIN
    IF v_cows IS NULL OR v_cows <= 0 THEN
      RETURN;                                  -- no lactating cows of this breed
    END IF;
    v_found    := TRUE;
    v_key      := 'hhid=' || p_stg_hhid || ' month=' || p_stg_month || ' breed=' || p_breed_name;
    v_raw      := p_stg_hhid || '|' || p_stg_month || '|' || p_breed_name || '|' || p_cows || '|' ||
                  p_days || '|' || p_litres || '|' || p_consumed || '|' || p_sold || '|' ||
                  p_price || '|' || p_gift || '|' || p_other;
    v_seen_key := v_hhid || '|' || p_breed || '|' || TO_CHAR(v_month, 'YYYYMM');

    IF NOT v_cattle.EXISTS(v_hhid) THEN
      v_code := 'K9';  v_why := 'Milk recorded but the household has no cattle in LIVESTOCK';
    ELSIF NOT pkg_etl.is_whole(v_cows) OR v_lit IS NULL OR v_lit < 0
          OR v_con IS NULL OR v_sol IS NULL OR v_gif IS NULL OR v_oth IS NULL THEN
      v_code := 'K12'; v_why := 'A number (cows, litres or a use) is not valid';
    ELSIF v_days IS NULL OR v_days < 1 THEN
      v_code := 'K7';  v_why := 'Cows lactating but 0 days recorded';
    ELSIF v_days > 31 THEN
      v_code := 'K6';  v_why := v_days || ' lactating days in one month';
    ELSIF ABS(v_lit - (v_con + v_sol + v_gif + v_oth)) > 1 THEN
      v_code := 'K5';  v_why := 'Uses (' || (v_con + v_sol + v_gif + v_oth) || ' L) do not add up to ' || v_lit || ' L';
    ELSIF v_seen.EXISTS(v_seen_key) THEN
      v_code := 'K8';  v_why := 'Same household, breed and month already loaded';
    END IF;

    IF v_code IS NOT NULL THEN
      pkg_etl.add_reject(v_run_id, v_key, v_code, v_why, v_raw);
      v_rejected := v_rejected + 1;
      RETURN;
    END IF;

    v_seen(v_seen_key) := TRUE;
    IF v_pri IN (99, 999, 9999, 99999, 999999) OR v_pri <= 0 THEN
      v_pri := NULL;                           -- "don't know" -> unknown (K13)
    END IF;

    n := v_milk.COUNT + 1;
    v_milk(n).household_id    := v_hhid;
    v_milk(n).animal_type_id  := p_breed;
    v_milk(n).milk_month      := v_month;
    v_milk(n).lactating_cows  := v_cows;
    v_milk(n).lactating_days  := v_days;
    v_milk(n).litres_month    := v_lit;
    v_milk(n).litres_consumed := v_con;
    v_milk(n).litres_sold     := v_sol;
    v_milk(n).litres_gift     := v_gif;
    v_milk(n).litres_other    := v_oth;
    v_milk(n).price_per_litre := v_pri;
    v_milk(n).status          := 'APPROVED';
    v_milk_key(n) := v_key;
    v_milk_raw(n) := v_raw;

    IF v_lit / v_cows / v_days > 30 THEN
      v_milk(n).status := 'PENDING';
      pkg_etl.add_alert('MILK_PRODUCTION', v_key, 'K10',
                ROUND(v_lit / v_cows / v_days, 1) || ' litres per cow per day - please confirm');
      v_alerts := v_alerts + 1;
    END IF;
  END handle_breed;

BEGIN
  v_run_id := pkg_etl.start_run('ahs2024_milk.csv', p_user_id);

  FOR h IN (SELECT household_id FROM household) LOOP
    v_households(h.household_id) := TRUE;
  END LOOP;
  FOR c IN (SELECT DISTINCT household_id FROM livestock
            WHERE animal_type_id IN (1, 2, 3) AND males + females > 0) LOOP
    v_cattle(c.household_id) := TRUE;
  END LOOP;

  OPEN c_stg;
  LOOP
    FETCH c_stg BULK COLLECT INTO v_stg LIMIT pkg_etl.c_batch;
    EXIT WHEN v_stg.COUNT = 0;

    v_milk.DELETE;  v_milk_key.DELETE;  v_milk_raw.DELETE;

    FOR i IN 1 .. v_stg.COUNT LOOP
      v_read  := v_read + 1;
      v_hhid  := pkg_etl.to_num(v_stg(i).hhid);
      v_month := month_of(pkg_etl.to_num(v_stg(i).s11q1_2));

      IF NOT pkg_etl.is_whole(v_hhid) OR NOT v_households.EXISTS(v_hhid) THEN
        pkg_etl.add_reject(v_run_id, 'hhid=' || v_stg(i).hhid, 'K11', 'Household not registered', v_stg(i).hhid);
        v_rejected := v_rejected + 1;
      ELSIF v_month IS NULL THEN
        pkg_etl.add_reject(v_run_id, 'hhid=' || v_stg(i).hhid, 'K1',
                   'No month - the household produced no milk (skipped)', v_stg(i).hhid || '|' || v_stg(i).s11q1_2);
        v_rejected := v_rejected + 1;
      ELSE
        v_found := FALSE;
        handle_breed(1, 'Exotic', v_stg(i).s11q1_4_1, v_stg(i).s11q1_5_1, v_stg(i).s11q1_6_1,
                     v_stg(i).s11q1_7_1, v_stg(i).s11q1_8_1, v_stg(i).s11q1_9_1,
                     v_stg(i).s11q1_10_1, v_stg(i).s11q1_11_1, v_stg(i).hhid, v_stg(i).s11q1_2);
        handle_breed(2, 'Cross',  v_stg(i).s11q1_4_2, v_stg(i).s11q1_5_2, v_stg(i).s11q1_6_2,
                     v_stg(i).s11q1_7_2, v_stg(i).s11q1_8_2, v_stg(i).s11q1_9_2,
                     v_stg(i).s11q1_10_2, v_stg(i).s11q1_11_2, v_stg(i).hhid, v_stg(i).s11q1_2);
        handle_breed(3, 'Local',  v_stg(i).s11q1_4_3, v_stg(i).s11q1_5_3, v_stg(i).s11q1_6_3,
                     v_stg(i).s11q1_7_3, v_stg(i).s11q1_8_3, v_stg(i).s11q1_9_3,
                     v_stg(i).s11q1_10_3, v_stg(i).s11q1_11_3, v_stg(i).hhid, v_stg(i).s11q1_2);
        IF NOT v_found THEN
          pkg_etl.add_reject(v_run_id, 'hhid=' || v_stg(i).hhid || ' month=' || v_stg(i).s11q1_2, 'K2',
                     'Month given but no lactating cows (skipped)', v_stg(i).hhid || '|' || v_stg(i).s11q1_2);
          v_rejected := v_rejected + 1;
        END IF;
      END IF;
    END LOOP;

    BEGIN
      FORALL i IN 1 .. v_milk.COUNT SAVE EXCEPTIONS
        INSERT INTO milk_production (household_id, animal_type_id, milk_month, lactating_cows,
                                     lactating_days, litres_month, litres_consumed, litres_sold,
                                     litres_gift, litres_other, price_per_litre, status)
        VALUES (v_milk(i).household_id, v_milk(i).animal_type_id, v_milk(i).milk_month,
                v_milk(i).lactating_cows, v_milk(i).lactating_days, v_milk(i).litres_month,
                v_milk(i).litres_consumed, v_milk(i).litres_sold, v_milk(i).litres_gift,
                v_milk(i).litres_other, v_milk(i).price_per_litre, v_milk(i).status);
      v_loaded := v_loaded + v_milk.COUNT;
    EXCEPTION
      WHEN pkg_etl.e_bulk_errors THEN
        v_loaded   := v_loaded + v_milk.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
        v_rejected := v_rejected + SQL%BULK_EXCEPTIONS.COUNT;
        FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
          v_idx := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
          pkg_etl.add_reject(v_run_id, v_milk_key(v_idx), 'DB',
                     'Refused by Oracle: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_milk_raw(v_idx));
        END LOOP;
    END;
  END LOOP;
  CLOSE c_stg;

  pkg_etl.finish_run(v_run_id, v_read, v_loaded, v_rejected);
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Load 3 - milk: read ' || v_read || ' staging rows, loaded ' || v_loaded ||
                       ' milk rows (one per breed), rejected/skipped ' || v_rejected ||
                       ' | alerts ' || v_alerts);
EXCEPTION
  WHEN OTHERS THEN
    IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
    ROLLBACK;
    RAISE;
END load_milk;
/

SHOW ERRORS PROCEDURE load_milk
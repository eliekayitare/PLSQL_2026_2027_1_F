
-- -------------------------------------------------------------------
-- Load 1: STG_MEMBERS -> HOUSEHOLD + HH_MEMBER
-- -------------------------------------------------------------------
CREATE OR REPLACE PROCEDURE load_members (p_user_id IN NUMBER DEFAULT 1) IS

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
  v_run_id := pkg_etl.start_run('ahs2024_members.csv', p_user_id);

  -- valid district codes, kept in memory for fast checking
  FOR d IN (SELECT district_id FROM district) LOOP
    v_districts(d.district_id) := TRUE;
  END LOOP;

  OPEN c_stg;
  LOOP
    FETCH c_stg BULK COLLECT INTO v_stg LIMIT pkg_etl.c_batch;
    EXIT WHEN v_stg.COUNT = 0;

    v_hh.DELETE;  v_mem.DELETE;  v_hh_key.DELETE;  v_mem_key.DELETE;  v_mem_raw.DELETE;

    -- 1. check and convert every row of the batch, in memory
    FOR i IN 1 .. v_stg.COUNT LOOP
      v_read := v_read + 1;
      v_key  := 'hhid=' || v_stg(i).hhid || ' pid=' || v_stg(i).pid;
      v_raw  := v_stg(i).hhid || '|' || v_stg(i).pid || '|' || v_stg(i).district || '|' ||
                v_stg(i).s1q1 || '|' || v_stg(i).s1q2 || '|' || v_stg(i).s1q3y || '|' || v_stg(i).s4aq3;

      v_hhid := pkg_etl.to_num(v_stg(i).hhid);
      v_pid  := pkg_etl.to_num(v_stg(i).pid);
      v_dist := pkg_etl.to_num(v_stg(i).district);
      v_age  := pkg_etl.to_num(v_stg(i).s1q3y);
      v_code := NULL;

      IF NOT pkg_etl.is_whole(v_hhid) OR NOT pkg_etl.is_whole(v_pid) THEN
        v_code := 'M3';  v_why := 'Household or person ID is not a whole number';
      ELSIF NOT pkg_etl.is_whole(v_dist) OR NOT v_districts.EXISTS(v_dist) THEN
        v_code := 'M4';  v_why := 'District code ' || v_stg(i).district || ' does not exist';
      ELSIF v_stg(i).s1q1 IS NULL OR v_stg(i).s1q1 NOT IN ('Male', 'Female') THEN
        v_code := 'M6';  v_why := 'Sex is missing or not Male/Female';
      ELSIF v_age IS NULL OR v_age NOT BETWEEN 0 AND 120 THEN
        v_code := 'M7';  v_why := 'Age is missing or outside 0-120';
      ELSIF v_stg(i).s1q2 IS NULL THEN
        v_code := 'M12'; v_why := 'Relationship to the head is missing';
      END IF;

      IF v_code IS NOT NULL THEN
        pkg_etl.add_reject(v_run_id, v_key, v_code, v_why, v_raw);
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
          pkg_etl.add_alert('HH_MEMBER', v_key, 'M9', 'Age ' || v_age || ' is very high - please confirm with the household');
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
      WHEN pkg_etl.e_bulk_errors THEN
        v_hh_loaded := v_hh_loaded + v_hh.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
        FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
          v_idx := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
          pkg_etl.add_reject(v_run_id, v_hh_key(v_idx), 'DB',
                     'Household refused by Oracle: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE), NULL);
        END LOOP;
    END;

    -- 3. insert the members of this batch
    BEGIN
      FORALL i IN 1 .. v_mem.COUNT SAVE EXCEPTIONS
        INSERT INTO hh_member VALUES v_mem(i);
      v_loaded := v_loaded + v_mem.COUNT;
    EXCEPTION
      WHEN pkg_etl.e_bulk_errors THEN
        v_loaded   := v_loaded + v_mem.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
        v_rejected := v_rejected + SQL%BULK_EXCEPTIONS.COUNT;
        FOR j IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
          v_idx := SQL%BULK_EXCEPTIONS(j).ERROR_INDEX;
          pkg_etl.add_reject(v_run_id, v_mem_key(v_idx), 'DB',
                     'Refused by Oracle: ' || SQLERRM(-SQL%BULK_EXCEPTIONS(j).ERROR_CODE), v_mem_raw(v_idx));
        END LOOP;
    END;
  END LOOP;
  CLOSE c_stg;

  pkg_etl.finish_run(v_run_id, v_read, v_loaded, v_rejected);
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
/

SHOW ERRORS PROCEDURE load_members
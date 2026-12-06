-- Project: Vehicle Safety Recall and Complaint Tracker (NHTSA)
-- Step 5: read the raw files through external tables, stage them, then clean and load
-- them in batches of 1000 (BULK COLLECT + FORALL ... SAVE EXCEPTIONS).
-- Bad rows are never deleted: they go to REJECTED_ROWS with a rule code and a reason.
SET DEFINE OFF;

-- 1. External tables (re-runnable: drop first if they already exist)
DECLARE
  e_no_table EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_no_table, -942);
BEGIN
  BEGIN EXECUTE IMMEDIATE 'DROP TABLE ext_complaints'; EXCEPTION WHEN e_no_table THEN NULL; END;
  BEGIN EXECUTE IMMEDIATE 'DROP TABLE ext_recalls';    EXCEPTION WHEN e_no_table THEN NULL; END;
END;
/

-- 1A. Complaints: all 3 files (2015-2026) read as one table
-- 1B. Recalls: FLAT_RCL_POST_2010.txt
CREATE TABLE ext_complaints (
  cmplid            VARCHAR2(30),
  odino             VARCHAR2(30),
  mfr_name          VARCHAR2(100),
  maketxt           VARCHAR2(60),
  modeltxt          VARCHAR2(256),
  yeartxt           VARCHAR2(20),
  crash             VARCHAR2(10),
  faildate          VARCHAR2(20),
  fire              VARCHAR2(10),
  injured           VARCHAR2(20),
  deaths            VARCHAR2(20),
  compdesc          VARCHAR2(256),
  city              VARCHAR2(60),
  state             VARCHAR2(10),
  vin               VARCHAR2(30),
  datea             VARCHAR2(20),
  ldate             VARCHAR2(20),
  miles             VARCHAR2(30),
  occurences        VARCHAR2(20),
  cdescr            VARCHAR2(4000),
  cmpl_type         VARCHAR2(10),
  police_rpt_yn     VARCHAR2(5),
  purch_dt          VARCHAR2(20),
  orig_owner_yn     VARCHAR2(5),
  anti_brakes_yn    VARCHAR2(5),
  cruise_cont_yn    VARCHAR2(5),
  num_cyls          VARCHAR2(10),
  drive_train       VARCHAR2(10),
  fuel_sys          VARCHAR2(10),
  fuel_type         VARCHAR2(10),
  trans_type        VARCHAR2(10),
  veh_speed         VARCHAR2(10),
  dot               VARCHAR2(30),
  tire_size         VARCHAR2(40),
  loc_of_tire       VARCHAR2(10),
  tire_fail_type    VARCHAR2(10),
  orig_equip_yn     VARCHAR2(5),
  manuf_dt          VARCHAR2(20),
  seat_type         VARCHAR2(10),
  restraint_type    VARCHAR2(10),
  dealer_name       VARCHAR2(100),
  dealer_tel        VARCHAR2(30),
  dealer_city       VARCHAR2(60),
  dealer_state      VARCHAR2(10),
  dealer_zip        VARCHAR2(20),
  prod_type         VARCHAR2(10),
  repaired_yn       VARCHAR2(5),
  medical_attn      VARCHAR2(5),
  vehicles_towed_yn VARCHAR2(5),
  state_of_incident VARCHAR2(10),
  vehicle_operator  VARCHAR2(100)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY nhtsa_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY 0x'0A'
    READSIZE 2097152
    CHARACTERSET AL32UTF8
    BADFILE 'ext_complaints.bad'
    LOGFILE 'ext_complaints.log'
    FIELDS TERMINATED BY '\t'
    MISSING FIELD VALUES ARE NULL
    (
      cmplid            CHAR(30),
      odino             CHAR(30),
      mfr_name          CHAR(100),
      maketxt           CHAR(60),
      modeltxt          CHAR(256),
      yeartxt           CHAR(20),
      crash             CHAR(10),
      faildate          CHAR(20),
      fire              CHAR(10),
      injured           CHAR(20),
      deaths            CHAR(20),
      compdesc          CHAR(256),
      city              CHAR(60),
      state             CHAR(10),
      vin               CHAR(30),
      datea             CHAR(20),
      ldate             CHAR(20),
      miles             CHAR(30),
      occurences        CHAR(20),
      cdescr            CHAR(4000),
      cmpl_type         CHAR(10),
      police_rpt_yn     CHAR(5),
      purch_dt          CHAR(20),
      orig_owner_yn     CHAR(5),
      anti_brakes_yn    CHAR(5),
      cruise_cont_yn    CHAR(5),
      num_cyls          CHAR(10),
      drive_train       CHAR(10),
      fuel_sys          CHAR(10),
      fuel_type         CHAR(10),
      trans_type        CHAR(10),
      veh_speed         CHAR(10),
      dot               CHAR(30),
      tire_size         CHAR(40),
      loc_of_tire       CHAR(10),
      tire_fail_type    CHAR(10),
      orig_equip_yn     CHAR(5),
      manuf_dt          CHAR(20),
      seat_type         CHAR(10),
      restraint_type    CHAR(10),
      dealer_name       CHAR(100),
      dealer_tel        CHAR(30),
      dealer_city       CHAR(60),
      dealer_state      CHAR(10),
      dealer_zip        CHAR(20),
      prod_type         CHAR(10),
      repaired_yn       CHAR(5),
      medical_attn      CHAR(5),
      vehicles_towed_yn CHAR(5),
      state_of_incident CHAR(10),
      vehicle_operator  CHAR(100)
    )
  )
  LOCATION (
    'COMPLAINTS_RECEIVED_2015-2019.txt',
    'COMPLAINTS_RECEIVED_2020-2024.txt',
    'COMPLAINTS_RECEIVED_2025-2026.txt'
  )
)
REJECT LIMIT UNLIMITED;

-- 1B. External Table reading NHTSA Post-2010 Recalls file
CREATE TABLE ext_recalls (
  record_id         VARCHAR2(30),
  campno            VARCHAR2(20),
  maketxt           VARCHAR2(60),
  modeltxt          VARCHAR2(256),
  yeartxt           VARCHAR2(20),
  mfgcampno         VARCHAR2(40),
  compname          VARCHAR2(256),
  mfgname           VARCHAR2(100),
  bgman             VARCHAR2(20),
  endman            VARCHAR2(20),
  rcltypecd         VARCHAR2(10),
  potaff            VARCHAR2(30),
  odate             VARCHAR2(20),
  influenced_by     VARCHAR2(60),
  mfgtxt            VARCHAR2(100),
  rcdate            VARCHAR2(20),
  datea             VARCHAR2(20),
  rpno              VARCHAR2(10),
  fmvss             VARCHAR2(10),
  desc_defect       CLOB,
  conequence_defect VARCHAR2(4000),
  corrective_action CLOB,
  notes             VARCHAR2(4000),
  rcl_cmpt_id       VARCHAR2(40),
  mfr_comp_name     VARCHAR2(100),
  mfr_comp_desc     VARCHAR2(300),
  mfr_comp_ptno     VARCHAR2(150),
  do_not_drive      VARCHAR2(10),
  park_outside      VARCHAR2(10)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY nhtsa_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY 0x'0A'
    READSIZE 2097152
    CHARACTERSET AL32UTF8
    BADFILE 'ext_recalls.bad'
    LOGFILE 'ext_recalls.log'
    FIELDS TERMINATED BY '\t'
    MISSING FIELD VALUES ARE NULL
    (
      record_id         CHAR(30),
      campno            CHAR(20),
      maketxt           CHAR(60),
      modeltxt          CHAR(256),
      yeartxt           CHAR(20),
      mfgcampno         CHAR(40),
      compname          CHAR(256),
      mfgname           CHAR(100),
      bgman             CHAR(20),
      endman            CHAR(20),
      rcltypecd         CHAR(10),
      potaff            CHAR(30),
      odate             CHAR(20),
      influenced_by     CHAR(60),
      mfgtxt            CHAR(100),
      rcdate            CHAR(20),
      datea             CHAR(20),
      rpno              CHAR(10),
      fmvss             CHAR(10),
      desc_defect       CHAR(6000),
      conequence_defect CHAR(4000),
      corrective_action CHAR(6000),
      notes             CHAR(4000),
      rcl_cmpt_id       CHAR(40),
      mfr_comp_name     CHAR(100),
      mfr_comp_desc     CHAR(300),
      mfr_comp_ptno     CHAR(150),
      do_not_drive      CHAR(10),
      park_outside      CHAR(10)
    )
  )
  LOCATION ('FLAT_RCL_POST_2010.txt')
)
REJECT LIMIT UNLIMITED;

-- 2. Package specification
CREATE OR REPLACE PACKAGE nhtsa_etl_pkg AS
  c_batch_size  CONSTANT PLS_INTEGER := 1000;  -- rows per BULK COLLECT / FORALL batch
  c_min_year    CONSTANT NUMBER      := 1950;  -- rule R2: earliest valid model year
  c_max_injured CONSTANT NUMBER      := 20;    -- rule R3: more injured than this in one complaint is a typo
  c_max_deaths  CONSTANT NUMBER      := 10;    -- rule R3: more deaths than this in one complaint is a typo
  c_cmpl_years  CONSTANT NUMBER      := 12;    -- received years in the complaint files (2015-2026)

  -- Stage rows from the external tables.
  --   p_max_rows = max complaint rows to stage, spread evenly over the 12
  --                received years (so a value of 25000 stages up to about
  --                25000 complaints, not per file). It is also the max
  --                number of recall rows.
  --   p_max_rows = NULL stages everything (full load).
  PROCEDURE stage_from_external(
    p_user_id  IN NUMBER,
    p_max_rows IN NUMBER DEFAULT 15000
  );

  -- Clean and load complaints: stg_complaints -> complaints + rejected_rows
  PROCEDURE load_complaints(
    p_user_id IN  NUMBER,
    p_load_id OUT NUMBER
  );

  -- Clean and load recalls: stg_recalls -> recalls + rejected_rows
  PROCEDURE load_recalls(
    p_user_id IN  NUMBER,
    p_load_id OUT NUMBER
  );

  -- Print the load summary and the rejection breakdown (Step 5 report)
  PROCEDURE print_load_report(p_load_id IN NUMBER);
END nhtsa_etl_pkg;
/

-- 3. Package body
CREATE OR REPLACE PACKAGE BODY nhtsa_etl_pkg AS

  -- Lookup caches: each distinct make / model / component is looked up in
  -- the database once, then served from memory (much faster than a SELECT per row)
  TYPE t_cache IS TABLE OF NUMBER INDEX BY VARCHAR2(400);
  g_make_cache  t_cache;
  g_model_cache t_cache;
  g_comp_cache  t_cache;

  -- ORA-24381: raised after a FORALL ... SAVE EXCEPTIONS that had failed rows
  e_dml_errors EXCEPTION;
  PRAGMA EXCEPTION_INIT(e_dml_errors, -24381);

  PROCEDURE reset_caches IS
  BEGIN
    g_make_cache.DELETE;
    g_model_cache.DELETE;
    g_comp_cache.DELETE;
  END reset_caches;

  -- Helper: safe date parser for YYYYMMDD strings (NULL if invalid)
  FUNCTION try_parse_date(p_str IN VARCHAR2) RETURN DATE IS
    v_clean VARCHAR2(20) := TRIM(p_str);
  BEGIN
    IF v_clean IS NULL OR NOT REGEXP_LIKE(v_clean, '^[0-9]{8}$') THEN
      RETURN NULL;
    END IF;
    RETURN TO_DATE(v_clean, 'YYYYMMDD');
  EXCEPTION
    WHEN OTHERS THEN
      RETURN NULL;
  END try_parse_date;

  -- Helper: look up or insert a make
  FUNCTION get_or_create_make(p_make IN VARCHAR2) RETURN NUMBER IS
    v_name VARCHAR2(60) := SUBSTR(UPPER(TRIM(p_make)), 1, 60);
    v_id   NUMBER;
  BEGIN
    IF g_make_cache.EXISTS(v_name) THEN
      RETURN g_make_cache(v_name);
    END IF;
    BEGIN
      SELECT make_id INTO v_id FROM makes WHERE make_name = v_name;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        INSERT INTO makes (make_name) VALUES (v_name) RETURNING make_id INTO v_id;
    END;
    g_make_cache(v_name) := v_id;
    RETURN v_id;
  END get_or_create_make;

  -- Helper: look up or insert a model (a model belongs to one make)
  FUNCTION get_or_create_model(p_make_id IN NUMBER, p_model IN VARCHAR2) RETURN NUMBER IS
    v_name VARCHAR2(256) := SUBSTR(UPPER(TRIM(p_model)), 1, 256);
    v_key  VARCHAR2(400) := p_make_id || '|' || v_name;
    v_id   NUMBER;
  BEGIN
    IF g_model_cache.EXISTS(v_key) THEN
      RETURN g_model_cache(v_key);
    END IF;
    BEGIN
      SELECT model_id INTO v_id FROM models WHERE make_id = p_make_id AND model_name = v_name;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        INSERT INTO models (make_id, model_name) VALUES (p_make_id, v_name)
        RETURNING model_id INTO v_id;
    END;
    g_model_cache(v_key) := v_id;
    RETURN v_id;
  END get_or_create_model;

  -- Helper: look up or insert a component (text before the first ':' is the group)
  FUNCTION get_or_create_component(p_comp IN VARCHAR2) RETURN NUMBER IS
    v_name  VARCHAR2(200) := SUBSTR(UPPER(TRIM(p_comp)), 1, 200);
    v_group VARCHAR2(100);
    v_colon PLS_INTEGER;
    v_id    NUMBER;
  BEGIN
    IF v_name IS NULL THEN
      RETURN NULL;
    END IF;
    IF g_comp_cache.EXISTS(v_name) THEN
      RETURN g_comp_cache(v_name);
    END IF;
    BEGIN
      SELECT component_id INTO v_id FROM components WHERE component_name = v_name;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        v_colon := INSTR(v_name, ':');
        v_group := CASE WHEN v_colon > 1 THEN SUBSTR(v_name, 1, LEAST(v_colon - 1, 100))
                        ELSE SUBSTR(v_name, 1, 100) END;
        INSERT INTO components (component_name, component_group)
        VALUES (v_name, v_group) RETURNING component_id INTO v_id;
    END;
    g_comp_cache(v_name) := v_id;
    RETURN v_id;
  END get_or_create_component;

  -- -------------------------------------------------------------------
  -- Stage raw rows from the external tables (nothing is checked here,
  -- so no row can fail during the load into staging)
  -- -------------------------------------------------------------------
  PROCEDURE stage_from_external(
    p_user_id  IN NUMBER,
    p_max_rows IN NUMBER DEFAULT 15000
  ) IS
    v_per_year  NUMBER := CEIL(p_max_rows / c_cmpl_years);   -- NULL when p_max_rows is NULL
    v_rcl_limit NUMBER := NVL(p_max_rows, 999999999);
    v_cmpl_cnt  NUMBER;
    v_rcl_cnt   NUMBER;
  BEGIN
    nhtsa_rules_pkg.check_user_access(p_user_id, 'DATA_STEWARD,ADMIN');

    IF p_max_rows IS NULL THEN
      -- Full load: every complaint row
      INSERT INTO stg_complaints (
      cmplid, odino, mfr_name, maketxt, modeltxt, yeartxt,
      crash, faildate, fire, injured, deaths, compdesc,
      city, state, vin, datea, ldate, miles,
      occurences, cdescr, cmpl_type, police_rpt_yn, purch_dt, orig_owner_yn,
      anti_brakes_yn, cruise_cont_yn, num_cyls, drive_train, fuel_sys, fuel_type,
      trans_type, veh_speed, dot, tire_size, loc_of_tire, tire_fail_type,
      orig_equip_yn, manuf_dt, seat_type, restraint_type, dealer_name, dealer_tel,
      dealer_city, dealer_state, dealer_zip, prod_type, repaired_yn, medical_attn,
      vehicles_towed_yn, state_of_incident, vehicle_operator
      )
      SELECT
      cmplid, odino, mfr_name, maketxt, modeltxt, yeartxt,
      crash, faildate, fire, injured, deaths, compdesc,
      city, state, vin, datea, ldate, miles,
      occurences, cdescr, cmpl_type, police_rpt_yn, purch_dt, orig_owner_yn,
      anti_brakes_yn, cruise_cont_yn, num_cyls, drive_train, fuel_sys, fuel_type,
      trans_type, veh_speed, dot, tire_size, loc_of_tire, tire_fail_type,
      orig_equip_yn, manuf_dt, seat_type, restraint_type, dealer_name, dealer_tel,
      dealer_city, dealer_state, dealer_zip, prod_type, repaired_yn, medical_attn,
      vehicles_towed_yn, state_of_incident, vehicle_operator
      FROM ext_complaints;
    ELSE
      -- Sample: the same number of rows from each received year
      INSERT INTO stg_complaints (
      cmplid, odino, mfr_name, maketxt, modeltxt, yeartxt,
      crash, faildate, fire, injured, deaths, compdesc,
      city, state, vin, datea, ldate, miles,
      occurences, cdescr, cmpl_type, police_rpt_yn, purch_dt, orig_owner_yn,
      anti_brakes_yn, cruise_cont_yn, num_cyls, drive_train, fuel_sys, fuel_type,
      trans_type, veh_speed, dot, tire_size, loc_of_tire, tire_fail_type,
      orig_equip_yn, manuf_dt, seat_type, restraint_type, dealer_name, dealer_tel,
      dealer_city, dealer_state, dealer_zip, prod_type, repaired_yn, medical_attn,
      vehicles_towed_yn, state_of_incident, vehicle_operator
      )
      SELECT
      cmplid, odino, mfr_name, maketxt, modeltxt, yeartxt,
      crash, faildate, fire, injured, deaths, compdesc,
      city, state, vin, datea, ldate, miles,
      occurences, cdescr, cmpl_type, police_rpt_yn, purch_dt, orig_owner_yn,
      anti_brakes_yn, cruise_cont_yn, num_cyls, drive_train, fuel_sys, fuel_type,
      trans_type, veh_speed, dot, tire_size, loc_of_tire, tire_fail_type,
      orig_equip_yn, manuf_dt, seat_type, restraint_type, dealer_name, dealer_tel,
      dealer_city, dealer_state, dealer_zip, prod_type, repaired_yn, medical_attn,
      vehicles_towed_yn, state_of_incident, vehicle_operator
      FROM (
        SELECT e.*,
               ROW_NUMBER() OVER (PARTITION BY SUBSTR(e.ldate, 1, 4) ORDER BY e.cmplid) AS rn
        FROM   ext_complaints e
      )
      WHERE rn <= v_per_year;
    END IF;
    v_cmpl_cnt := SQL%ROWCOUNT;

    INSERT INTO stg_recalls (
      record_id, campno, maketxt, modeltxt, yeartxt, mfgcampno,
      compname, mfgname, bgman, endman, rcltypecd, potaff,
      odate, influenced_by, mfgtxt, rcdate, datea, rpno,
      fmvss, desc_defect, conequence_defect, corrective_action, notes, rcl_cmpt_id,
      mfr_comp_name, mfr_comp_desc, mfr_comp_ptno, do_not_drive, park_outside
    )
    SELECT
      record_id, campno, maketxt, modeltxt, yeartxt, mfgcampno,
      compname, mfgname, bgman, endman, rcltypecd, potaff,
      odate, influenced_by, mfgtxt, rcdate, datea, rpno,
      fmvss, desc_defect, conequence_defect, corrective_action, notes, rcl_cmpt_id,
      mfr_comp_name, mfr_comp_desc, mfr_comp_ptno, do_not_drive, park_outside
    FROM   ext_recalls
    FETCH FIRST v_rcl_limit ROWS ONLY;
    v_rcl_cnt := SQL%ROWCOUNT;

    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Staged ' || v_cmpl_cnt || ' complaint rows and '
                         || v_rcl_cnt || ' recall rows.');
  END stage_from_external;

  -- -------------------------------------------------------------------
  -- Clean and load complaints (rules R2 and R3)
  -- BULK COLLECT reads 1000 staged rows; FORALL inserts the clean ones.
  -- -------------------------------------------------------------------
  PROCEDURE load_complaints(
    p_user_id IN  NUMBER,
    p_load_id OUT NUMBER
  ) IS
    CURSOR c_stg IS
      SELECT stg_id, cmplid, odino, maketxt, modeltxt, yeartxt, crash AS crash_yn,
             faildate, fire, injured, deaths, compdesc, ldate, state,
             miles, cmpl_type, cdescr
      FROM   stg_complaints
      WHERE  is_processed = 'N';

    TYPE t_stg_tab  IS TABLE OF c_stg%ROWTYPE;
    TYPE t_cmpl_tab IS TABLE OF complaints%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_rej_tab  IS TABLE OF rejected_rows%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_num_tab  IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

    v_batch    t_stg_tab;
    v_valid    t_cmpl_tab;   -- clean rows to insert
    v_valid_bi t_num_tab;    -- position of each clean row inside v_batch
    v_rejected t_rej_tab;    -- rows to write to rejected_rows
    v_proc_ids t_num_tab;    -- staging ids to mark as processed

    v_v_idx    PLS_INTEGER;
    v_r_idx    PLS_INTEGER;
    v_bi       PLS_INTEGER;
    v_err      NUMBER;
    v_read     NUMBER := 0;
    v_loaded   NUMBER := 0;
    v_rej_cnt  NUMBER := 0;
    v_max_yr   NUMBER := EXTRACT(YEAR FROM SYSDATE) + 1;

    v_cmplid   NUMBER;
    v_odino    NUMBER;
    v_yr       NUMBER;
    v_inj      NUMBER;
    v_deaths   NUMBER;
    v_miles    NUMBER;
    v_fail_dt  DATE;
    v_recv_dt  DATE;
    v_reason   VARCHAR2(200);
    v_rule     VARCHAR2(5);
    v_make_id  NUMBER;
    v_model_id NUMBER;
    v_comp_id  NUMBER;
  BEGIN
    nhtsa_rules_pkg.check_user_access(p_user_id, 'DATA_STEWARD,ADMIN');
    reset_caches;

    INSERT INTO load_runs (source_name, run_by_user_id)
    VALUES ('COMPLAINTS', p_user_id)
    RETURNING load_id INTO p_load_id;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO v_batch LIMIT c_batch_size;
      EXIT WHEN v_batch.COUNT = 0;

      v_valid.DELETE;
      v_valid_bi.DELETE;
      v_rejected.DELETE;
      v_proc_ids.DELETE;
      v_v_idx := 0;
      v_r_idx := 0;

      FOR i IN 1 .. v_batch.COUNT LOOP
        v_read := v_read + 1;
        v_proc_ids(i) := v_batch(i).stg_id;
        v_reason := NULL;
        v_rule   := NULL;
        -- reset the work variables so nothing is carried over from the previous row
        v_cmplid := NULL; v_odino := NULL; v_yr := NULL; v_inj := 0; v_deaths := 0;
        v_fail_dt := NULL; v_recv_dt := NULL;

        -- Rule R2a: make and model must be present
        IF TRIM(v_batch(i).maketxt) IS NULL OR TRIM(v_batch(i).modeltxt) IS NULL THEN
          v_rule := 'R2'; v_reason := 'Missing required make or model';
        END IF;

        -- Rule R2b: numbers must be numeric and model year between c_min_year and next year
        IF v_reason IS NULL THEN
          BEGIN
            v_cmplid := TO_NUMBER(TRIM(v_batch(i).cmplid));
            v_odino  := NVL(TO_NUMBER(TRIM(v_batch(i).odino)), v_cmplid);
            v_yr     := TO_NUMBER(TRIM(v_batch(i).yeartxt));
            IF v_yr = 9999 OR v_yr < c_min_year OR v_yr > v_max_yr THEN
              v_rule := 'R2'; v_reason := 'Invalid or unknown model year: ' || v_batch(i).yeartxt;
            END IF;
          EXCEPTION
            WHEN OTHERS THEN
              v_rule := 'R2'; v_reason := 'Non-numeric CMPLID, ODINO, or model year';
          END;
        END IF;

        -- Rule R3b: injury and death counts cannot be negative, and 99 deaths in one complaint is a typo
        IF v_reason IS NULL THEN
          BEGIN
            v_inj    := NVL(TO_NUMBER(TRIM(v_batch(i).injured)), 0);
            v_deaths := NVL(TO_NUMBER(TRIM(v_batch(i).deaths)), 0);
            IF v_inj < 0 OR v_deaths < 0 THEN
              v_rule := 'R3'; v_reason := 'Negative injury or fatality count';
            ELSIF v_inj > c_max_injured OR v_deaths > c_max_deaths THEN
              v_rule := 'R3';
              v_reason := 'Implausible injury or fatality count: ' || v_inj || ' injured, ' || v_deaths || ' deaths';
            END IF;
          EXCEPTION
            WHEN OTHERS THEN
              v_rule := 'R3'; v_reason := 'Non-numeric injury or fatality count';
          END;
        END IF;

        -- Rule R2c: dates must be valid and not in the future
        IF v_reason IS NULL THEN
          v_recv_dt := try_parse_date(v_batch(i).ldate);
          v_fail_dt := try_parse_date(v_batch(i).faildate);
          IF v_recv_dt IS NULL THEN
            v_rule := 'R2'; v_reason := 'Invalid or missing received date (LDATE)';
          ELSIF v_recv_dt > TRUNC(SYSDATE)
                OR (v_fail_dt IS NOT NULL AND v_fail_dt > TRUNC(SYSDATE)) THEN
            v_rule := 'R2'; v_reason := 'Incident or received date is in the future';
          END IF;
        END IF;

        -- Rule R3a (duplicate CMPLID) is enforced by the primary key: a duplicate
        -- makes the FORALL below fail for that row, and it is rejected there.

        IF v_reason IS NOT NULL THEN
          v_r_idx := v_r_idx + 1;
          v_rejected(v_r_idx).load_id     := p_load_id;
          v_rejected(v_r_idx).source_name := 'COMPLAINTS';
          v_rejected(v_r_idx).stg_id      := v_batch(i).stg_id;
          v_rejected(v_r_idx).source_key  := SUBSTR(v_batch(i).cmplid, 1, 30);
          v_rejected(v_r_idx).rule_code   := v_rule;
          v_rejected(v_r_idx).reason      := v_reason;
          v_rejected(v_r_idx).raw_data    := SUBSTR(
            v_batch(i).cmplid || '|' || v_batch(i).maketxt || '|' ||
            v_batch(i).modeltxt || '|' || v_batch(i).yeartxt || '|' || v_batch(i).faildate,
            1, 1000);
          v_rejected(v_r_idx).rejected_at := SYSTIMESTAMP;
        ELSE
          v_make_id  := get_or_create_make(v_batch(i).maketxt);
          v_model_id := get_or_create_model(v_make_id, v_batch(i).modeltxt);
          v_comp_id  := get_or_create_component(v_batch(i).compdesc);

          BEGIN
            v_miles := TO_NUMBER(TRIM(v_batch(i).miles));
            IF v_miles < 0 OR v_miles > 9999999 THEN v_miles := NULL; END IF;
          EXCEPTION
            WHEN OTHERS THEN v_miles := NULL;
          END;

          v_v_idx := v_v_idx + 1;
          v_valid_bi(v_v_idx)            := i;
          v_valid(v_v_idx).cmplid        := v_cmplid;
          v_valid(v_v_idx).odino         := v_odino;
          v_valid(v_v_idx).model_id      := v_model_id;
          v_valid(v_v_idx).model_year    := v_yr;
          v_valid(v_v_idx).component_id  := v_comp_id;
          v_valid(v_v_idx).crash_flag    := CASE WHEN UPPER(TRIM(v_batch(i).crash_yn)) = 'Y' THEN 'Y' ELSE 'N' END;
          v_valid(v_v_idx).fire_flag     := CASE WHEN UPPER(TRIM(v_batch(i).fire)) = 'Y' THEN 'Y' ELSE 'N' END;
          v_valid(v_v_idx).injured       := v_inj;
          v_valid(v_v_idx).deaths        := v_deaths;
          v_valid(v_v_idx).fail_date     := v_fail_dt;
          v_valid(v_v_idx).received_date := v_recv_dt;
          v_valid(v_v_idx).state_code    := SUBSTR(UPPER(TRIM(v_batch(i).state)), 1, 2);
          v_valid(v_v_idx).miles         := v_miles;
          v_valid(v_v_idx).source_type   := SUBSTR(UPPER(TRIM(v_batch(i).cmpl_type)), 1, 4);
          v_valid(v_v_idx).description   := v_batch(i).cdescr;
          v_valid(v_v_idx).load_id       := p_load_id;
        END IF;
      END LOOP;

      -- Bulk insert the clean rows. SAVE EXCEPTIONS keeps going when a row fails
      -- (for example a duplicate CMPLID) instead of stopping the whole batch.
      IF v_valid.COUNT > 0 THEN
        BEGIN
          FORALL j IN 1 .. v_valid.COUNT SAVE EXCEPTIONS
            INSERT INTO complaints (
              cmplid, odino, model_id, model_year, component_id,
              crash_flag, fire_flag, injured, deaths, fail_date,
              received_date, state_code, miles, source_type, description, load_id
            ) VALUES (
              v_valid(j).cmplid, v_valid(j).odino, v_valid(j).model_id,
              v_valid(j).model_year, v_valid(j).component_id, v_valid(j).crash_flag,
              v_valid(j).fire_flag, v_valid(j).injured, v_valid(j).deaths,
              v_valid(j).fail_date, v_valid(j).received_date, v_valid(j).state_code,
              v_valid(j).miles, v_valid(j).source_type, v_valid(j).description,
              v_valid(j).load_id
            );
          v_loaded := v_loaded + v_valid.COUNT;
        EXCEPTION
          WHEN e_dml_errors THEN
            v_loaded := v_loaded + v_valid.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
            FOR k IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
              v_bi  := v_valid_bi(SQL%BULK_EXCEPTIONS(k).ERROR_INDEX);
              v_err := SQL%BULK_EXCEPTIONS(k).ERROR_CODE;
              v_r_idx := v_r_idx + 1;
              v_rejected(v_r_idx).load_id     := p_load_id;
              v_rejected(v_r_idx).source_name := 'COMPLAINTS';
              v_rejected(v_r_idx).stg_id      := v_batch(v_bi).stg_id;
              v_rejected(v_r_idx).source_key  := SUBSTR(v_batch(v_bi).cmplid, 1, 30);
              IF v_err = 1 THEN
                v_rejected(v_r_idx).rule_code := 'R3';
                v_rejected(v_r_idx).reason    := 'Duplicate complaint ID (CMPLID): ' || v_batch(v_bi).cmplid;
              ELSE
                v_rejected(v_r_idx).rule_code := 'DB';
                v_rejected(v_r_idx).reason    := SUBSTR('Database rejected the row: ' || SQLERRM(-v_err), 1, 200);
              END IF;
              v_rejected(v_r_idx).raw_data    := SUBSTR(
                v_batch(v_bi).cmplid || '|' || v_batch(v_bi).maketxt || '|' ||
                v_batch(v_bi).modeltxt || '|' || v_batch(v_bi).yeartxt || '|' || v_batch(v_bi).faildate,
                1, 1000);
              v_rejected(v_r_idx).rejected_at := SYSTIMESTAMP;
            END LOOP;
        END;
      END IF;

      -- Bulk insert the rejected rows (nothing is deleted silently)
      IF v_rejected.COUNT > 0 THEN
        FORALL r IN 1 .. v_rejected.COUNT
          INSERT INTO rejected_rows (
            load_id, source_name, stg_id, source_key, rule_code, reason, raw_data, rejected_at
          ) VALUES (
            v_rejected(r).load_id, v_rejected(r).source_name, v_rejected(r).stg_id,
            v_rejected(r).source_key, v_rejected(r).rule_code, v_rejected(r).reason,
            v_rejected(r).raw_data, v_rejected(r).rejected_at
          );
        v_rej_cnt := v_rej_cnt + v_rejected.COUNT;
      END IF;

      -- Mark this batch of staging rows as processed
      FORALL m IN 1 .. v_proc_ids.COUNT
        UPDATE stg_complaints SET is_processed = 'Y' WHERE stg_id = v_proc_ids(m);

      COMMIT;
    END LOOP;
    CLOSE c_stg;

    UPDATE load_runs
    SET    finished_at   = SYSTIMESTAMP,
           rows_read     = v_read,
           rows_loaded   = v_loaded,
           rows_rejected = v_rej_cnt
    WHERE  load_id = p_load_id;
    COMMIT;

    print_load_report(p_load_id);
  END load_complaints;

  -- -------------------------------------------------------------------
  -- Clean and load recalls (BULK COLLECT + FORALL, same pattern)
  -- -------------------------------------------------------------------
  PROCEDURE load_recalls(
    p_user_id IN  NUMBER,
    p_load_id OUT NUMBER
  ) IS
    CURSOR c_stg IS
      SELECT stg_id, record_id, campno, maketxt, modeltxt, yeartxt,
             compname, rcdate, potaff, desc_defect, conequence_defect, corrective_action
      FROM   stg_recalls
      WHERE  is_processed = 'N';

    TYPE t_stg_tab IS TABLE OF c_stg%ROWTYPE;
    TYPE t_rcl_tab IS TABLE OF recalls%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_rej_tab IS TABLE OF rejected_rows%ROWTYPE INDEX BY PLS_INTEGER;
    TYPE t_num_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

    v_batch    t_stg_tab;
    v_valid    t_rcl_tab;
    v_valid_bi t_num_tab;
    v_rejected t_rej_tab;
    v_proc_ids t_num_tab;

    v_v_idx    PLS_INTEGER;
    v_r_idx    PLS_INTEGER;
    v_bi       PLS_INTEGER;
    v_err      NUMBER;
    v_read     NUMBER := 0;
    v_loaded   NUMBER := 0;
    v_rej_cnt  NUMBER := 0;
    v_max_yr   NUMBER := EXTRACT(YEAR FROM SYSDATE) + 1;

    v_rec_id   NUMBER;
    v_yr       NUMBER;
    v_units    NUMBER;
    v_rc_dt    DATE;
    v_reason   VARCHAR2(200);
    v_make_id  NUMBER;
    v_model_id NUMBER;
  BEGIN
    nhtsa_rules_pkg.check_user_access(p_user_id, 'DATA_STEWARD,ADMIN');
    reset_caches;

    INSERT INTO load_runs (source_name, run_by_user_id)
    VALUES ('RECALLS', p_user_id)
    RETURNING load_id INTO p_load_id;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO v_batch LIMIT c_batch_size;
      EXIT WHEN v_batch.COUNT = 0;

      v_valid.DELETE;
      v_valid_bi.DELETE;
      v_rejected.DELETE;
      v_proc_ids.DELETE;
      v_v_idx := 0;
      v_r_idx := 0;

      FOR i IN 1 .. v_batch.COUNT LOOP
        v_read := v_read + 1;
        v_proc_ids(i) := v_batch(i).stg_id;
        v_reason := NULL;
        v_rec_id := NULL; v_yr := NULL; v_rc_dt := NULL;

        -- Rule R2a: make, model and campaign number must be present
        IF TRIM(v_batch(i).maketxt) IS NULL OR TRIM(v_batch(i).modeltxt) IS NULL
           OR TRIM(v_batch(i).campno) IS NULL THEN
          v_reason := 'Missing make, model, or campaign number';
        END IF;

        -- Rule R2b: numeric ids and model year between c_min_year and next year
        IF v_reason IS NULL THEN
          BEGIN
            v_rec_id := TO_NUMBER(TRIM(v_batch(i).record_id));
            v_yr     := TO_NUMBER(TRIM(v_batch(i).yeartxt));
            IF v_yr = 9999 OR v_yr < c_min_year OR v_yr > v_max_yr THEN
              v_reason := 'Invalid or unknown recall model year: ' || v_batch(i).yeartxt;
            END IF;
          EXCEPTION
            WHEN OTHERS THEN v_reason := 'Non-numeric RECORD_ID or model year';
          END;
        END IF;

        -- Rule R2c: recall date must be valid and not in the future
        IF v_reason IS NULL THEN
          v_rc_dt := try_parse_date(v_batch(i).rcdate);
          IF v_rc_dt IS NULL OR v_rc_dt > TRUNC(SYSDATE) THEN
            v_reason := 'Invalid or future recall date (RCDATE)';
          END IF;
        END IF;

        -- Rule R3 (duplicate RECORD_ID) is enforced by the primary key (see FORALL below)

        IF v_reason IS NOT NULL THEN
          v_r_idx := v_r_idx + 1;
          v_rejected(v_r_idx).load_id     := p_load_id;
          v_rejected(v_r_idx).source_name := 'RECALLS';
          v_rejected(v_r_idx).stg_id      := v_batch(i).stg_id;
          v_rejected(v_r_idx).source_key  := SUBSTR(v_batch(i).record_id, 1, 30);
          v_rejected(v_r_idx).rule_code   := 'R2';
          v_rejected(v_r_idx).reason      := v_reason;
          v_rejected(v_r_idx).raw_data    := SUBSTR(
            v_batch(i).record_id || '|' || v_batch(i).campno || '|' ||
            v_batch(i).maketxt || '|' || v_batch(i).modeltxt || '|' || v_batch(i).yeartxt,
            1, 1000);
          v_rejected(v_r_idx).rejected_at := SYSTIMESTAMP;
        ELSE
          v_make_id  := get_or_create_make(v_batch(i).maketxt);
          v_model_id := get_or_create_model(v_make_id, v_batch(i).modeltxt);

          BEGIN
            v_units := GREATEST(NVL(TO_NUMBER(TRIM(v_batch(i).potaff)), 0), 0);
          EXCEPTION
            WHEN OTHERS THEN v_units := 0;
          END;

          v_v_idx := v_v_idx + 1;
          v_valid_bi(v_v_idx)                   := i;
          v_valid(v_v_idx).recall_id            := v_rec_id;
          v_valid(v_v_idx).campaign_no          := SUBSTR(TRIM(v_batch(i).campno), 1, 12);
          v_valid(v_v_idx).model_id             := v_model_id;
          v_valid(v_v_idx).model_year           := v_yr;
          v_valid(v_v_idx).component_name       := SUBSTR(UPPER(TRIM(v_batch(i).compname)), 1, 256);
          v_valid(v_v_idx).recall_date          := v_rc_dt;
          v_valid(v_v_idx).potential_units      := v_units;
          v_valid(v_v_idx).defect_summary       := v_batch(i).desc_defect;
          v_valid(v_v_idx).consequence_summary  := v_batch(i).conequence_defect;
          v_valid(v_v_idx).corrective_action    := v_batch(i).corrective_action;
          v_valid(v_v_idx).load_id              := p_load_id;
        END IF;
      END LOOP;

      IF v_valid.COUNT > 0 THEN
        BEGIN
          FORALL j IN 1 .. v_valid.COUNT SAVE EXCEPTIONS
            INSERT INTO recalls (
              recall_id, campaign_no, model_id, model_year, component_name,
              recall_date, potential_units, defect_summary, consequence_summary,
              corrective_action, load_id
            ) VALUES (
              v_valid(j).recall_id, v_valid(j).campaign_no, v_valid(j).model_id,
              v_valid(j).model_year, v_valid(j).component_name, v_valid(j).recall_date,
              v_valid(j).potential_units, v_valid(j).defect_summary,
              v_valid(j).consequence_summary, v_valid(j).corrective_action,
              v_valid(j).load_id
            );
          v_loaded := v_loaded + v_valid.COUNT;
        EXCEPTION
          WHEN e_dml_errors THEN
            v_loaded := v_loaded + v_valid.COUNT - SQL%BULK_EXCEPTIONS.COUNT;
            FOR k IN 1 .. SQL%BULK_EXCEPTIONS.COUNT LOOP
              v_bi  := v_valid_bi(SQL%BULK_EXCEPTIONS(k).ERROR_INDEX);
              v_err := SQL%BULK_EXCEPTIONS(k).ERROR_CODE;
              v_r_idx := v_r_idx + 1;
              v_rejected(v_r_idx).load_id     := p_load_id;
              v_rejected(v_r_idx).source_name := 'RECALLS';
              v_rejected(v_r_idx).stg_id      := v_batch(v_bi).stg_id;
              v_rejected(v_r_idx).source_key  := SUBSTR(v_batch(v_bi).record_id, 1, 30);
              IF v_err = 1 THEN
                v_rejected(v_r_idx).rule_code := 'R3';
                v_rejected(v_r_idx).reason    := 'Duplicate recall RECORD_ID: ' || v_batch(v_bi).record_id;
              ELSE
                v_rejected(v_r_idx).rule_code := 'DB';
                v_rejected(v_r_idx).reason    := SUBSTR('Database rejected the row: ' || SQLERRM(-v_err), 1, 200);
              END IF;
              v_rejected(v_r_idx).raw_data    := SUBSTR(
                v_batch(v_bi).record_id || '|' || v_batch(v_bi).campno || '|' ||
                v_batch(v_bi).maketxt || '|' || v_batch(v_bi).modeltxt || '|' || v_batch(v_bi).yeartxt,
                1, 1000);
              v_rejected(v_r_idx).rejected_at := SYSTIMESTAMP;
            END LOOP;
        END;
      END IF;

      IF v_rejected.COUNT > 0 THEN
        FORALL r IN 1 .. v_rejected.COUNT
          INSERT INTO rejected_rows (
            load_id, source_name, stg_id, source_key, rule_code, reason, raw_data, rejected_at
          ) VALUES (
            v_rejected(r).load_id, v_rejected(r).source_name, v_rejected(r).stg_id,
            v_rejected(r).source_key, v_rejected(r).rule_code, v_rejected(r).reason,
            v_rejected(r).raw_data, v_rejected(r).rejected_at
          );
        v_rej_cnt := v_rej_cnt + v_rejected.COUNT;
      END IF;

      FORALL m IN 1 .. v_proc_ids.COUNT
        UPDATE stg_recalls SET is_processed = 'Y' WHERE stg_id = v_proc_ids(m);

      COMMIT;
    END LOOP;
    CLOSE c_stg;

    UPDATE load_runs
    SET    finished_at   = SYSTIMESTAMP,
           rows_read     = v_read,
           rows_loaded   = v_loaded,
           rows_rejected = v_rej_cnt
    WHERE  load_id = p_load_id;
    COMMIT;

    print_load_report(p_load_id);
  END load_recalls;

  -- -------------------------------------------------------------------
  -- Load report: totals, duration and rejections grouped by rule and reason
  -- -------------------------------------------------------------------
  PROCEDURE print_load_report(p_load_id IN NUMBER) IS
    v_rec load_runs%ROWTYPE;
    v_sec NUMBER;
  BEGIN
    SELECT * INTO v_rec FROM load_runs WHERE load_id = p_load_id;
    v_sec := ROUND((CAST(v_rec.finished_at AS DATE) - CAST(v_rec.started_at AS DATE)) * 86400);

    DBMS_OUTPUT.PUT_LINE('=====================================================');
    DBMS_OUTPUT.PUT_LINE('LOAD REPORT | Load ID: ' || v_rec.load_id || ' | Source: ' || v_rec.source_name);
    DBMS_OUTPUT.PUT_LINE('Rows Read: ' || v_rec.rows_read || ' | Loaded: ' || v_rec.rows_loaded
                         || ' | Rejected: ' || v_rec.rows_rejected);
    DBMS_OUTPUT.PUT_LINE('Duration: ' || v_sec || ' seconds');
    DBMS_OUTPUT.PUT_LINE('-----------------------------------------------------');
    DBMS_OUTPUT.PUT_LINE('Rejections grouped by rule and reason:');
    FOR r IN (
      SELECT rule_code,
             CASE WHEN reason LIKE '%model year:%' OR reason LIKE 'Duplicate%' OR reason LIKE 'Implausible%'
                  THEN SUBSTR(reason, 1, INSTR(reason, ':'))
                  ELSE reason END AS reason_group,
             COUNT(*) AS cnt
      FROM   rejected_rows
      WHERE  load_id = p_load_id
      GROUP  BY rule_code,
             CASE WHEN reason LIKE '%model year:%' OR reason LIKE 'Duplicate%' OR reason LIKE 'Implausible%'
                  THEN SUBSTR(reason, 1, INSTR(reason, ':'))
                  ELSE reason END
      ORDER  BY cnt DESC
    ) LOOP
      DBMS_OUTPUT.PUT_LINE('  [' || r.rule_code || '] ' || r.reason_group || ' -> ' || r.cnt || ' rows');
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('=====================================================');
  END print_load_report;

END nhtsa_etl_pkg;
/

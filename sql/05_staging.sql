-- =====================================================================
-- 05_staging.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR (after 04_security.sql)
-- Only a Ministry analyst may stage data (checked by CM_SECURITY_PKG).
-- 1. Creates the three staging tables
-- 2. Creates package CM_STAGING_PKG, which copies every raw row from the
--    external tables into the staging tables using BULK COLLECT + FORALL
--    and records the load in LOAD_BATCHES.
--
-- Staging tables hold the raw text exactly as it was in the file, plus
-- the row number and the batch it belongs to. They are emptied at the
-- start of each new load: the permanent record of bad rows is kept in
-- REJECTED_ROWS (next step), not here.
--
-- Safe to re-run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Drop staging tables if they exist
-- ---------------------------------------------------------------------
BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE  table_name IN ('STG_GBD', 'STG_WORLDBANK', 'STG_GLOBOCAN')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' PURGE';
  END LOOP;
END;
/

-- ---------------------------------------------------------------------
-- 1. Staging tables: same text columns as the external tables,
--    plus batch_id and row_no (position of the row in the file)
-- ---------------------------------------------------------------------
CREATE TABLE stg_gbd (
  batch_id              NUMBER        NOT NULL CONSTRAINT fk_stg_gbd_batch REFERENCES load_batches (batch_id),
  row_no                NUMBER        NOT NULL,
  population_group_id   VARCHAR2(50),
  population_group_name VARCHAR2(100),
  measure_id            VARCHAR2(50),
  measure_name          VARCHAR2(100),
  location_id           VARCHAR2(50),
  location_name         VARCHAR2(200),
  sex_id                VARCHAR2(50),
  sex_name              VARCHAR2(50),
  age_id                VARCHAR2(50),
  age_name              VARCHAR2(100),
  cause_id              VARCHAR2(50),
  cause_name            VARCHAR2(100),
  metric_id             VARCHAR2(50),
  metric_name           VARCHAR2(50),
  gbd_year              VARCHAR2(50),
  val                   VARCHAR2(100),
  val_upper             VARCHAR2(100),
  val_lower             VARCHAR2(100),
  CONSTRAINT pk_stg_gbd PRIMARY KEY (batch_id, row_no)
);

CREATE TABLE stg_worldbank (
  batch_id        NUMBER        NOT NULL CONSTRAINT fk_stg_wb_batch REFERENCES load_batches (batch_id),
  row_no          NUMBER        NOT NULL,
  time_year       VARCHAR2(200),
  time_code       VARCHAR2(50),
  country_name    VARCHAR2(200),
  country_code    VARCHAR2(50),
  health_exp_pc   VARCHAR2(100),
  health_exp_gdp  VARCHAR2(100),
  life_exp_total  VARCHAR2(100),
  life_exp_female VARCHAR2(100),
  pop_total       VARCHAR2(100),
  under5_mort     VARCHAR2(100),
  pop_female      VARCHAR2(100),
  CONSTRAINT pk_stg_worldbank PRIMARY KEY (batch_id, row_no)
);

CREATE TABLE stg_globocan (
  batch_id         NUMBER        NOT NULL CONSTRAINT fk_stg_glo_batch REFERENCES load_batches (batch_id),
  row_no           NUMBER        NOT NULL,
  cancer_id        VARCHAR2(50),
  cancer_label     VARCHAR2(100),
  population_id    VARCHAR2(50),
  population       VARCHAR2(200),
  sex              VARCHAR2(50),
  measure_type     VARCHAR2(50),
  cases_base_2024  VARCHAR2(100),
  proj_year        VARCHAR2(50),
  prediction       VARCHAR2(100),
  risk_change      VARCHAR2(100),
  risk_percentage  VARCHAR2(100),
  CONSTRAINT pk_stg_globocan PRIMARY KEY (batch_id, row_no)
);

-- ---------------------------------------------------------------------
-- 2. Package specification: what other code can call
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE cm_staging_pkg AS

  -- Rows fetched from the file per round trip (BULK COLLECT ... LIMIT)
  c_fetch_limit CONSTANT PLS_INTEGER := 1000;

  -- Each procedure: opens a batch, copies the raw rows into staging,
  -- and returns the new batch id.
  PROCEDURE stage_gbd       (p_username IN VARCHAR2, p_batch_id OUT NUMBER);
  PROCEDURE stage_worldbank (p_username IN VARCHAR2, p_batch_id OUT NUMBER);
  PROCEDURE stage_globocan  (p_username IN VARCHAR2, p_batch_id OUT NUMBER);

  -- Stages all three sources and prints a short summary
  PROCEDURE stage_all (p_username IN VARCHAR2);

END cm_staging_pkg;
/

-- ---------------------------------------------------------------------
-- 3. Package body: how it works
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE BODY cm_staging_pkg AS

  -- -------------------------------------------------------------------
  -- Private: open a new batch and return its id
  -- -------------------------------------------------------------------
  FUNCTION open_batch (p_source IN VARCHAR2, p_file IN VARCHAR2, p_user_id IN NUMBER)
    RETURN NUMBER IS
    v_batch_id load_batches.batch_id%TYPE;
  BEGIN
    INSERT INTO load_batches (source_code, file_name, loaded_by, status)
    VALUES (p_source, p_file, p_user_id, 'RUNNING')
    RETURNING batch_id INTO v_batch_id;
    RETURN v_batch_id;
  END open_batch;

  -- -------------------------------------------------------------------
  -- Private: record how many rows were read
  -- -------------------------------------------------------------------
  PROCEDURE set_rows_read (p_batch_id IN NUMBER, p_rows IN NUMBER) IS
  BEGIN
    UPDATE load_batches SET rows_read = p_rows WHERE batch_id = p_batch_id;
  END set_rows_read;

  -- -------------------------------------------------------------------
  -- GBD
  -- -------------------------------------------------------------------
  PROCEDURE stage_gbd (p_username IN VARCHAR2, p_batch_id OUT NUMBER) IS
    CURSOR c_raw IS SELECT * FROM ext_gbd;
    TYPE t_raw IS TABLE OF c_raw%ROWTYPE;
    v_rows   t_raw;
    TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    v_row_no t_num;                  -- position of each row in the file
    v_total  PLS_INTEGER := 0;
    v_user   app_users%ROWTYPE;
  BEGIN
    -- Only an active Ministry analyst may load data
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);
    p_batch_id := open_batch('GBD', 'gbd_africa_women_cancer.csv', v_user.user_id);
    DELETE FROM stg_gbd;

    OPEN c_raw;
    LOOP
      FETCH c_raw BULK COLLECT INTO v_rows LIMIT c_fetch_limit;
      EXIT WHEN v_rows.COUNT = 0;

      -- FORALL only allows i as a collection index, so the row numbers
      -- are worked out first in a normal loop
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_row_no(i) := v_total + i;
      END LOOP;

      FORALL i IN 1 .. v_rows.COUNT
        INSERT INTO stg_gbd VALUES (
          p_batch_id, v_row_no(i),
          v_rows(i).population_group_id, v_rows(i).population_group_name,
          v_rows(i).measure_id,  v_rows(i).measure_name,
          v_rows(i).location_id, v_rows(i).location_name,
          v_rows(i).sex_id,      v_rows(i).sex_name,
          v_rows(i).age_id,      v_rows(i).age_name,
          v_rows(i).cause_id,    v_rows(i).cause_name,
          v_rows(i).metric_id,   v_rows(i).metric_name,
          v_rows(i).gbd_year,    v_rows(i).val,
          v_rows(i).val_upper,   v_rows(i).val_lower);

      v_total := v_total + v_rows.COUNT;
    END LOOP;
    CLOSE c_raw;

    set_rows_read(p_batch_id, v_total);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_raw%ISOPEN THEN CLOSE c_raw; END IF;
      ROLLBACK;
      RAISE;
  END stage_gbd;

  -- -------------------------------------------------------------------
  -- World Bank
  -- -------------------------------------------------------------------
  PROCEDURE stage_worldbank (p_username IN VARCHAR2, p_batch_id OUT NUMBER) IS
    CURSOR c_raw IS SELECT * FROM ext_worldbank;
    TYPE t_raw IS TABLE OF c_raw%ROWTYPE;
    v_rows   t_raw;
    TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    v_row_no t_num;                  -- position of each row in the file
    v_total  PLS_INTEGER := 0;
    v_user   app_users%ROWTYPE;
  BEGIN
    -- Only an active Ministry analyst may load data
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);
    p_batch_id := open_batch('WB', 'worldbank_africa_raw.csv', v_user.user_id);
    DELETE FROM stg_worldbank;

    OPEN c_raw;
    LOOP
      FETCH c_raw BULK COLLECT INTO v_rows LIMIT c_fetch_limit;
      EXIT WHEN v_rows.COUNT = 0;

      -- FORALL only allows i as a collection index, so the row numbers
      -- are worked out first in a normal loop
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_row_no(i) := v_total + i;
      END LOOP;

      FORALL i IN 1 .. v_rows.COUNT
        INSERT INTO stg_worldbank VALUES (
          p_batch_id, v_row_no(i),
          v_rows(i).time_year,      v_rows(i).time_code,
          v_rows(i).country_name,   v_rows(i).country_code,
          v_rows(i).health_exp_pc,  v_rows(i).health_exp_gdp,
          v_rows(i).life_exp_total, v_rows(i).life_exp_female,
          v_rows(i).pop_total,      v_rows(i).under5_mort,
          v_rows(i).pop_female);

      v_total := v_total + v_rows.COUNT;
    END LOOP;
    CLOSE c_raw;

    set_rows_read(p_batch_id, v_total);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_raw%ISOPEN THEN CLOSE c_raw; END IF;
      ROLLBACK;
      RAISE;
  END stage_worldbank;

  -- -------------------------------------------------------------------
  -- GLOBOCAN (all 4 files through one external table)
  -- -------------------------------------------------------------------
  PROCEDURE stage_globocan (p_username IN VARCHAR2, p_batch_id OUT NUMBER) IS
    CURSOR c_raw IS SELECT * FROM ext_globocan;
    TYPE t_raw IS TABLE OF c_raw%ROWTYPE;
    v_rows   t_raw;
    TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
    v_row_no t_num;                  -- position of each row in the file
    v_total  PLS_INTEGER := 0;
    v_user   app_users%ROWTYPE;
  BEGIN
    -- Only an active Ministry analyst may load data
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);
    p_batch_id := open_batch('GLOBOCAN', 'cancer_*.csv (4 files)', v_user.user_id);
    DELETE FROM stg_globocan;

    OPEN c_raw;
    LOOP
      FETCH c_raw BULK COLLECT INTO v_rows LIMIT c_fetch_limit;
      EXIT WHEN v_rows.COUNT = 0;

      -- FORALL only allows i as a collection index, so the row numbers
      -- are worked out first in a normal loop
      FOR i IN 1 .. v_rows.COUNT LOOP
        v_row_no(i) := v_total + i;
      END LOOP;

      FORALL i IN 1 .. v_rows.COUNT
        INSERT INTO stg_globocan VALUES (
          p_batch_id, v_row_no(i),
          v_rows(i).cancer_id,       v_rows(i).cancer_label,
          v_rows(i).population_id,   v_rows(i).population,
          v_rows(i).sex,             v_rows(i).measure_type,
          v_rows(i).cases_base_2024, v_rows(i).proj_year,
          v_rows(i).prediction,      v_rows(i).risk_change,
          v_rows(i).risk_percentage);

      v_total := v_total + v_rows.COUNT;
    END LOOP;
    CLOSE c_raw;

    set_rows_read(p_batch_id, v_total);
    COMMIT;
  EXCEPTION
    WHEN OTHERS THEN
      IF c_raw%ISOPEN THEN CLOSE c_raw; END IF;
      ROLLBACK;
      RAISE;
  END stage_globocan;

  -- -------------------------------------------------------------------
  -- All three, with a summary
  -- -------------------------------------------------------------------
  PROCEDURE stage_all (p_username IN VARCHAR2) IS
    v_gbd NUMBER;
    v_wb  NUMBER;
    v_glo NUMBER;
    v_user app_users%ROWTYPE;

    PROCEDURE print_line (p_batch_id IN NUMBER) IS
      r load_batches%ROWTYPE;
    BEGIN
      SELECT * INTO r FROM load_batches WHERE batch_id = p_batch_id;
      DBMS_OUTPUT.PUT_LINE(RPAD(r.source_code, 10) || ' batch ' || LPAD(r.batch_id, 4)
                           || '   rows read: ' || LPAD(r.rows_read, 6));
    END print_line;
  BEGIN
    -- check first, so nothing is started for a user who is not allowed
    v_user := cm_security_pkg.check_user(p_username, cm_security_pkg.c_analyst);
    stage_gbd       (p_username, v_gbd);
    stage_worldbank (p_username, v_wb);
    stage_globocan  (p_username, v_glo);

    DBMS_OUTPUT.PUT_LINE('=== Raw data staged ===');
    print_line(v_gbd);
    print_line(v_wb);
    print_line(v_glo);
  END stage_all;

END cm_staging_pkg;
/

-- ---------------------------------------------------------------------
-- 4. Run it and check
-- ---------------------------------------------------------------------
SET SERVEROUTPUT ON
EXEC cm_staging_pkg.stage_all('analyst');

-- A health officer is not allowed to load data, even from SQL Developer
BEGIN
  cm_staging_pkg.stage_all('officer_rwa');
EXCEPTION
  WHEN cm_security_pkg.e_not_allowed THEN
    DBMS_OUTPUT.PUT_LINE('BLOCKED as expected: ' || SQLERRM);
END;
/

-- Expected: STG_GBD 22032 | STG_WORLDBANK 3569 | STG_GLOBOCAN 2376
SELECT 'STG_GBD'       AS stg_table, COUNT(*) AS row_count FROM stg_gbd       UNION ALL
SELECT 'STG_WORLDBANK',               COUNT(*)              FROM stg_worldbank UNION ALL
SELECT 'STG_GLOBOCAN',                COUNT(*)              FROM stg_globocan;

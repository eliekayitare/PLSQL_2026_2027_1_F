-- =====================================================================
-- 03_external_tables.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: CANCER_MONITOR
-- Creates one external table per data source. An external table does
-- not store data: Oracle reads the CSV file each time it is queried.
--
-- Every column is read as text (VARCHAR2) on purpose. The raw files
-- contain things like ".." for missing values, blank lines and footer
-- notes; if Oracle tried to read them as numbers here, those rows would
-- be thrown away silently. Reading everything as text means every row
-- reaches PL/SQL, where it is checked and either loaded or rejected
-- with a reason.
--
-- Safe to re-run.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 0. Clean up (including the earlier test table)
-- ---------------------------------------------------------------------
BEGIN
  FOR t IN (SELECT table_name FROM user_tables
            WHERE  table_name IN ('EXT_TEST', 'EXT_GBD', 'EXT_WORLDBANK', 'EXT_GLOBOCAN')) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' PURGE';
  END LOOP;
END;
/

-- ---------------------------------------------------------------------
-- 1. GBD: gbd_africa_women_cancer.csv (22,032 data rows, 18 columns)
-- ---------------------------------------------------------------------
CREATE TABLE ext_gbd (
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
  val_lower             VARCHAR2(100)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY cm_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    CHARACTERSET AL32UTF8
    SKIP 1
    LOGFILE cm_log_dir:'ext_gbd.log'
    BADFILE cm_log_dir:'ext_gbd.bad'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    (
      population_group_id CHAR(50),  population_group_name CHAR(100),
      measure_id          CHAR(50),  measure_name          CHAR(100),
      location_id         CHAR(50),  location_name         CHAR(200),
      sex_id              CHAR(50),  sex_name              CHAR(50),
      age_id              CHAR(50),  age_name              CHAR(100),
      cause_id            CHAR(50),  cause_name            CHAR(100),
      metric_id           CHAR(50),  metric_name           CHAR(50),
      gbd_year            CHAR(50),  val                   CHAR(100),
      val_upper           CHAR(100), val_lower             CHAR(100)
    )
  )
  LOCATION ('gbd_africa_women_cancer.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- 2. World Bank: worldbank_africa_raw.csv (wide layout: one row per
--    country and year, one column per indicator; ".." = missing)
--    The 5 footer lines (blank rows, "Data from database...",
--    "Last Updated...") are read too, and rejected later in PL/SQL.
-- ---------------------------------------------------------------------
CREATE TABLE ext_worldbank (
  time_year       VARCHAR2(200),
  time_code       VARCHAR2(50),
  country_name    VARCHAR2(200),
  country_code    VARCHAR2(50),
  health_exp_pc   VARCHAR2(100),   -- SH.XPD.CHEX.PC.CD
  health_exp_gdp  VARCHAR2(100),   -- SH.XPD.CHEX.GD.ZS
  life_exp_total  VARCHAR2(100),   -- SP.DYN.LE00.IN
  life_exp_female VARCHAR2(100),   -- SP.DYN.LE00.FE.IN
  pop_total       VARCHAR2(100),   -- SP.POP.TOTL
  under5_mort     VARCHAR2(100),   -- SH.DYN.MORT
  pop_female      VARCHAR2(100)    -- SP.POP.TOTL.FE.IN
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY cm_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    CHARACTERSET AL32UTF8
    SKIP 1
    LOGFILE cm_log_dir:'ext_worldbank.log'
    BADFILE cm_log_dir:'ext_worldbank.bad'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    (
      time_year      CHAR(200), time_code       CHAR(50),
      country_name   CHAR(200), country_code    CHAR(50),
      health_exp_pc  CHAR(100), health_exp_gdp  CHAR(100),
      life_exp_total CHAR(100), life_exp_female CHAR(100),
      pop_total      CHAR(100), under5_mort     CHAR(100),
      pop_female     CHAR(100)
    )
  )
  LOCATION ('worldbank_africa_raw.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- 3. GLOBOCAN Cancer Tomorrow: the 4 files share one layout, so one
--    external table reads all 4. Each file has its own header line;
--    LOAD WHEN skips those header lines.
--    measure_type: 0 = incidence, 1 = mortality. cancer_id: 20 = breast, 23 = cervix.
-- ---------------------------------------------------------------------
CREATE TABLE ext_globocan (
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
  risk_percentage  VARCHAR2(100)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY cm_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    CHARACTERSET AL32UTF8
    LOAD WHEN (cancer_id != 'cancer_id')
    LOGFILE cm_log_dir:'ext_globocan.log'
    BADFILE cm_log_dir:'ext_globocan.bad'
    DISCARDFILE cm_log_dir:'ext_globocan.dsc'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    (
      cancer_id       CHAR(50),  cancer_label    CHAR(100),
      population_id   CHAR(50),  population      CHAR(200),
      sex             CHAR(50),  measure_type    CHAR(50),
      cases_base_2024 CHAR(100), proj_year       CHAR(50),
      prediction      CHAR(100), risk_change     CHAR(100),
      risk_percentage CHAR(100)
    )
  )
  LOCATION ('cancer_breast_incidence.csv', 'cancer_breast_mortality.csv',
            'cancer_cervix_incidence.csv', 'cancer_cervix_mortality.csv')
)
REJECT LIMIT UNLIMITED;

-- ---------------------------------------------------------------------
-- Check: expected  GBD 22032 | WORLDBANK 3569 (3564 data + 5 footer) | GLOBOCAN 2376
-- ---------------------------------------------------------------------
SELECT 'EXT_GBD'       AS ext_table, COUNT(*) AS row_count FROM ext_gbd       UNION ALL
SELECT 'EXT_WORLDBANK',               COUNT(*)              FROM ext_worldbank UNION ALL
SELECT 'EXT_GLOBOCAN',                COUNT(*)              FROM ext_globocan;

-- =====================================================================
-- Food Safe Watch - 02_external_table.sql
-- Run as FOODSAFE (XEPDB1).
--
-- STAGING: the raw CSV is read through an EXTERNAL TABLE.
--   * The data stays in the file C:\foodsafe\data\...csv - Oracle reads it
--     every time you SELECT from the table. Nothing is copied yet.
--   * Every column is VARCHAR2 (text) on purpose: the raw data is NOT trusted.
--     Wrong dates, empty scores, etc. must still be readable here, so the
--     PL/SQL load (step 3) can inspect each value and decide: load or reject.
--
-- CSV facts checked before writing this (see data/README.md):
--   329,120 rows + 1 header line, 26 columns, UTF-8, comma separated,
--   text with commas is inside "double quotes", no line breaks inside fields,
--   longest field = VIOLATION DESCRIPTION, 360 characters.
-- =====================================================================

-- Drop the old version if the script is run again
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE stg_inspections_ext';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -942 THEN   -- -942 = table does not exist: that is fine
      RAISE;
    END IF;
END;
/

CREATE TABLE stg_inspections_ext (
  camis              VARCHAR2(20),
  dba                VARCHAR2(200),
  boro               VARCHAR2(30),
  building           VARCHAR2(30),
  street             VARCHAR2(100),
  zipcode            VARCHAR2(20),
  phone              VARCHAR2(30),
  cuisine            VARCHAR2(100),
  inspection_date    VARCHAR2(20),
  action_text        VARCHAR2(300),
  violation_code     VARCHAR2(20),
  violation_desc     VARCHAR2(1000),
  critical_flag      VARCHAR2(30),
  score              VARCHAR2(20),
  grade              VARCHAR2(10),
  grade_date         VARCHAR2(20),
  record_date        VARCHAR2(20),
  inspection_type    VARCHAR2(100),
  latitude           VARCHAR2(30),
  longitude          VARCHAR2(30),
  community_board    VARCHAR2(10),
  council_district   VARCHAR2(10),
  census_tract       VARCHAR2(20),
  bin                VARCHAR2(20),
  bbl                VARCHAR2(20),
  nta                VARCHAR2(10)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY foodsafe_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY 0X'0A'
    CHARACTERSET AL32UTF8
    SKIP 1
    BADFILE foodsafe_data_dir:'stg_inspections.bad'
    LOGFILE foodsafe_data_dir:'stg_inspections.log'
    FIELDS TERMINATED BY ','
    OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    (
      camis            CHAR(20),
      dba              CHAR(200),
      boro             CHAR(30),
      building         CHAR(30),
      street           CHAR(100),
      zipcode          CHAR(20),
      phone            CHAR(30),
      cuisine          CHAR(100),
      inspection_date  CHAR(20),
      action_text      CHAR(300),
      violation_code   CHAR(20),
      violation_desc   CHAR(1000),
      critical_flag    CHAR(30),
      score            CHAR(20),
      grade            CHAR(10),
      grade_date       CHAR(20),
      record_date      CHAR(20),
      inspection_type  CHAR(100),
      latitude         CHAR(30),
      longitude        CHAR(30),
      community_board  CHAR(10),
      council_district CHAR(10),
      census_tract     CHAR(20),
      bin              CHAR(20),
      bbl              CHAR(20),
      nta              CHAR(10)
    )
  )
  LOCATION ('DOHMH_New_York_City_Restaurant_Inspection_Results.csv')
)
REJECT LIMIT UNLIMITED;

-- =====================================================================
-- CHECKS - run one at a time (Ctrl+Enter)
-- =====================================================================

-- Check 1: total rows read from the file. Expected: 329120
SELECT COUNT(*) AS total_rows FROM stg_inspections_ext;

-- Check 2: rows per borough. Expected: Manhattan 129103, Brooklyn 81198,
-- Queens 76252, Bronx 32135, Staten Island 10339, "0" 93
SELECT boro, COUNT(*) AS row_count
FROM   stg_inspections_ext
GROUP  BY boro
ORDER  BY row_count DESC;

-- Check 3: look at a few raw rows of the boroughs we will load
SELECT camis, dba, boro, cuisine, inspection_date, violation_code,
       critical_flag, score, grade, inspection_type
FROM   stg_inspections_ext
WHERE  boro IN ('Bronx', 'Staten Island')
FETCH FIRST 10 ROWS ONLY;

-- Check 4: the data problems in our scope (Bronx + Staten Island).
-- Expected: 42474 rows, 471 placeholder dates, 1737 empty scores,
--           432 inspections with no violation code
SELECT COUNT(*)                                                    AS rows_in_scope,
       SUM(CASE WHEN inspection_date = '01/01/1900' THEN 1 ELSE 0 END) AS placeholder_dates,
       SUM(CASE WHEN score IS NULL THEN 1 ELSE 0 END)                AS empty_scores,
       SUM(CASE WHEN violation_code IS NULL
                 AND inspection_date <> '01/01/1900' THEN 1 ELSE 0 END) AS no_violation_code
FROM   stg_inspections_ext
WHERE  boro IN ('Bronx', 'Staten Island');

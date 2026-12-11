-- 03_staging_external.sql
-- External table + staging setup for Nigeria MICS 2021 hh_selected.csv
-- Student: Mpole Qketzia (29027)
--
-- NOTE: Update the directory path to match your Oracle server path.
-- The CSV was exported from hh.sav with selected columns.

-- Create the directory if the user has the privilege. Otherwise a DBA must create it
-- once and grant READ on it to the project user (see README step 2).
BEGIN
  EXECUTE IMMEDIATE 'CREATE OR REPLACE DIRECTORY mics_data_dir AS ''C:\mics_data''';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE = -1031 THEN
      DBMS_OUTPUT.PUT_LINE('Note: no CREATE DIRECTORY privilege. Ask a DBA to create MICS_DATA_DIR and grant READ.');
    ELSE
      RAISE;
    END IF;
END;
/
-- Example (run as DBA): GRANT READ, WRITE ON DIRECTORY mics_data_dir TO your_user;

-- Drop external table if it exists
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE ext_hh_raw';
EXCEPTION WHEN OTHERS THEN
  IF SQLCODE != -942 THEN RAISE; END IF;
END;
/

CREATE TABLE ext_hh_raw (
  hh1      VARCHAR2(50),
  hh2      VARCHAR2(50),
  hh6      VARCHAR2(20),
  hh7      VARCHAR2(20),
  zone     VARCHAR2(20),
  hh48     VARCHAR2(20),
  hhsex    VARCHAR2(20),
  hhage    VARCHAR2(20),
  helevel  VARCHAR2(20),
  ws1      VARCHAR2(20),
  ws11     VARCHAR2(20),
  hc8      VARCHAR2(20),
  hc11     VARCHAR2(20),
  hc14     VARCHAR2(20),
  eu1      VARCHAR2(20),
  hw1      VARCHAR2(20),
  hw7a     VARCHAR2(20),
  windex5  VARCHAR2(20),
  wscore   VARCHAR2(50),
  hhweight VARCHAR2(50)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY mics_data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    SKIP 1
    BADFILE mics_data_dir:'hh_selected.bad'
    LOGFILE mics_data_dir:'hh_selected.log'
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
    (
      hh1, hh2, hh6, hh7, "ZONE", hh48, hhsex, hhage, helevel,
      ws1, ws11, hc8, hc11, hc14, eu1, hw1, hw7a, windex5, wscore, hhweight
    )
  )
  LOCATION ('hh_selected.csv')
)
REJECT LIMIT UNLIMITED;

-- Helper view for quick raw count check
CREATE OR REPLACE VIEW vw_staging_summary AS
SELECT COUNT(*) AS raw_count FROM ext_hh_raw;

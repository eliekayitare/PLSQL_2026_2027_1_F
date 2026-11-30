-- =====================================================================
-- 02_staging.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- Step 1 of loading: let Oracle SEE the raw files in C:\climate_data.
-- =====================================================================

-- Drop the old version if it exists, so this script can be run again.
BEGIN
  EXECUTE IMMEDIATE 'DROP TABLE ext_sites_raw';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -942 THEN RAISE; END IF;   -- -942 = table did not exist, which is fine
END;
/

-- External table = a "window" onto a file. Oracle reads the file live on every SELECT.
-- Every column is plain text so dirty values ("-2,08", empty longitude) arrive untouched.
--   RECORDS DELIMITED BY 0x'0A'  each line ends with a "line feed" character. Our Python
--                                script writes that. (NEWLINE would expect Windows' two-character
--                                ending, so Oracle read the whole file as ONE record.)
--   SKIP 1                       ignore the header line
--   OPTIONALLY ENCLOSED BY '"'   handle values wrapped in quotes, like "-2,08"
--   no LRTRIM on purpose         spaces are kept so the cleaning step can show it removing them
--   NOLOGFILE/NOBADFILE/...      stops Oracle writing extra files into the folder
CREATE TABLE ext_sites_raw (
  site_code        VARCHAR2(100),
  site_name        VARCHAR2(200),
  district         VARCHAR2(200),
  crop             VARCHAR2(100),
  cooperative_name VARCHAR2(300),
  latitude         VARCHAR2(100),
  longitude        VARCHAR2(100)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY climate_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY X'0A'
    NOLOGFILE NOBADFILE NODISCARDFILE
    SKIP 1
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"'
    MISSING FIELD VALUES ARE NULL
  )
  LOCATION ('sites_raw.csv')
)
REJECT LIMIT UNLIMITED;

-- CHECK 1: should return 21 (20 sites + 1 duplicate row we injected).
SELECT COUNT(*) AS sites_rows FROM ext_sites_raw;

-- CHECK 2: the dirty rows. Look for NYARUGURU in capitals, "  kamonyi " with spaces,
-- "coffee " with a trailing space, "Tea", a latitude of -2,08 and an empty longitude.
SELECT site_code, '[' || district || ']' AS district, '[' || crop || ']' AS crop,
       latitude, longitude
FROM   ext_sites_raw
WHERE  site_code IN ('NYR-C1','KAM-C1','KAR-C1','NMG-T1','MUH-C1','NGO-C1');

-- CHECK 3: can Oracle open a JSON file? Returns its size in bytes (about 100,000 to 300,000).
SELECT DBMS_LOB.GETLENGTH(BFILENAME('CLIMATE_DIR', 'HUY-C1.json')) AS json_bytes FROM dual;

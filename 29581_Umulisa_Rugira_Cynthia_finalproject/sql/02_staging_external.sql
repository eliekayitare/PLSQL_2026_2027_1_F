-- 02_staging_external.sql   RUN AS: lf_app
-- STAGING TABLE = the raw CSV exactly as it is. Every column is text, no keys,
-- so every raw row can be read, even the bad ones. Cleaning is done later by pkg_load.
--
-- BEFORE running: put the CSV in C:\lf_data\ and name it lost_found.csv.
-- Open it in Notepad and check line 1 is the header with these 7 columns, in this order:
--   date_of_item_found,item_code,airport_city,terminal,item_category,item_description,note
-- If your columns are in a different order, change the list in parentheses at the bottom.

CREATE TABLE stg_found_items (
  date_of_item_found VARCHAR2(30),
  item_code          VARCHAR2(50),
  airport_city       VARCHAR2(100),
  terminal           VARCHAR2(50),
  item_category      VARCHAR2(100),
  item_description   VARCHAR2(1000),
  note               VARCHAR2(1000)
)
ORGANIZATION EXTERNAL (
  TYPE ORACLE_LOADER
  DEFAULT DIRECTORY data_dir
  ACCESS PARAMETERS (
    RECORDS DELIMITED BY NEWLINE
    SKIP 1
    NOBADFILE NOLOGFILE NODISCARDFILE
    FIELDS TERMINATED BY ',' OPTIONALLY ENCLOSED BY '"' LRTRIM
    MISSING FIELD VALUES ARE NULL
    ( date_of_item_found CHAR(30),
      item_code          CHAR(50),
      airport_city       CHAR(100),
      terminal           CHAR(50),
      item_category      CHAR(100),
      item_description   CHAR(1000),
      note               CHAR(1000) )
  )
  LOCATION ('lost_found.csv')
)
REJECT LIMIT UNLIMITED;

-- CHECKS (run these and look at the numbers - they go in your report):
SELECT COUNT(*) AS rows_in_file FROM stg_found_items;
SELECT * FROM stg_found_items FETCH FIRST 10 ROWS ONLY;

-- How many rows per month? Use this to choose a date range of 15,000-20,000 rows.
-- (dates are text DD-MM-YYYY, so month = characters 4 to 10)
SELECT SUBSTR(date_of_item_found, 4, 7) AS month_mm_yyyy, COUNT(*) AS rows_count
FROM stg_found_items
GROUP BY SUBSTR(date_of_item_found, 4, 7)
ORDER BY SUBSTR(date_of_item_found, 7, 4), SUBSTR(date_of_item_found, 4, 2);

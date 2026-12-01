-- =====================================================================
-- Food Safe Watch - 00_setup_as_system.sql
-- Run ONCE as SYSTEM, connected to the pluggable database XEPDB1
-- (SQL Developer: connection with Service name = XEPDB1).
--
-- What it does:
--   1. creates the schema owner FOODSAFE
--   2. gives it the privileges the project needs
--   3. creates an Oracle DIRECTORY that points to the folder holding the CSV
--      (needed for the external table in step 3)
-- =====================================================================

-- 1. Schema owner (change the password if you want)
CREATE USER foodsafe IDENTIFIED BY FoodSafe2026
  DEFAULT TABLESPACE users
  QUOTA UNLIMITED ON users;

-- 2. Privileges
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE SYNONYM
  TO foodsafe;

-- 3. Folder with the CSV file.
--    >>> Change the path to the real folder on YOUR computer. <<<
--    The folder must exist and contain
--    DOHMH_New_York_City_Restaurant_Inspection_Results.csv
CREATE OR REPLACE DIRECTORY foodsafe_data_dir AS 'C:\foodsafe\data';
GRANT READ, WRITE ON DIRECTORY foodsafe_data_dir TO foodsafe;

-- Check: should list FOODSAFE_DATA_DIR with your path
SELECT directory_name, directory_path
FROM   all_directories
WHERE  directory_name = 'FOODSAFE_DATA_DIR';

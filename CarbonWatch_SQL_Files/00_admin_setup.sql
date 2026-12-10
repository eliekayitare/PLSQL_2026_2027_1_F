-- =====================================================
-- FILE   : 00_admin_setup.sql
-- Project: CarbonWatch RW (INSY 8311 Final Project)
-- Author : Nurssah Ufitinema | ID: 29584
-- Purpose: lets the user LECTURER read the CSV file from the folder C:\oracle_data
-- Run as : SYS (administrator), once, BEFORE the other files.
--          In PowerShell:  $env:ORACLE_SID = "XE"
--                          sqlplus / as sysdba
-- Needs  : the folder C:\oracle_data exists and contains owid_co2.csv
-- =====================================================

-- Move to my database XEPDB1 (the directory must be created here, not in CDB$ROOT).
ALTER SESSION SET CONTAINER = XEPDB1;

-- Make a directory named CO2_DIR that points to the folder with the CSV file.
CREATE OR REPLACE DIRECTORY co2_dir AS 'C:\oracle_data';

-- Let the user LECTURER read the CSV file and write log files in this folder only.
GRANT READ, WRITE ON DIRECTORY co2_dir TO lecturer;

-- Check: should show 1 row with CO2_DIR and C:\oracle_data
SELECT dba_directories.directory_name, dba_directories.directory_path
FROM dba_directories
WHERE dba_directories.directory_name = 'CO2_DIR';
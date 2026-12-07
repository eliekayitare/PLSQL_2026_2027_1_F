-- =====================================================================
-- EV Charge Watch  |  03a_directory_as_system.sql
-- Run ONCE as SYSTEM (or another DBA user), connected to XEPDB1.
-- Creates the Oracle DIRECTORY that points at the folder holding the
-- Palo Alto CSV, and lets the project schema read it and write the
-- external table's log and bad files there.
-- BEFORE RUNNING:
--   1. Create the folder on the DATABASE SERVER (not just your laptop,
--      if Oracle runs in Docker or a VM).
--   2. Copy the CSV into it and name it EVChargingStationUsage.csv
--      (or change the LOCATION in 03_staging.sql to match your name).
--   3. Pick the path line below that matches your setup.
-- =====================================================================

-- Oracle XE installed on Windows:
CREATE OR REPLACE DIRECTORY ev_data_dir AS 'C:\ev_data';
GRANT READ, WRITE ON DIRECTORY ev_data_dir TO ev_watch;

 -- Check:
-- SELECT directory_name, directory_path FROM all_directories
-- WHERE  directory_name = 'EV_DATA_DIR';
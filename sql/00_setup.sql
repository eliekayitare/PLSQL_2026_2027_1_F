-- =====================================================================
-- 00_setup.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- One-time setup. RUN AS SYSTEM, connected to XEPDB1.
--   1. Creates the project schema CANCER_MONITOR
--   2. Gives it the privileges the project needs
--   3. Creates the Oracle directories the external tables read from
--
-- Before running:
--   * Replace ChangeMe_2026 below with a password of your choice.
--   * Create the folder C:\oracle_logs\cancer_monitor in File Explorer
--     (Oracle writes external-table log files there).
-- =====================================================================

-- Make sure we are in the pluggable database, not the root container.
ALTER SESSION SET CONTAINER = XEPDB1;

-- ---------------------------------------------------------------------
-- 1. Project schema
-- ---------------------------------------------------------------------
CREATE USER cancer_monitor IDENTIFIED BY "ChangeMe_2026"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA UNLIMITED ON users;

-- ---------------------------------------------------------------------
-- 2. Privileges: only what the project uses
-- ---------------------------------------------------------------------
GRANT CREATE SESSION   TO cancer_monitor;  -- log in
GRANT CREATE TABLE     TO cancer_monitor;  -- tables and external tables
GRANT CREATE VIEW      TO cancer_monitor;  -- analysis views (dashboard + AI)
GRANT CREATE SEQUENCE  TO cancer_monitor;
GRANT CREATE PROCEDURE TO cancer_monitor;  -- procedures, functions, packages
GRANT CREATE TRIGGER   TO cancer_monitor;
GRANT CREATE TYPE      TO cancer_monitor;  -- collection types for BULK COLLECT

-- ---------------------------------------------------------------------
-- 3. Directories for the external tables
--    data_dir : the repo's data\raw folder (read only)
--    log_dir  : where Oracle writes load logs (kept out of the repo)
-- ---------------------------------------------------------------------
CREATE OR REPLACE DIRECTORY cm_data_dir AS 'C:\Users\LOYAL\PLSQL_2026_2027_1_F\data\raw';
CREATE OR REPLACE DIRECTORY cm_log_dir  AS 'C:\oracle_logs\cancer_monitor';

GRANT READ        ON DIRECTORY cm_data_dir TO cancer_monitor;
GRANT READ, WRITE ON DIRECTORY cm_log_dir  TO cancer_monitor;

-- ---------------------------------------------------------------------
-- Check: should list the two directories
-- ---------------------------------------------------------------------
SELECT directory_name, directory_path
FROM   all_directories
WHERE  directory_name LIKE 'CM\_%' ESCAPE '\';

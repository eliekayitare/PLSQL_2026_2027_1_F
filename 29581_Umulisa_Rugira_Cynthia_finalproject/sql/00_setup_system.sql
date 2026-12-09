-- 00_setup_system.sql
-- RUN AS: SYSTEM (once). Creates the project user, the read-only AI user and the data folder.
-- Oracle XE 21c: the pluggable database is XEPDB1. (On XE 11g remove the ALTER SESSION line.)
ALTER SESSION SET CONTAINER = XEPDB1;

-- 1. The project owner (everything is built here)
CREATE USER lf_app IDENTIFIED BY "ChangeMe_123"
  DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE TO lf_app;

-- 2. Read-only user for the "Ask your system" AI feature (gets SELECT on v_ views only, in 06_views.sql)
CREATE USER ai_reader IDENTIFIED BY "ReadOnly_123";
GRANT CREATE SESSION TO ai_reader;

-- 3. Folder that holds the CSV file. Create the folder on your PC first (C:\lf_data)
--    and save the downloaded file there as lost_found.csv
CREATE OR REPLACE DIRECTORY data_dir AS 'C:\lf_data';
GRANT READ, WRITE ON DIRECTORY data_dir TO lf_app;

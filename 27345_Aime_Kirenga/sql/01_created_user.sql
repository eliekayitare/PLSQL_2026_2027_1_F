-- =========================================================
-- 01_create_user.sql
-- Run as SYS (SYSDBA) connected to the pluggable database XEPDB1.
-- =========================================================

-- Only needed if your connection points at the root container (SID xe).
-- If you connect with Service name XEPDB1, you can skip this line.
ALTER SESSION SET CONTAINER = XEPDB1;

-- 1. Project schema (choose your own password)
CREATE USER airq IDENTIFIED BY Airq2026
  DEFAULT TABLESPACE users
  QUOTA UNLIMITED ON users;

-- 2. Privileges (added step by step during the project)
GRANT CREATE SESSION, CREATE TABLE, CREATE SEQUENCE TO airq;   -- Step 3: tables
GRANT CREATE PROCEDURE TO airq;                                 -- Step 4: packages
GRANT CREATE TRIGGER   TO airq;                                 -- Step 7: triggers
GRANT CREATE VIEW      TO airq;                                 -- Step 9: views

-- 3. Folder that holds the CSV (Step 4)
CREATE DIRECTORY airq_data AS 'C:\airq_data';
GRANT READ, WRITE ON DIRECTORY airq_data TO airq;
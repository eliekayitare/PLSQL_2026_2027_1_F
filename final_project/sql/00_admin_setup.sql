-- =====================================================================
-- 00_admin_setup.sql   (run ONCE, as SYSTEM)
-- Connect to the pluggable database XEPDB1 (not the root container).
-- This does NOT touch your class practice tables.
-- =====================================================================

-- If your connection lands in the root container, uncomment this line:
-- ALTER SESSION SET CONTAINER = XEPDB1;

-- 1. Two project schemas (a "schema" is just a database user that owns tables).
--    CLIMATE_DEV   = where we build and experiment
--    CLIMATE_CLASS = rebuilt from the class branch files, used for the demo
CREATE USER climate_dev   IDENTIFIED BY "ChangeMe_Dev_1";
CREATE USER climate_class IDENTIFIED BY "ChangeMe_Class_1";

-- 2. What each schema is allowed to create (nothing more than it needs).
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER TO climate_dev;
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER TO climate_class;

-- 3. Space to store data. If this fails, run:
--    SELECT tablespace_name FROM dba_tablespaces;   and use the right name.
ALTER USER climate_dev   QUOTA UNLIMITED ON users;
ALTER USER climate_class QUOTA UNLIMITED ON users;

-- 4. A "directory" is Oracle's name for a folder it is allowed to read files from.
--    The folder must exist on the computer where Oracle runs.
--    Create C:\climate_data first, then run this. (Tell me if Oracle runs in Docker.)
CREATE OR REPLACE DIRECTORY climate_dir AS 'C:\climate_data';
GRANT READ, WRITE ON DIRECTORY climate_dir TO climate_dev;
GRANT READ, WRITE ON DIRECTORY climate_dir TO climate_class;

-- Check: both users should be listed.
SELECT username FROM all_users WHERE username LIKE 'CLIMATE%';
-- testing
/* =====================================================================
   Rwanda Youth Employment & Labour Market Insights System
   INSY 8311 - Database Development with PL/SQL - Final Project
   Student : Rwigamba Irakoze Corban (20251SEN254)
   File    : 00_setup_users.sql
   Run as  : SYSTEM (or SYS) connected to the PLUGGABLE database XEPDB1
             e.g.  sqlplus system/<pwd>@localhost:1521/XEPDB1
   Purpose : Create the three database accounts and the data directory.
   ---------------------------------------------------------------------
   Why three database accounts?
     LFS_OWNER : owns every table, package and trigger (the schema).
     LFS_APP   : the website connects with this account. It can ONLY
                 EXECUTE the API packages - it cannot touch tables
                 directly, so every action goes through PL/SQL checks.
     LFS_AI    : the AI feature connects with this account. It can ONLY
                 SELECT from the AI views - it can never change data.
   The three APPLICATION roles (Admin, Analyst, Officer) are stored in the
   APP_USER table and checked inside PL/SQL (see 04_security_pkg.sql).
   ===================================================================== */

-- Change these passwords if you want, but then update app/.env too.
DEFINE owner_pwd = "Owner#2026"
DEFINE app_pwd   = "App#2026"
DEFINE ai_pwd    = "Ai#2026"

-- Folder ON THE DATABASE SERVER that holds the CSV files.
-- Windows XE example : C:\lfs_data
-- Linux / Docker     : /opt/oracle/lfs_data
DEFINE data_dir = "C:\lfs_data"

ALTER SESSION SET CONTAINER = XEPDB1;

-- ---------- clean re-run (ignore errors the first time) ----------
BEGIN
  FOR u IN (SELECT username FROM dba_users
            WHERE username IN ('LFS_OWNER','LFS_APP','LFS_AI')) LOOP
    EXECUTE IMMEDIATE 'DROP USER ' || u.username || ' CASCADE';
  END LOOP;
END;
/

-- ---------- schema owner ----------
CREATE USER lfs_owner IDENTIFIED BY "&owner_pwd"
  DEFAULT TABLESPACE users
  TEMPORARY TABLESPACE temp
  QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE,
      CREATE TRIGGER, CREATE SEQUENCE, CREATE TYPE, CREATE SYNONYM,
      CREATE JOB
   TO lfs_owner;

-- ---------- website account (execute packages only) ----------
CREATE USER lfs_app IDENTIFIED BY "&app_pwd";
GRANT CREATE SESSION, CREATE SYNONYM TO lfs_app;

-- ---------- AI account (read views only) ----------
CREATE USER lfs_ai IDENTIFIED BY "&ai_pwd";
GRANT CREATE SESSION, CREATE SYNONYM TO lfs_ai;

-- ---------- directory for external tables ----------
CREATE OR REPLACE DIRECTORY lfs_data_dir AS '&data_dir';
GRANT READ, WRITE ON DIRECTORY lfs_data_dir TO lfs_owner;

-- ---------- verification ----------
SELECT username, account_status, created
FROM   dba_users
WHERE  username IN ('LFS_OWNER','LFS_APP','LFS_AI')
ORDER  BY username;

SELECT directory_name, directory_path
FROM   dba_directories
WHERE  directory_name = 'LFS_DATA_DIR';

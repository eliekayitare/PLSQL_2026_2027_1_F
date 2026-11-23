-- =====================================================================
--  00_setup_user_roles.sql   (run ONCE, as SYSTEM, connected to XEPDB1)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  Creates: the schema owner FOOTREF, the 4 business roles,
--           and one test user per role.
--  Object grants to the roles come later (Day 13: 90_grants.sql),
--  because the tables must exist first.
-- =====================================================================

-- 0. Check where you are (must say XEPDB1, not CDB$ROOT)
SELECT SYS_CONTEXT('USERENV', 'CON_NAME') AS container FROM dual;

-- (Optional) If your brief asks for a dedicated PDB, run as SYS in CDB$ROOT:
-- CREATE PLUGGABLE DATABASE mon_29729_ucl_referee_db
--   ADMIN USER pdb_admin IDENTIFIED BY "Admin#2026"
--   FILE_NAME_CONVERT = ('pdbseed', 'mon_29729_ucl_referee_db');
-- ALTER PLUGGABLE DATABASE mon_29729_ucl_referee_db OPEN;
-- ALTER PLUGGABLE DATABASE mon_29729_ucl_referee_db SAVE STATE;
-- then connect to that PDB and run the rest of this script there.


-- 1. Schema owner: owns every table, view, package
CREATE USER footref IDENTIFIED BY "Footref#2026"
    DEFAULT TABLESPACE users
    QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE MATERIALIZED VIEW,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE, CREATE SYNONYM,
      CREATE TYPE, CREATE JOB
TO footref;


-- 2. Business roles (who uses the system)
CREATE ROLE role_league_admin;   -- loads data, manages matches and clubs
CREATE ROLE role_ref_manager;    -- appoints referees, reads bias reports
CREATE ROLE role_club_analyst;   -- reads discipline stats, no changes
CREATE ROLE role_viewer;         -- reads summary views only


-- 3. One test user per role (used on Day 13 to prove the grants work)
CREATE USER u_league_admin IDENTIFIED BY "Admin#2026";
CREATE USER u_ref_manager  IDENTIFIED BY "RefMgr#2026";
CREATE USER u_club_analyst IDENTIFIED BY "Analyst#2026";
CREATE USER u_viewer       IDENTIFIED BY "Viewer#2026";

GRANT CREATE SESSION TO u_league_admin, u_ref_manager, u_club_analyst, u_viewer;

GRANT role_league_admin TO u_league_admin;
GRANT role_ref_manager  TO u_ref_manager;
GRANT role_club_analyst TO u_club_analyst;
GRANT role_viewer       TO u_viewer;


-- 4. Check
SELECT username, account_status, default_tablespace
FROM   dba_users
WHERE  username IN ('FOOTREF', 'U_LEAGUE_ADMIN', 'U_REF_MANAGER', 'U_CLUB_ANALYST', 'U_VIEWER')
ORDER  BY username;

SELECT role FROM dba_roles WHERE role LIKE 'ROLE\_%' ESCAPE '\' ORDER BY role;

-- =====================================================================
-- Tactical Intelligence System
-- Phase 0 / Step 0.5 : Prove what each project account CAN and CANNOT do
--
-- You type 3 passwords at the start (hidden). The script then logs in
-- 4 times:
--   1. TACTICAL_ADMIN  -> creates a temporary smoke-test table
--   2. TACTICAL_APP    -> must FAIL to create tables / read / write it
--   3. AI_READER       -> must FAIL to create, read, write or drop it
--   4. TACTICAL_ADMIN  -> removes the smoke-test table
--
-- Errors in sections 2 and 3 are EXPECTED: they are the proof.
--
-- Run from the project folder:
--     sqlplus /nolog
--     SQL> @sql\phase0\08_verify_accounts.sql
-- =====================================================================

-- Expected failures must not stop the script.
WHENEVER SQLERROR CONTINUE NONE

-- Passwords are collected first with ACCEPT ... HIDE (CONNECT inside a
-- script does not reliably prompt). VERIFY OFF keeps them out of the
-- screen and spool; UNDEFINE at the end forgets them.
SET DEFINE ON
SET VERIFY OFF
ACCEPT pw_admin CHAR PROMPT 'Password for TACTICAL_ADMIN: ' HIDE
ACCEPT pw_app   CHAR PROMPT 'Password for TACTICAL_APP: '   HIDE
ACCEPT pw_ai    CHAR PROMPT 'Password for AI_READER: '      HIDE

SET ECHO ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN container    FORMAT A30
COLUMN service      FORMAT A30
COLUMN logged_in_as FORMAT A16
COLUMN username     FORMAT A16
COLUMN privilege    FORMAT A26
COLUMN role         FORMAT A20
COLUMN note         FORMAT A45
COLUMN table_name   FORMAT A20
COLUMN tablespace_name FORMAT A15
COLUMN account_status  FORMAT A15

SPOOL phase0_step08_verify_accounts.txt

PROMPT
PROMPT ================= 1. TACTICAL_ADMIN (schema owner) =================
CONNECT tactical_admin/"&pw_admin"@DESKTOP-6K26L23:1521/tactical_intelligence_system

SELECT SYS_CONTEXT('USERENV', 'CON_NAME')     AS container,
       SYS_CONTEXT('USERENV', 'SERVICE_NAME') AS service,
       SYS_CONTEXT('USERENV', 'SESSION_USER') AS logged_in_as
FROM   dual;

SELECT username, account_status, expiry_date FROM user_users;
SELECT privilege FROM session_privs ORDER BY privilege;

PROMPT EXPECT SUCCESS: owner can create a table and write to it
CREATE TABLE tis_smoke_test (
  id   NUMBER        CONSTRAINT tis_smoke_test_pk PRIMARY KEY,
  note VARCHAR2(45)
);
INSERT INTO tis_smoke_test (id, note) VALUES (1, 'Written by TACTICAL_ADMIN');
COMMIT;
SELECT id, note FROM tis_smoke_test;
SELECT table_name, tablespace_name FROM user_tables;

PROMPT
PROMPT ================= 2. TACTICAL_APP (application) =================
CONNECT tactical_app/"&pw_app"@DESKTOP-6K26L23:1521/tactical_intelligence_system

SELECT SYS_CONTEXT('USERENV', 'CON_NAME')     AS container,
       SYS_CONTEXT('USERENV', 'SERVICE_NAME') AS service,
       SYS_CONTEXT('USERENV', 'SESSION_USER') AS logged_in_as
FROM   dual;

SELECT username, account_status, expiry_date FROM user_users;
SELECT privilege FROM session_privs ORDER BY privilege;
SELECT role FROM session_roles;

PROMPT EXPECT ORA-01031 (insufficient privileges): app cannot create tables
CREATE TABLE app_should_fail (id NUMBER);

PROMPT EXPECT ORA-00942 (does not exist): app cannot see the owner table directly
SELECT * FROM tactical_admin.tis_smoke_test;

PROMPT EXPECT ORA-00942: app cannot write to the owner table directly
INSERT INTO tactical_admin.tis_smoke_test (id, note) VALUES (2, 'app write');

PROMPT
PROMPT ================= 3. AI_READER (read-only AI) =================
CONNECT ai_reader/"&pw_ai"@DESKTOP-6K26L23:1521/tactical_intelligence_system

SELECT SYS_CONTEXT('USERENV', 'CON_NAME')     AS container,
       SYS_CONTEXT('USERENV', 'SERVICE_NAME') AS service,
       SYS_CONTEXT('USERENV', 'SESSION_USER') AS logged_in_as
FROM   dual;

SELECT username, account_status, expiry_date FROM user_users;
SELECT privilege FROM session_privs ORDER BY privilege;
SELECT role FROM session_roles;

PROMPT EXPECT ORA-01031: AI cannot create tables
CREATE TABLE ai_should_fail (id NUMBER);

PROMPT EXPECT ORA-01031: AI cannot create views
CREATE VIEW ai_should_fail_v AS SELECT 1 AS x FROM dual;

PROMPT EXPECT ORA-00942: AI cannot read the owner table (no V_AI_ grant yet)
SELECT * FROM tactical_admin.tis_smoke_test;

PROMPT EXPECT ORA-00942: AI cannot write to the owner table
UPDATE tactical_admin.tis_smoke_test SET note = 'hacked';

PROMPT EXPECT ORA-00942: AI cannot drop the owner table
DROP TABLE tactical_admin.tis_smoke_test;

PROMPT
PROMPT ================= 4. TACTICAL_ADMIN cleanup =================
CONNECT tactical_admin/"&pw_admin"@DESKTOP-6K26L23:1521/tactical_intelligence_system

PROMPT EXPECT row 1 unchanged (nobody else could modify it)
SELECT id, note FROM tis_smoke_test;

DROP TABLE tis_smoke_test PURGE;

PROMPT EXPECT no rows: schema is clean again
SELECT table_name FROM user_tables;

SPOOL OFF
SET ECHO OFF
UNDEFINE pw_admin pw_app pw_ai
DISCONNECT

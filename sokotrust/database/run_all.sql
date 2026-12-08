-- =====================================================================
-- SokoTrust | run_all.sql
-- Installs the whole database. Run as SOKOTRUST from this folder:
--   cd database
--   sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/FREEPDB1 @run_all.sql
-- (00_create_accounts.sql must have been run first as SYSTEM.)
-- =====================================================================
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200
SPOOL install.log
PROMPT ===== 1. Tables =====
@@01_tables.sql
@@02_staging_tables.sql
@@03_seed_reference_data.sql
PROMPT ===== 2. Packages =====
@@10_package_specs.sql
@@11_body_core.sql
@@12_body_seller_order_payment.sql
@@13_body_compliance.sql
@@14_body_import.sql
@@15_views.sql
@@16_body_reporting_prediction.sql
@@17_officer_api.sql
PROMPT ===== 3. Triggers =====
@@20_triggers.sql
@@21_audit_triggers.sql
PROMPT ===== 4. Jobs, grants, demo users =====
@@30_scheduler_jobs.sql
@@40_security_grants.sql
@@45_seed_demo_users.sql
PROMPT ===== 5. Compile check =====
EXEC DBMS_UTILITY.COMPILE_SCHEMA(schema => USER, compile_all => FALSE);
COLUMN object_name FORMAT A32
SELECT object_type, object_name, status FROM user_objects WHERE status <> 'VALID' ORDER BY 1, 2;
SELECT object_type, COUNT(*) objects FROM user_objects
 WHERE object_type IN ('TABLE','VIEW','PACKAGE','PACKAGE BODY','TRIGGER','SEQUENCE','INDEX')
 GROUP BY object_type ORDER BY 1;
SELECT name, type, line, position, text FROM user_errors ORDER BY name, sequence;
SPOOL OFF
PROMPT Install finished. Any rows above under "status <> VALID" or USER_ERRORS need attention.

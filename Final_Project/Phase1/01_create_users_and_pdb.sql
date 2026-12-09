-- ============================================================================
-- PROJECT: RWANDA NATIONAL HEALTH FACILITY & MEDICAL SUPPLY TRACKING SYSTEM
-- STUDENT: Carmel Niyokwizigirwa |ID: 29559
-- COURSE:  INSY 8311 - Database Development with PL/SQL
-- PHASE 1: Database Schema Users & Privileges Setup
-- ============================================================================

-- Switch to your Pluggable Database (Uncomment & adjust if using XEPDB1/ORCLPDB)
-- ALTER SESSION SET CONTAINER = XEPDB1;

-- Clean drop if re-running setup from scratch
BEGIN
    EXECUTE IMMEDIATE 'DROP USER rhf_msts_admin CASCADE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -1918 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP USER rhf_ai_readonly CASCADE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -1918 THEN RAISE; END IF;
END;
/

-- 1. Main Schema Owner & Application Admin User
CREATE USER rhf_msts_admin IDENTIFIED BY "RwandaHealth2026#"
    DEFAULT TABLESPACE users
    TEMPORARY TABLESPACE temp
    QUOTA UNLIMITED ON users;

GRANT CONNECT, RESOURCE TO rhf_msts_admin;
GRANT CREATE VIEW, CREATE PROCEDURE, CREATE TRIGGER, CREATE SEQUENCE, CREATE TYPE TO rhf_msts_admin;
GRANT CREATE ANY DIRECTORY TO rhf_msts_admin;

-- 2. Dedicated Read-Only User for "Ask Your System" AI Feature
-- (Will only be granted SELECT on specific analytical views in Phase 5)
CREATE USER rhf_ai_readonly IDENTIFIED BY "AiReadOnly2026#"
    DEFAULT TABLESPACE users
    TEMPORARY TABLESPACE temp;

GRANT CREATE SESSION TO rhf_ai_readonly;

-- Verify created accounts
SELECT username, account_status, default_tablespace, created
FROM dba_users
WHERE username IN ('RHF_MSTS_ADMIN', 'RHF_AI_READONLY');
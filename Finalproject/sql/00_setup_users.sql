-- ============================================================================
-- File: 00_setup_users.sql
-- Purpose: Create DSMS_DEV (project owner) and AI_READER (least-privilege user)
-- Run as: LECTURER, SYS, or SYSTEM connected to XEPDB1
-- ============================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON;

ALTER SESSION SET CONTAINER = XEPDB1;

-- Drop users cleanly if re-running from scratch
BEGIN
    EXECUTE IMMEDIATE 'DROP USER ai_reader CASCADE';
    DBMS_OUTPUT.PUT_LINE('Dropped existing AI_READER user.');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -1918 THEN RAISE; END IF;
END;
/

BEGIN
    EXECUTE IMMEDIATE 'DROP USER dsms_dev CASCADE';
    DBMS_OUTPUT.PUT_LINE('Dropped existing DSMS_DEV user.');
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -1918 THEN RAISE; END IF;
END;
/

-- 1. Create Main Application Owner: DSMS_DEV
CREATE USER dsms_dev IDENTIFIED BY "DsmsDev2026#"
    DEFAULT TABLESPACE users
    TEMPORARY TABLESPACE temp
    QUOTA UNLIMITED ON users;

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE TO dsms_dev;

-- 2. Create Least-Privilege AI User: AI_READER (SELECT-only on granted views later)
CREATE USER ai_reader IDENTIFIED BY "AiReader2026#"
    DEFAULT TABLESPACE users
    TEMPORARY TABLESPACE temp
    QUOTA 0 ON users;

GRANT CREATE SESSION TO ai_reader;

-- Verify both users exist
SELECT username, account_status, default_tablespace
FROM dba_users
WHERE username IN ('DSMS_DEV', 'AI_READER')
ORDER BY username;

SELECT table_name, num_rows
FROM user_tables
ORDER BY table_name;

SELECT COUNT(*) AS dvsa_rows,
       ROUND(SUM(tests_passed) / NULLIF(SUM(tests_conducted), 0) * 100, 2) AS overall_pass_pct
FROM hist_gov_driving_tests;
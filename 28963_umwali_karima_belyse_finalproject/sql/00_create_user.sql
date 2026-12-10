-- ============================================================================
-- WaterLossGuard - optional schema bootstrap
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
--
-- Run this ONCE as SYSTEM/SYS if the WATERLOSS_GUARD schema does not exist.
-- It is NOT part of sql/run_all.sql (that script runs inside the schema).
-- ============================================================================

SET SERVEROUTPUT ON

DECLARE
    v_count NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_count
      FROM dba_users
     WHERE username = 'WATERLOSS_GUARD';

    IF v_count = 0 THEN
        EXECUTE IMMEDIATE 'CREATE USER WATERLOSS_GUARD IDENTIFIED BY "WaterGuard#2026"';
        DBMS_OUTPUT.PUT_LINE('Created user WATERLOSS_GUARD.');
    ELSE
        DBMS_OUTPUT.PUT_LINE('User WATERLOSS_GUARD already exists.');
    END IF;
END;
/

GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE PROCEDURE,
      CREATE TRIGGER, CREATE SEQUENCE, CREATE TYPE, CREATE JOB
   TO WATERLOSS_GUARD;

ALTER USER WATERLOSS_GUARD QUOTA UNLIMITED ON USERS;

PROMPT Schema ready. Connect as WATERLOSS_GUARD and run @sql/run_all.sql

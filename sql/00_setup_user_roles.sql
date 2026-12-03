-- ============================================================================
-- Script:  00_setup_user_roles.sql
-- Project: Flight Delay Monitoring System (INSY 8311)
-- Author:  Iribagiza Benitha Laura (ID: 29594)
-- Purpose: Create the dedicated project schema FLIGHT_DELAY_SYS and grant
--          privileges required for tables, views, triggers, and PL/SQL packages.
-- Run as:  SYS AS SYSDBA (or SYSTEM) in Oracle XE
-- ============================================================================

-- Switch to Pluggable Database (XEPDB1) in Oracle XE
ALTER SESSION SET CONTAINER = XEPDB1;

-- Safely drop the user if re-running from zero
BEGIN
    EXECUTE IMMEDIATE 'DROP USER flight_delay_sys CASCADE';
EXCEPTION
    WHEN OTHERS THEN
        IF SQLCODE != -1918 THEN -- ORA-01918: user does not exist
            RAISE;
        END IF;
END;
/

-- Create project schema
CREATE USER flight_delay_sys IDENTIFIED BY "FlightSys2026#"
    DEFAULT TABLESPACE users
    TEMPORARY TABLESPACE temp
    QUOTA UNLIMITED ON users;

-- Grant developer privileges
GRANT CONNECT, RESOURCE TO flight_delay_sys;
GRANT CREATE SESSION TO flight_delay_sys;
GRANT CREATE TABLE TO flight_delay_sys;
GRANT CREATE VIEW TO flight_delay_sys;
GRANT CREATE SEQUENCE TO flight_delay_sys;
GRANT CREATE PROCEDURE TO flight_delay_sys;
GRANT CREATE TRIGGER TO flight_delay_sys;
GRANT CREATE TYPE TO flight_delay_sys;
GRANT SELECT_CATALOG_ROLE TO flight_delay_sys;

COMMIT;

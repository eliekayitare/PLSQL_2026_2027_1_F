-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/00_drop_all.sql
-- Purpose: Remove every object owned by the project schema so the project can
--          be rebuilt from scratch.  Run this only on your own schema.
-- ============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

BEGIN
    -- Views first (they depend on the tables)
    FOR v IN (SELECT view_name FROM user_views WHERE view_name LIKE 'VW\_%' ESCAPE '\') LOOP
        EXECUTE IMMEDIATE 'DROP VIEW ' || v.view_name;
    END LOOP;

    -- Packages
    FOR p IN (SELECT object_name, object_type
                FROM user_objects
               WHERE object_type = 'PACKAGE'
                 AND object_name IN ('WLG_CORE_PKG','WLG_ETL_PKG','WLG_FORECAST_PKG','WLG_APP_PKG')) LOOP
        EXECUTE IMMEDIATE 'DROP PACKAGE ' || p.object_name;
    END LOOP;

    -- Standalone procedures/functions
    FOR p IN (SELECT object_name, object_type
                FROM user_objects
               WHERE object_type IN ('PROCEDURE','FUNCTION')) LOOP
        EXECUTE IMMEDIATE 'DROP ' || p.object_type || ' ' || p.object_name;
    END LOOP;

    -- Tables (CASCADE CONSTRAINTS also drops their triggers and FKs)
    FOR t IN (SELECT table_name FROM user_tables) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('WaterLossGuard objects dropped.');
END;
/

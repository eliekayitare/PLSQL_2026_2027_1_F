-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/09_run_etl.sql
-- Purpose: Admin entry point for the PL/SQL cleaning/loading batch.
--          The raw CSV rows must already be in STG_AGUAH_RAW (run
--          scripts/load_staging.py first).
-- ============================================================================

SET DEFINE ON
SET VERIFY OFF
SET SERVEROUTPUT ON SIZE UNLIMITED

DEFINE batch_id = BATCH_AGUAH_3000

DECLARE
    v_admin NUMBER;
BEGIN
    SELECT user_id INTO v_admin
      FROM sys_users
     WHERE username = 'belyse.admin';

    wlg_app_pkg.run_etl(v_admin, '&batch_id');
END;
/

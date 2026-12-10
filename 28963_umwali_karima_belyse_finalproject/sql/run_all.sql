-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/run_all.sql
-- Purpose: One-command rebuild from an empty WATERLOSS_GUARD schema.
--
-- IMPORTANT: run this from the project root so HOST can find scripts/:
--   cd 28963_umwali_karima_belyse_finalproject
--   sqlplus WATERLOSS_GUARD/WaterGuard#2026@localhost:1521/XEPDB1 @sql/run_all.sql
--
-- It drops and recreates every project object, loads a 3,000-meter sample
-- from AguaH.csv into staging, runs the PL/SQL ETL, the two forecasts and
-- the full Option B demo.  Demo output is also written to docs/demo_output.txt.
-- ============================================================================

SET DEFINE OFF
SET VERIFY OFF
SET ECHO OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
WHENEVER SQLERROR EXIT SQL.SQLCODE

PROMPT Dropping old WaterLossGuard objects...
@@00_drop_all.sql

PROMPT Creating schema...
@@01_schema.sql

PROMPT Seeding roles, users, parameters and periods...
@@02_seed.sql

PROMPT Creating read-only analytical views...
@@03_views.sql

PROMPT Creating shared security/business-rule package...
@@04_core_pkg.sql

PROMPT Creating ETL package...
@@05_etl_pkg.sql

PROMPT Creating automatic-action and audit triggers...
@@06_triggers.sql

PROMPT Creating two-model forecasting package...
@@07_forecast_pkg.sql

PROMPT Creating Option B interface package...
@@08_app_pkg.sql

PROMPT Loading the real AguaH CSV into STG_AGUAH_RAW (3,000 meters)...
HOST python scripts/load_staging.py --meters 3000 --batch BATCH_AGUAH_3000 --replace

SPOOL docs/demo_output.txt REPLACE
@@09_run_etl.sql
@@10_demo.sql
@@11_verify.sql
SPOOL OFF

PROMPT
PROMPT ==================================================================
PROMPT BUILD COMPLETE
PROMPT Demo output saved to docs/demo_output.txt
PROMPT Now run: python scripts/charts.py
PROMPT ==================================================================

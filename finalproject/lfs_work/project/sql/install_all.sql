/* =====================================================================
   File    : install_all.sql             Run as: LFS_OWNER  (F5, ~12 minutes)
   Purpose : Builds the WHOLE system from zero, in the right order:
             tables -> reference data -> loader -> packages -> triggers ->
             load + clean the 9 survey files -> answer views -> forecast -> checks.
             (00_setup_users.sql must have been run once as SYSTEM.)
   WARNING : 01_tables.sql DROPS every table first: all data is rebuilt
             from the CSV files in C:\lfs_data.
   Output  : the STEP 6 CHECK PANEL at the end must say ALL CHECKS PASSED.
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED

-- 1. structure and reference data
@@01_tables.sql
@@02_reference_data.sql

-- 2. raw files and loader
@@04_external_tables.sql
@@05_staging_pkg.sql

-- 3. code: helpers + trigger 1, cleaning, security, business rules, triggers 2-6
@@07_util_pkg.sql
@@08_clean_pkg.sql
@@11_security_pkg.sql
@@12_business_pkgs.sql
@@14_triggers.sql

-- 4. load the data: CSV -> staging -> clean   (the long part)
@@06_run_staging.sql
@@09_run_cleaning.sql

-- 5. answers and the prediction (Q6)
@@16_analysis_views.sql
@@17_answers.sql
@@19_forecast_pkg.sql
EXEC forecast_pkg.run_forecast('analyst1')
@@21_ai_views.sql
@@22_web_pkg.sql

-- 6. one panel that checks everything
@@18_check_step6.sql

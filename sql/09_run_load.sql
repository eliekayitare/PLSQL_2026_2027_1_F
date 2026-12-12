-- =====================================================================
-- ARMS - step 9: move the dataset from the STG_ staging tables into ARMS
-- Run after dataset\load_staging.ps1 has filled the staging tables.
-- pkg_load.run_load uses BULK COLLECT + FORALL SAVE EXCEPTIONS; every bad
-- row goes to LOAD_REJECTS with its reason, and the run is logged in LOAD_RUNS.
-- User 1 = admin.eric (only an administrator may load data).
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED
EXEC pkg_load.run_load(p_user_id => 1);

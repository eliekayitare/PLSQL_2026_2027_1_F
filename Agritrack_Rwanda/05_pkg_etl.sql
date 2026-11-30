/* =====================================================================
   AgriTrack Rwanda - 05_pkg_etl.sql
   Package PKG_ETL: the SHARED part of the loading (ETL) process.
   It holds the helpers every load procedure uses, and a reset.
   The loads themselves are separate procedures, one file each:
     06_load_members.sql    -> LOAD_MEMBERS    (HOUSEHOLD, HH_MEMBER)
     07_load_livestock.sql  -> LOAD_LIVESTOCK  (LIVESTOCK)
     08_load_milk.sql       -> LOAD_MILK       (MILK_PRODUCTION)
     09_load_sas.sql        -> LOAD_SAS        (SEGMENT ... HARVEST_USE)
   Run as: AGRITRACK on XEPDB1  (F5) - before files 06 to 09
   ===================================================================== */

CREATE OR REPLACE PACKAGE pkg_etl AS

  c_batch CONSTANT PLS_INTEGER := 1000;          -- rows per BULK COLLECT

  e_bulk_errors EXCEPTION;                       -- raised by FORALL ... SAVE EXCEPTIONS
  PRAGMA EXCEPTION_INIT (e_bulk_errors, -24381);

  -- Text -> number; NULL when the text is not a number (never fails)
  FUNCTION  to_num   (p_text IN VARCHAR2) RETURN NUMBER;

  -- TRUE when the number has no decimal part (312328.0 -> TRUE)
  FUNCTION  is_whole (p_num IN NUMBER) RETURN BOOLEAN;

  -- Load report: start a run (returns run_id) and finish it with the counts
  FUNCTION  start_run  (p_file IN VARCHAR2, p_user_id IN NUMBER) RETURN NUMBER;
  PROCEDURE finish_run (p_run_id IN NUMBER, p_read IN NUMBER,
                        p_loaded IN NUMBER, p_rejected IN NUMBER);

  -- Keep a bad row with its reason and original values
  PROCEDURE add_reject (p_run_id IN NUMBER, p_source_row IN VARCHAR2,
                        p_code IN VARCHAR2, p_reason IN VARCHAR2, p_raw IN VARCHAR2);

  -- Raise an alert for a supervisor (row loaded, but suspicious)
  PROCEDURE add_alert  (p_table IN VARCHAR2, p_key IN VARCHAR2,
                        p_rule IN VARCHAR2, p_message IN VARCHAR2);

  -- Delete all loaded survey data and the load logs, so the loads can
  -- be run again. Reference data (districts, crops, users...) is kept.
  PROCEDURE reset_loaded_data;

END pkg_etl;
/

CREATE OR REPLACE PACKAGE BODY pkg_etl AS

  FUNCTION to_num (p_text IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    IF TRIM(p_text) IS NULL THEN
      RETURN NULL;
    END IF;
    RETURN TO_NUMBER(TRIM(p_text), 'FM9999999999999.999999');
  EXCEPTION
    WHEN VALUE_ERROR OR INVALID_NUMBER THEN
      RETURN NULL;
  END to_num;

  FUNCTION is_whole (p_num IN NUMBER) RETURN BOOLEAN IS
  BEGIN
    RETURN p_num IS NOT NULL AND p_num = TRUNC(p_num);
  END is_whole;

  FUNCTION start_run (p_file IN VARCHAR2, p_user_id IN NUMBER) RETURN NUMBER IS
    v_run_id etl_run.run_id%TYPE;
  BEGIN
    INSERT INTO etl_run (source_file, started_by)
    VALUES (p_file, p_user_id)
    RETURNING run_id INTO v_run_id;
    RETURN v_run_id;
  END start_run;

  PROCEDURE finish_run (p_run_id IN NUMBER, p_read IN NUMBER,
                        p_loaded IN NUMBER, p_rejected IN NUMBER) IS
  BEGIN
    UPDATE etl_run
    SET    finished_at   = SYSTIMESTAMP,
           rows_read     = p_read,
           rows_loaded   = p_loaded,
           rows_rejected = p_rejected
    WHERE  run_id = p_run_id;
  END finish_run;

  PROCEDURE add_reject (p_run_id IN NUMBER, p_source_row IN VARCHAR2,
                        p_code IN VARCHAR2, p_reason IN VARCHAR2, p_raw IN VARCHAR2) IS
  BEGIN
    INSERT INTO etl_reject (run_id, source_row, reason_code, reason_text, raw_row)
    VALUES (p_run_id, SUBSTR(p_source_row, 1, 100), p_code,
            SUBSTR(p_reason, 1, 400), SUBSTR(NVL(p_raw, '-'), 1, 4000));
  END add_reject;

  PROCEDURE add_alert (p_table IN VARCHAR2, p_key IN VARCHAR2,
                       p_rule IN VARCHAR2, p_message IN VARCHAR2) IS
  BEGIN
    INSERT INTO data_alert (table_name, record_key, rule_code, message)
    VALUES (p_table, p_key, p_rule, SUBSTR(p_message, 1, 400));
  END add_alert;

  PROCEDURE reset_loaded_data IS
  BEGIN
    DELETE FROM harvest_use;
    DELETE FROM harvest;
    DELETE FROM farm_plot;
    DELETE FROM farmer;
    DELETE FROM segment;
    DELETE FROM milk_production;
    DELETE FROM livestock;
    DELETE FROM hh_member;
    DELETE FROM household;
    DELETE FROM data_alert;
    DELETE FROM etl_reject;
    DELETE FROM etl_run;
    COMMIT;
    DBMS_OUTPUT.PUT_LINE('Loaded data cleared. Reference data kept.');
  END reset_loaded_data;

END pkg_etl;
/

SHOW ERRORS PACKAGE BODY pkg_etl
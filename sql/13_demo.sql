-- 13_demo.sql
-- End-to-end demo for SQL Developer / SQL*Plus.
-- Student: Mpole Qketzia (29027)
--
-- Run after @sql/00_master_install.sql and after copying data/hh_selected.csv to
-- the Oracle directory used in sql/03_staging_external.sql (default C:\mics_data).
-- The script is re-runnable: if households are already loaded it reports the
-- existing batch instead of loading duplicates.

SET SERVEROUTPUT ON SIZE UNLIMITED;
SET DEFINE OFF;

BEGIN pkg_interface.show_banner; END;
/

-- ---------------------------------------------------------------- 1. admin view
BEGIN pkg_interface.view_alerts('qmpole'); END;
/

-- ---------------------------------------------------------------- 2. data officer
DECLARE
  v_batch   NUMBER;
  v_existing NUMBER;
BEGIN
  SELECT COUNT(*) INTO v_existing FROM households;
  IF v_existing = 0 THEN
    pkg_interface.officer_load_staging('dofficier', v_batch);
    pkg_interface.officer_clean_load('dofficier', v_batch);
    pkg_interface.officer_load_report('dofficier', v_batch);
  ELSE
    DBMS_OUTPUT.PUT_LINE('Households already loaded ('||v_existing||'). Skipping reload to avoid duplicates.');
    FOR r IN (SELECT batch_id,total_rows,loaded_rows,rejected_rows,status
              FROM load_log ORDER BY batch_id DESC FETCH FIRST 1 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE('Latest batch '||r.batch_id||': total='||r.total_rows||
        ' loaded='||r.loaded_rows||' rejected='||r.rejected_rows||' status='||r.status);
    END LOOP;
  END IF;
END;
/

-- ---------------------------------------------------------------- 3. planner Q1-Q5
BEGIN pkg_interface.planner_compute_scores('planner1', 2021); END;
/
BEGIN pkg_interface.planner_region_ranking('planner1', 2021); END;
/
BEGIN pkg_interface.planner_equity_gaps('planner1'); END;
/
BEGIN pkg_interface.planner_threshold_report('planner1'); END;
/

-- ---------------------------------------------------------------- 4. prediction
BEGIN pkg_interface.planner_predictions('planner1', 2021); END;
/

-- ---------------------------------------------------------------- 5. automatic actions
-- Trigger 1: alert when a household score crosses DOWN below 40%.
DECLARE
  v_hh     NUMBER;
  v_old    NUMBER;
  v_alerts NUMBER;
BEGIN
  SELECT household_id, service_access_score
    INTO v_hh, v_old
    FROM (SELECT household_id, service_access_score
            FROM equity_scores
           WHERE period_id = 2021 AND score_status = 'COMPUTED' AND service_access_score >= 40
           ORDER BY household_id)
   WHERE ROWNUM = 1;
  UPDATE equity_scores SET service_access_score = 39
   WHERE household_id = v_hh AND period_id = 2021;
  SELECT COUNT(*) INTO v_alerts
    FROM alerts
   WHERE alert_type = 'LOW_HH_SCORE' AND scope_id = TO_CHAR(v_hh);
  DBMS_OUTPUT.PUT_LINE('Trigger 1 (score alert): household '||v_hh||' '||v_old||
    '% -> 39%; LOW_HH_SCORE alerts now = '||v_alerts);
  ROLLBACK;  -- keep the demo data unchanged
END;
/

-- Trigger 2: inserting a rejected row automatically increments LOAD_LOG.rejected_rows.
DECLARE
  v_batch  NUMBER;
  v_before NUMBER;
  v_after  NUMBER;
BEGIN
  SELECT MAX(batch_id) INTO v_batch FROM load_log;
  SELECT rejected_rows INTO v_before FROM load_log WHERE batch_id = v_batch;
  INSERT INTO rejected_rows(reject_id,batch_id,raw_line_no,raw_data,reject_reason,rejected_at)
  VALUES (seq_reject.NEXTVAL,v_batch,999999,'demo row',
          'Demo row: proves automatic rejected-count sync',SYSDATE);
  SELECT rejected_rows INTO v_after FROM load_log WHERE batch_id = v_batch;
  DBMS_OUTPUT.PUT_LINE('Trigger 2 (reject sync): load_log.rejected_rows '||v_before||' -> '||v_after);
  ROLLBACK;
END;
/

-- Trigger 3: block an invalid user status / protect the last active ADMIN.
DECLARE
  v_msg VARCHAR2(4000);
BEGIN
  BEGIN
    UPDATE app_users SET status = 'BROKEN' WHERE username = 'qmpole';
  EXCEPTION WHEN OTHERS THEN
    v_msg := SQLERRM;
  END;
  DBMS_OUTPUT.PUT_LINE('Trigger 3 (user status guard): '||v_msg);
  ROLLBACK;
END;
/

-- Trigger 4: validate household references before insert/update.
DECLARE
  v_hh  NUMBER;
  v_msg VARCHAR2(4000);
BEGIN
  SELECT MIN(household_id) INTO v_hh FROM households;
  BEGIN
    UPDATE households SET state_id = 99 WHERE household_id = v_hh;
  EXCEPTION WHEN OTHERS THEN
    v_msg := SQLERRM;
  END;
  DBMS_OUTPUT.PUT_LINE('Trigger 4 (household reference guard): '||v_msg);
  ROLLBACK;
END;
/

-- ---------------------------------------------------------------- 6. alerts + audit
BEGIN pkg_interface.view_alerts('planner1'); END;
/
BEGIN pkg_interface.view_audit('qmpole', 20); END;
/

-- ---------------------------------------------------------------- 7. negative security tests
-- A PLANNER must not be allowed to run a DATA_OFFICER action.
DECLARE
  v_batch NUMBER;
  v_msg   VARCHAR2(4000);
BEGIN
  BEGIN
    pkg_interface.officer_load_staging('planner1', v_batch);
  EXCEPTION WHEN OTHERS THEN
    v_msg := SQLERRM;
  END;
  DBMS_OUTPUT.PUT_LINE('Role check: PLANNER blocked from data load -> '||v_msg);
END;
/

-- An INACTIVE account must not be able to perform any action.
DECLARE
  v_msg VARCHAR2(4000);
BEGIN
  BEGIN
    pkg_interface.planner_region_ranking('inactive_user', 2021);
  EXCEPTION WHEN OTHERS THEN
    v_msg := SQLERRM;
  END;
  DBMS_OUTPUT.PUT_LINE('Inactive-account check -> '||v_msg);
END;
/

PROMPT Demo complete.

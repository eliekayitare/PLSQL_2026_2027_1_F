-- =====================================================================
-- tests/05_trigger_tests.sql
-- Demo steps 8 and 9: show the triggers working and show the history.
-- Run as NHTSA_PROJ after 05_triggers.sql (and 05b_backfill_totals.sql if
-- the complaints were loaded before the triggers existed).
-- Tests 1-4 end with ROLLBACK, so they leave no test rows behind.
-- =====================================================================
SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
  v_model        NUMBER;
  v_tot_before   NUMBER;
  v_tot_after    NUMBER;
  v_sev          VARCHAR2(10);
  v_watch        NUMBER;
  v_period       NUMBER;
  v_mx           DATE;
BEGIN
  SELECT model_id INTO v_model FROM complaints FETCH FIRST 1 ROW ONLY;
  SELECT NVL(MAX(total_complaints), 0) INTO v_tot_before FROM model_totals WHERE model_id = v_model;

  -- TEST 1: severity is filled in automatically (T1), totals go up by one (T3)
  INSERT INTO complaints (cmplid, odino, model_id, model_year, crash_flag, fire_flag,
                          injured, deaths, received_date, state_code, description)
  VALUES (900000001, 900000001, v_model, 2020, 'N', 'Y', 0, 0, TRUNC(SYSDATE), 'TX',
          'TEST: fire complaint');
  SELECT severity_class INTO v_sev FROM complaints WHERE cmplid = 900000001;
  SELECT total_complaints INTO v_tot_after FROM model_totals WHERE model_id = v_model;
  DBMS_OUTPUT.PUT_LINE('TEST 1 severity_class = ' || v_sev || ' (expected CRITICAL)');
  DBMS_OUTPUT.PUT_LINE('TEST 3 model_totals ' || v_tot_before || ' -> ' || v_tot_after
                       || ' (expected +1)');

  -- TEST 2: the guard blocks a complaint dated in the future (T2, rule R2)
  BEGIN
    INSERT INTO complaints (cmplid, odino, model_id, model_year, received_date)
    VALUES (900000002, 900000002, v_model, 2020, TRUNC(SYSDATE) + 10);
    DBMS_OUTPUT.PUT_LINE('TEST 2 NOT BLOCKED (something is wrong)');
  EXCEPTION
    WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('TEST 2 BLOCKED: ' || SQLERRM);
  END;
  ROLLBACK;

  -- TEST 4: an alert is raised when the Watch threshold is reached (T4, rule R4).
  -- Find a model that sits exactly one complaint below the Watch threshold in its
  -- latest period and has no open alert, then add the one missing complaint.
  SELECT watch_count, period_days INTO v_watch, v_period
  FROM   thresholds WHERE model_id IS NULL FETCH FIRST 1 ROW ONLY;

  BEGIN
    SELECT q.model_id, q.mx INTO v_model, v_mx
    FROM (
      SELECT c.model_id, m.mx, COUNT(*) AS cnt
      FROM   complaints c
      JOIN  (SELECT model_id, MAX(received_date) AS mx
             FROM complaints GROUP BY model_id) m ON m.model_id = c.model_id
      WHERE  c.received_date >= m.mx - v_period
      GROUP  BY c.model_id, m.mx
    ) q
    WHERE q.cnt = v_watch - 1
    AND   NOT EXISTS (SELECT 1 FROM alerts a
                      WHERE a.model_id = q.model_id AND a.status IN ('NEW', 'ACKNOWLEDGED'))
    FETCH FIRST 1 ROW ONLY;

    INSERT INTO complaints (cmplid, odino, model_id, model_year, received_date, description)
    VALUES (900000003, 900000003, v_model, 2020, v_mx, 'TEST: complaint that reaches the threshold');

    FOR a IN (SELECT alert_id, severity, status, complaint_count FROM alerts
              WHERE model_id = v_model AND status = 'NEW') LOOP
      DBMS_OUTPUT.PUT_LINE('TEST 4 ALERT RAISED: id ' || a.alert_id || ', severity '
                           || a.severity || ', status ' || a.status
                           || ', complaints in period ' || a.complaint_count);
    END LOOP;
    ROLLBACK;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('TEST 4 skipped: no model found exactly one complaint below the Watch threshold ('
                           || v_watch || '). Try after changing the threshold.');
  END;
END;
/

-- TEST 5 (step 9, rule R6): change the default threshold as the analyst, then put it back.
-- Both changes are saved in the history. (These two calls are committed.)
DECLARE
  v_analyst NUMBER;
  v_thr_id  NUMBER;
BEGIN
  SELECT user_id INTO v_analyst FROM users WHERE username = 'analyst_bob';
  nhtsa_rules_pkg.set_threshold(v_analyst, NULL, 30, 12, 30, 55, v_thr_id);
  nhtsa_rules_pkg.set_threshold(v_analyst, NULL, 30, 10, 25, 50, v_thr_id);
END;
/

-- The history: who, what, when
SELECT h.history_id, h.table_name, h.action, h.old_value, h.new_value,
       u.username AS changed_by, h.changed_at
FROM   audit_history h
LEFT   JOIN users u ON u.user_id = h.changed_by_user_id
ORDER  BY h.history_id DESC
FETCH FIRST 10 ROWS ONLY;

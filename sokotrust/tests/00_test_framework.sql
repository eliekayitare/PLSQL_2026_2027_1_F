-- =====================================================================
-- SokoTrust | tests/00_test_framework.sql   (run as SOKOTRUST)
-- TEST_PKG       records every test with its expected and ACTUAL result
--                into TEST_RESULTS. A test is PASS only if the observed
--                behaviour matches; nothing is pre-filled.
-- TEST_SUPPORT_PKG simulates the passing of time (back-dating) using the
--                MAINTENANCE mode. It is owned by SOKOTRUST, never granted
--                to the application, and every use is audited.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

CREATE OR REPLACE PACKAGE test_pkg AS
  g_run NUMBER;
  PROCEDURE start_run;
  PROCEDURE setv(p_key IN VARCHAR2, p_val IN NUMBER);
  FUNCTION  getv(p_key IN VARCHAR2) RETURN NUMBER;
  FUNCTION  sfx RETURN VARCHAR2;                 -- unique suffix per run
  -- PASS when the block runs without error (optional probe query shows the effect)
  PROCEDURE expect_ok(p_id IN VARCHAR2, p_area IN VARCHAR2, p_desc IN VARCHAR2, p_expected IN VARCHAR2,
                      p_block IN VARCHAR2, p_probe IN VARCHAR2 DEFAULT NULL);
  -- PASS when the block fails with exactly p_code (e.g. -20010, -1, -2290)
  PROCEDURE expect_error(p_id IN VARCHAR2, p_area IN VARCHAR2, p_desc IN VARCHAR2, p_expected IN VARCHAR2,
                         p_block IN VARCHAR2, p_code IN NUMBER);
  -- PASS when the query returns exactly p_value
  PROCEDURE expect_value(p_id IN VARCHAR2, p_area IN VARCHAR2, p_desc IN VARCHAR2, p_query IN VARCHAR2,
                         p_value IN VARCHAR2);
  PROCEDURE summary;
END test_pkg;
/

CREATE OR REPLACE PACKAGE BODY test_pkg AS
  TYPE t_vars IS TABLE OF NUMBER INDEX BY VARCHAR2(60);
  g_vars t_vars;

  -- Seed accounts from the demo data: looked up on demand, so they work even
  -- when a single section is run without the start block.
  c_seed CONSTANT VARCHAR2(200) :=
    ',ADMIN,RDB_OFFICER,COMPLIANCE,RICA_INSPECTOR,CONSUMER1,CONSUMER2,KIGALI_CRAFTS,NYAMIRAMBO_MART,';

  PROCEDURE record(p_id VARCHAR2, p_area VARCHAR2, p_desc VARCHAR2, p_expected VARCHAR2,
                   p_actual VARCHAR2, p_status VARCHAR2) IS
    PRAGMA AUTONOMOUS_TRANSACTION;
  BEGIN
    IF g_run IS NULL THEN start_run; END IF;   -- a block was run on its own, without the start block
    INSERT INTO test_results (test_run_id, test_id, test_area, description, expected_result, actual_result, status)
    VALUES (g_run, p_id, p_area, SUBSTR(p_desc, 1, 400), SUBSTR(p_expected, 1, 400), SUBSTR(p_actual, 1, 1000), p_status);
    COMMIT;
    DBMS_OUTPUT.PUT_LINE(RPAD(p_id, 8) || ' ' || p_status || '  ' || SUBSTR(p_desc, 1, 70));
    IF p_status = 'FAIL' THEN
      DBMS_OUTPUT.PUT_LINE('         expected: ' || SUBSTR(p_expected, 1, 150));
      DBMS_OUTPUT.PUT_LINE('         actual  : ' || SUBSTR(p_actual, 1, 300));
    END IF;
  END record;

  PROCEDURE start_run IS
  BEGIN
    SELECT NVL(MAX(test_run_id), 0) + 1 INTO g_run FROM test_results;
    g_vars.DELETE;
    DBMS_OUTPUT.PUT_LINE('=== SokoTrust test run ' || g_run || ' at ' || TO_CHAR(SYSTIMESTAMP, 'YYYY-MM-DD HH24:MI:SS') || ' ===');
  END start_run;

  PROCEDURE setv(p_key IN VARCHAR2, p_val IN NUMBER) IS BEGIN g_vars(UPPER(p_key)) := p_val; END setv;

  FUNCTION getv(p_key IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    IF g_vars.EXISTS(UPPER(p_key)) THEN RETURN g_vars(UPPER(p_key)); END IF;
    IF INSTR(c_seed, ',' || UPPER(p_key) || ',') > 0 THEN
      BEGIN
        SELECT user_id INTO g_vars(UPPER(p_key)) FROM users WHERE UPPER(username) = UPPER(p_key);
        RETURN g_vars(UPPER(p_key));
      EXCEPTION WHEN NO_DATA_FOUND THEN NULL;
      END;
    END IF;
    RAISE_APPLICATION_ERROR(-20004, 'Test variable ' || p_key || ' was not set by an earlier test. '
      || 'The tests form one scenario (SET01 creates the test seller, later sections build on it): '
      || 'run tests/10_run_all_tests.sql from the top, not one section on its own.');
  END getv;

  FUNCTION sfx RETURN VARCHAR2 IS BEGIN IF g_run IS NULL THEN start_run; END IF; RETURN LPAD(g_run, 3, '0'); END sfx;

  FUNCTION probe(p_query IN VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(4000);
  BEGIN
    IF p_query IS NULL THEN RETURN NULL; END IF;
    EXECUTE IMMEDIATE p_query INTO v;
    RETURN v;
  EXCEPTION
    WHEN OTHERS THEN RETURN 'probe error: ' || SQLERRM;
  END probe;

  PROCEDURE expect_ok(p_id IN VARCHAR2, p_area IN VARCHAR2, p_desc IN VARCHAR2, p_expected IN VARCHAR2,
                      p_block IN VARCHAR2, p_probe IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    ctx_pkg.clear_app_user;     -- every test starts without an application user
    EXECUTE IMMEDIATE 'BEGIN ' || p_block || ' END;';
    record(p_id, p_area, p_desc, p_expected, 'Succeeded' || NVL2(p_probe, ': ' || probe(p_probe), ''), 'PASS');
  EXCEPTION
    WHEN OTHERS THEN
      record(p_id, p_area, p_desc, p_expected, 'Unexpected error: ' || SQLERRM, 'FAIL');
  END expect_ok;

  PROCEDURE expect_error(p_id IN VARCHAR2, p_area IN VARCHAR2, p_desc IN VARCHAR2, p_expected IN VARCHAR2,
                         p_block IN VARCHAR2, p_code IN NUMBER) IS
  BEGIN
    ctx_pkg.clear_app_user;
    EXECUTE IMMEDIATE 'BEGIN ' || p_block || ' END;';
    record(p_id, p_area, p_desc, p_expected, 'No error was raised - the operation was accepted', 'FAIL');
  EXCEPTION
    WHEN OTHERS THEN
      record(p_id, p_area, p_desc, p_expected, SQLERRM,
             CASE WHEN SQLCODE = p_code THEN 'PASS' ELSE 'FAIL' END);
  END expect_error;

  PROCEDURE expect_value(p_id IN VARCHAR2, p_area IN VARCHAR2, p_desc IN VARCHAR2, p_query IN VARCHAR2,
                         p_value IN VARCHAR2) IS
    v VARCHAR2(4000);
  BEGIN
    EXECUTE IMMEDIATE p_query INTO v;
    record(p_id, p_area, p_desc, 'Value = ' || p_value, 'Value = ' || NVL(v, '(null)'),
           CASE WHEN NVL(v, '~') = NVL(p_value, '~') THEN 'PASS' ELSE 'FAIL' END);
  EXCEPTION
    WHEN OTHERS THEN
      record(p_id, p_area, p_desc, 'Value = ' || p_value, 'Query error: ' || SQLERRM, 'FAIL');
  END expect_value;

  PROCEDURE summary IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Summary for run ' || g_run || ' ===');
    FOR r IN (SELECT test_area, COUNT(*) total, SUM(CASE WHEN status = 'PASS' THEN 1 ELSE 0 END) passed
                FROM test_results WHERE test_run_id = g_run GROUP BY test_area ORDER BY MIN(executed_at)) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.test_area, 28) || LPAD(r.passed, 4) || ' / ' || r.total);
    END LOOP;
    FOR r IN (SELECT COUNT(*) total, SUM(CASE WHEN status = 'PASS' THEN 1 ELSE 0 END) passed
                FROM test_results WHERE test_run_id = g_run) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL', 28) || LPAD(r.passed, 4) || ' / ' || r.total);
    END LOOP;
  END summary;
END test_pkg;
/

CREATE OR REPLACE PACKAGE test_support_pkg AS
  PROCEDURE backdate_complaint(p_complaint_id IN NUMBER, p_days IN NUMBER);
  PROCEDURE make_order_overdue(p_order_id IN NUMBER, p_days_late IN NUMBER);
  PROCEDURE expire_licence_now(p_licence_id IN NUMBER);
  FUNCTION  delivered_order(p_consumer IN NUMBER, p_seller_user IN NUMBER, p_product IN NUMBER) RETURN NUMBER;
END test_support_pkg;
/

CREATE OR REPLACE PACKAGE BODY test_support_pkg AS
  PROCEDURE in_maintenance(p_sql IN VARCHAR2, p_what IN VARCHAR2) IS
  BEGIN
    ctx_pkg.set_mode('MAINTENANCE');
    EXECUTE IMMEDIATE p_sql;
    ctx_pkg.set_mode('NORMAL');
    util_pkg.audit('TEST_TIME_TRAVEL', 'TEST_SUPPORT', NULL, NULL, p_what, 'Test suite simulated elapsed time');
  EXCEPTION
    WHEN OTHERS THEN
      ctx_pkg.set_mode('NORMAL');
      RAISE;
  END in_maintenance;

  PROCEDURE backdate_complaint(p_complaint_id IN NUMBER, p_days IN NUMBER) IS
  BEGIN
    in_maintenance('UPDATE complaints SET filed_at = filed_at - ' || TO_CHAR(p_days, 'TM9', 'NLS_NUMERIC_CHARACTERS=''.,''')
                   || ' WHERE complaint_id = ' || p_complaint_id,
                   'Complaint ' || p_complaint_id || ' filed ' || p_days || ' days earlier');
  END backdate_complaint;

  PROCEDURE make_order_overdue(p_order_id IN NUMBER, p_days_late IN NUMBER) IS
  BEGIN
    in_maintenance('UPDATE orders SET purchase_ts = purchase_ts - ' || (p_days_late + 5)
                   || ', estimated_delivery_date = TRUNC(SYSDATE) - ' || p_days_late
                   || ' WHERE order_id = ' || p_order_id,
                   'Order ' || p_order_id || ' promised ' || p_days_late || ' days ago');
  END make_order_overdue;

  PROCEDURE expire_licence_now(p_licence_id IN NUMBER) IS
  BEGIN
    in_maintenance('UPDATE seller_licences SET expiry_date = TRUNC(SYSDATE) - 1 WHERE licence_id = ' || p_licence_id,
                   'Licence ' || p_licence_id || ' expiry moved to yesterday');
  END expire_licence_now;

  -- Full happy path through the packages: place, pay, approve, ship, deliver
  FUNCTION delivered_order(p_consumer IN NUMBER, p_seller_user IN NUMBER, p_product IN NUMBER) RETURN NUMBER IS
    v_order NUMBER; v_pay NUMBER; v_total NUMBER;
  BEGIN
    v_order := order_pkg.place_order(p_consumer, p_product, 1);
    SELECT order_total_rwf INTO v_total FROM orders WHERE order_id = v_order;
    v_pay := payment_pkg.make_payment(p_consumer, v_order, 'MTN_MOMO', v_total, 'TEST-' || v_order);
    order_pkg.approve_order(p_seller_user, v_order);
    order_pkg.ship_order(p_seller_user, v_order);
    order_pkg.deliver_order(p_consumer, v_order);
    RETURN v_order;
  END delivered_order;
END test_support_pkg;
/

PROMPT 00_test_framework.sql completed

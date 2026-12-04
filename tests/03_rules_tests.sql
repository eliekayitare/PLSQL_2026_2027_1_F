-- =====================================================================
-- tests/03_rules_tests.sql
-- Demo steps 6 and 7: break a rule on purpose, show roles and inactive
-- accounts are stopped, then show the correct action passing.
-- Run as NHTSA_PROJ after 03_rules_pkg.sql.
-- User ids follow the seed order in 03_rules_pkg.sql:
--   1 admin_alice, 2 analyst_bob, 3 steward_claire,
--   4 advocate_david (read-only), 5 analyst_inactive
-- =====================================================================
SET SERVEROUTPUT ON;
DECLARE
  v_thr_id NUMBER;
BEGIN
  -- Test 1: Break Rule R6 (Negative/invalid threshold order) -> Blocked!
  BEGIN
    nhtsa_rules_pkg.set_threshold(2, NULL, 30, -5, 20, 40, v_thr_id);
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 1 BLOCKED: ' || SQLERRM);
  END;

  -- Test 2: Break Rule R1 (Inactive user ID 5) -> Blocked!
  BEGIN
    nhtsa_rules_pkg.set_threshold(5, NULL, 30, 10, 25, 50, v_thr_id);
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 2 BLOCKED: ' || SQLERRM);
  END;

  -- Test 3: Break Rule R7 (Consumer Advocate ID 4 trying to write) -> Blocked!
  BEGIN
    nhtsa_rules_pkg.set_threshold(4, NULL, 30, 10, 25, 50, v_thr_id);
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 3 BLOCKED: ' || SQLERRM);
  END;

  -- Test 4: Valid Safety Analyst (ID 2) setting valid thresholds -> Passes!
  nhtsa_rules_pkg.set_threshold(2, NULL, 30, 15, 35, 60, v_thr_id);
  DBMS_OUTPUT.PUT_LINE('TEST 4 PASSED: Threshold ID ' || v_thr_id || ' saved successfully.');
END;
/
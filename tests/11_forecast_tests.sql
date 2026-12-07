SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
  v_advocate NUMBER;
  v_analyst  NUMBER;
  v_inactive NUMBER;
  v_make     NUMBER;
BEGIN
  SELECT user_id INTO v_advocate FROM users WHERE username = 'advocate_david';
  SELECT user_id INTO v_analyst  FROM users WHERE username = 'analyst_bob';
  SELECT user_id INTO v_inactive FROM users WHERE username = 'analyst_inactive';
  SELECT MIN(make_id) INTO v_make FROM makes;

  BEGIN
    nhtsa_forecast_pkg.save_prediction(v_advocate, v_make, SYSDATE, 10, 'LINEAR', 'N');
    DBMS_OUTPUT.PUT_LINE('TEST 1 NOT BLOCKED (something is wrong)');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 1 BLOCKED (wrong role): ' || SQLERRM);
  END;

  BEGIN
    nhtsa_forecast_pkg.save_prediction(v_inactive, v_make, SYSDATE, 10, 'LINEAR', 'N');
    DBMS_OUTPUT.PUT_LINE('TEST 2 NOT BLOCKED (something is wrong)');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 2 BLOCKED (inactive user): ' || SQLERRM);
  END;

  BEGIN
    nhtsa_forecast_pkg.save_prediction(v_analyst, v_make, SYSDATE, -5, 'LINEAR', 'N');
    DBMS_OUTPUT.PUT_LINE('TEST 3 NOT BLOCKED (something is wrong)');
  EXCEPTION
    WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 3 BLOCKED (negative prediction): ' || SQLERRM);
  END;

  ROLLBACK;
END;
/

SELECT method, is_selected, COUNT(*) AS saved_predictions
FROM   predictions
GROUP  BY method, is_selected
ORDER  BY method, is_selected;

SELECT make_name, target_month, predicted_count, actual_count, pct_over_forecast, status
FROM   v_forecast_status
WHERE  status = 'ABOVE FORECAST'
ORDER  BY pct_over_forecast DESC
FETCH FIRST 10 ROWS ONLY;

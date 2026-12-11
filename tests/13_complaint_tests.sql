SET SERVEROUTPUT ON SIZE UNLIMITED;

DECLARE
  v_advocate NUMBER;
  v_steward  NUMBER;
  v_inactive NUMBER;
  v_model    NUMBER;
  v_id       NUMBER;
BEGIN
  SELECT user_id INTO v_advocate FROM users WHERE username = 'advocate_david';
  SELECT user_id INTO v_steward  FROM users WHERE username = 'steward_claire';
  SELECT user_id INTO v_inactive FROM users WHERE username = 'analyst_inactive';
  SELECT MIN(model_id) INTO v_model FROM models;

  BEGIN
    nhtsa_complaint_pkg.add_complaint(v_advocate, v_model, 2020, TRUNC(SYSDATE), 'N', 'N', 0, 0, 'TX', 'test', v_id);
    DBMS_OUTPUT.PUT_LINE('TEST 1 NOT BLOCKED (something is wrong)');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 1 BLOCKED (wrong role): ' || SQLERRM);
  END;

  BEGIN
    nhtsa_complaint_pkg.add_complaint(v_inactive, v_model, 2020, TRUNC(SYSDATE), 'N', 'N', 0, 0, 'TX', 'test', v_id);
    DBMS_OUTPUT.PUT_LINE('TEST 2 NOT BLOCKED (something is wrong)');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 2 BLOCKED (inactive user): ' || SQLERRM);
  END;

  BEGIN
    nhtsa_complaint_pkg.add_complaint(v_steward, v_model, 2020, TRUNC(SYSDATE), 'N', 'N', 0, 99, 'TX', 'test', v_id);
    DBMS_OUTPUT.PUT_LINE('TEST 3 NOT BLOCKED (something is wrong)');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 3 BLOCKED (99 deaths, rule R3): ' || SQLERRM);
  END;

  BEGIN
    nhtsa_complaint_pkg.add_complaint(v_steward, v_model, 2020, TRUNC(SYSDATE) + 10, 'N', 'N', 0, 0, 'TX', 'test', v_id);
    DBMS_OUTPUT.PUT_LINE('TEST 4 NOT BLOCKED (something is wrong)');
  EXCEPTION WHEN OTHERS THEN DBMS_OUTPUT.PUT_LINE('TEST 4 BLOCKED (future date, rule R2): ' || SQLERRM);
  END;

  ROLLBACK;
END;
/

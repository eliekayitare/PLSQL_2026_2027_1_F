-- 05_security_rules_pkg.sql
-- Security, role checks, and business-rule enforcement
-- Student: Mpole Qketzia (29027)

CREATE OR REPLACE PACKAGE pkg_security_rules AS
  -- Exceptions
  ex_user_not_found    EXCEPTION;
  ex_user_inactive     EXCEPTION;
  ex_access_denied     EXCEPTION;
  ex_invalid_reference EXCEPTION;
  ex_invalid_domain    EXCEPTION;
  ex_duplicate_record  EXCEPTION;
  ex_insufficient_data EXCEPTION;

  PRAGMA EXCEPTION_INIT(ex_user_not_found,    -20010);
  PRAGMA EXCEPTION_INIT(ex_user_inactive,     -20011);
  PRAGMA EXCEPTION_INIT(ex_access_denied,     -20012);
  PRAGMA EXCEPTION_INIT(ex_invalid_reference, -20021);
  PRAGMA EXCEPTION_INIT(ex_invalid_domain,    -20022);
  PRAGMA EXCEPTION_INIT(ex_duplicate_record,  -20023);
  PRAGMA EXCEPTION_INIT(ex_insufficient_data, -20024);

  PROCEDURE assert_active_user(p_username IN VARCHAR2);
  PROCEDURE assert_role(p_username IN VARCHAR2, p_allowed_roles IN SYS.ODCIVARCHAR2LIST);
  FUNCTION  is_active(p_username IN VARCHAR2) RETURN BOOLEAN;
  FUNCTION  get_role(p_username IN VARCHAR2) RETURN VARCHAR2;

  -- Business rule checks (callable explicitly or from other packages/triggers)
  PROCEDURE check_valid_reference(p_state_id NUMBER, p_area_id NUMBER, p_period_id NUMBER);
  PROCEDURE check_indicator_domain(p_group VARCHAR2, p_code VARCHAR2);
  PROCEDURE check_no_duplicate_household(p_source_key VARCHAR2, p_ignore_household_id NUMBER DEFAULT NULL);
  FUNCTION  can_compute_score(p_household_id NUMBER) RETURN BOOLEAN;
END pkg_security_rules;
/

CREATE OR REPLACE PACKAGE BODY pkg_security_rules AS

  PROCEDURE assert_active_user(p_username IN VARCHAR2) IS
    v_status app_users.status%TYPE;
  BEGIN
    BEGIN
      SELECT status INTO v_status FROM app_users WHERE username = p_username;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE ex_user_not_found;
    END;
    IF v_status <> 'ACTIVE' THEN
      RAISE ex_user_inactive;
    END IF;
  EXCEPTION
    WHEN ex_user_not_found THEN
      RAISE_APPLICATION_ERROR(-20010, 'Access denied: user "' || p_username || '" was not found.');
    WHEN ex_user_inactive THEN
      RAISE_APPLICATION_ERROR(-20011, 'Access denied: user "' || p_username || '" is inactive. Activate the account before performing actions.');
  END assert_active_user;

  PROCEDURE assert_role(p_username IN VARCHAR2, p_allowed_roles IN SYS.ODCIVARCHAR2LIST) IS
    v_role app_users.role_code%TYPE;
    v_ok BOOLEAN := FALSE;
  BEGIN
    assert_active_user(p_username);
    SELECT role_code INTO v_role FROM app_users WHERE username = p_username;
    FOR i IN 1 .. p_allowed_roles.COUNT LOOP
      IF v_role = p_allowed_roles(i) THEN v_ok := TRUE; EXIT; END IF;
    END LOOP;
    IF NOT v_ok THEN
      RAISE ex_access_denied;
    END IF;
  EXCEPTION
    WHEN ex_access_denied THEN
      RAISE_APPLICATION_ERROR(-20012,
        'Access denied: user "' || p_username || '" with role "' || v_role ||
        '" is not authorized for this action. Allowed roles: ' || TO_CHAR(p_allowed_roles.COUNT) || ' role(s) configured.');
  END assert_role;

  FUNCTION is_active(p_username IN VARCHAR2) RETURN BOOLEAN IS
    v_status app_users.status%TYPE;
  BEGIN
    SELECT status INTO v_status FROM app_users WHERE username = p_username;
    RETURN v_status = 'ACTIVE';
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN FALSE;
  END is_active;

  FUNCTION get_role(p_username IN VARCHAR2) RETURN VARCHAR2 IS
    v_role app_users.role_code%TYPE;
  BEGIN
    SELECT role_code INTO v_role FROM app_users WHERE username = p_username;
    RETURN v_role;
  EXCEPTION WHEN NO_DATA_FOUND THEN RETURN NULL;
  END get_role;

  PROCEDURE check_valid_reference(p_state_id NUMBER, p_area_id NUMBER, p_period_id NUMBER) IS
    v_cnt NUMBER;
    v_msg VARCHAR2(500);
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM ref_states WHERE state_id = p_state_id;
    IF v_cnt = 0 THEN
      v_msg := 'Invalid reference: state_id ' || p_state_id || ' does not exist in REF_STATES.';
      RAISE ex_invalid_reference;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM ref_areas WHERE area_id = p_area_id;
    IF v_cnt = 0 THEN
      v_msg := 'Invalid reference: area_id ' || p_area_id || ' does not exist in REF_AREAS.';
      RAISE ex_invalid_reference;
    END IF;
    SELECT COUNT(*) INTO v_cnt FROM ref_survey_periods WHERE period_id = p_period_id;
    IF v_cnt = 0 THEN
      v_msg := 'Invalid reference: period_id ' || p_period_id || ' does not exist in REF_SURVEY_PERIODS.';
      RAISE ex_invalid_reference;
    END IF;
  EXCEPTION
    WHEN ex_invalid_reference THEN
      RAISE_APPLICATION_ERROR(-20021, v_msg);
  END check_valid_reference;

  PROCEDURE check_indicator_domain(p_group VARCHAR2, p_code VARCHAR2) IS
    v_cnt NUMBER;
    v_msg VARCHAR2(500);
  BEGIN
    IF p_code IS NULL THEN RETURN; END IF; -- null allowed as unknown/missing; completeness rule handles scoring
    SELECT COUNT(*) INTO v_cnt
    FROM ref_indicator_codes
    WHERE indicator_group = p_group AND code_value = p_code;
    IF v_cnt = 0 THEN
      v_msg := 'Invalid domain: code "' || p_code || '" is not allowed for indicator group "' || p_group || '".';
      RAISE ex_invalid_domain;
    END IF;
  EXCEPTION
    WHEN ex_invalid_domain THEN
      RAISE_APPLICATION_ERROR(-20022, v_msg);
  END check_indicator_domain;

  PROCEDURE check_no_duplicate_household(p_source_key VARCHAR2, p_ignore_household_id NUMBER DEFAULT NULL) IS
    v_cnt NUMBER;
    v_msg VARCHAR2(500);
  BEGIN
    SELECT COUNT(*) INTO v_cnt
    FROM households
    WHERE source_record_key = p_source_key
      AND (p_ignore_household_id IS NULL OR household_id <> p_ignore_household_id);
    IF v_cnt > 0 THEN
      v_msg := 'Duplicate record: source key "' || p_source_key || '" already exists.';
      RAISE ex_duplicate_record;
    END IF;
  EXCEPTION
    WHEN ex_duplicate_record THEN
      RAISE_APPLICATION_ERROR(-20023, v_msg);
  END check_no_duplicate_household;

  FUNCTION can_compute_score(p_household_id NUMBER) RETURN BOOLEAN IS
    v_ws1 NUMBER; v_ws11 NUMBER; v_hc8 NUMBER; v_eu1 NUMBER; v_hw1 NUMBER; v_soap VARCHAR2(5);
    v_known NUMBER := 0;

    FUNCTION is_valid_code(p_group VARCHAR2, p_code NUMBER) RETURN NUMBER IS
      v_cnt NUMBER;
    BEGIN
      IF p_code IS NULL THEN RETURN 0; END IF;
      SELECT COUNT(*) INTO v_cnt
      FROM ref_indicator_codes
      WHERE indicator_group = p_group AND code_value = TO_CHAR(p_code) AND is_valid = 'Y';
      RETURN v_cnt;
    END;
  BEGIN
    SELECT water_source_code, toilet_code, electricity_code, cooking_code, handwash_code, soap_observed
    INTO v_ws1, v_ws11, v_hc8, v_eu1, v_hw1, v_soap
    FROM household_services WHERE household_id = p_household_id;

    -- Rule 4: minimum completeness - at least 4 of 5 indicators must be known/valid for scoring
    IF is_valid_code('WATER', v_ws1) > 0 THEN v_known := v_known+1; END IF;
    IF is_valid_code('SANITATION', v_ws11) > 0 THEN v_known := v_known+1; END IF;
    IF is_valid_code('ELECTRICITY', v_hc8) > 0 THEN v_known := v_known+1; END IF;
    IF is_valid_code('COOKING', v_eu1) > 0 THEN v_known := v_known+1; END IF;
    -- Match pkg_equity_scoring: a handwash place is known only when it is
    -- "no facility observed" (4), or a facility (1-3) with an actual soap observation.
    IF is_valid_code('HANDWASH', v_hw1) > 0
       AND (v_hw1 = 4 OR (v_hw1 IN (1,2,3) AND v_soap IS NOT NULL AND TRIM(v_soap) IS NOT NULL))
    THEN
      v_known := v_known+1;
    END IF;

    RETURN v_known >= 4;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN RETURN FALSE;
  END can_compute_score;

END pkg_security_rules;
/

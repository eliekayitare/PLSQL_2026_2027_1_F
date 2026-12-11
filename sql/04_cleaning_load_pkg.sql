-- 04_cleaning_load_pkg.sql
-- Data loading, cleaning, and rejection reporting package
-- Student: Mpole Qketzia (29027)
--
-- Uses BULK COLLECT + FORALL for batch processing.
-- Raw rows are loaded into STG_HH_RAW, cleaned into HOUSEHOLDS/HOUSEHOLD_SERVICES,
-- and bad rows are kept in REJECTED_ROWS with reasons.

CREATE OR REPLACE PACKAGE pkg_data_load AS
  -- Custom exceptions
  ex_batch_not_found      EXCEPTION;
  ex_invalid_user         EXCEPTION;
  ex_unauthorized_action  EXCEPTION;
  ex_user_inactive        EXCEPTION;

  PROCEDURE load_staging_from_external(p_batch_id OUT NUMBER, p_run_by IN VARCHAR2);
  PROCEDURE clean_and_load(p_batch_id IN NUMBER, p_run_by IN VARCHAR2);
  PROCEDURE print_load_report(p_batch_id IN NUMBER);
  FUNCTION  get_rejection_count(p_batch_id IN NUMBER) RETURN NUMBER;
END pkg_data_load;
/

CREATE OR REPLACE PACKAGE BODY pkg_data_load AS

  -- Internal: check role and active status (PL/SQL security rule)
  PROCEDURE assert_user_allowed(p_username IN VARCHAR2, p_allowed_roles IN SYS.ODCIVARCHAR2LIST) IS
    v_role   app_users.role_code%TYPE;
    v_status app_users.status%TYPE;
    v_ok     BOOLEAN := FALSE;
  BEGIN
    BEGIN
      SELECT role_code, status INTO v_role, v_status
      FROM app_users WHERE username = p_username;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20010, 'Access denied: user "' || p_username || '" does not exist.');
    END;

    IF v_status <> 'ACTIVE' THEN
      RAISE_APPLICATION_ERROR(-20011, 'Access denied: user "' || p_username || '" is inactive and cannot perform actions.');
    END IF;

    FOR i IN 1 .. p_allowed_roles.COUNT LOOP
      IF v_role = p_allowed_roles(i) THEN
        v_ok := TRUE;
        EXIT;
      END IF;
    END LOOP;

    IF NOT v_ok THEN
      RAISE_APPLICATION_ERROR(-20012, 'Access denied: role "' || v_role || '" is not allowed to perform this action.');
    END IF;
  END assert_user_allowed;

  FUNCTION safe_number(p_val IN VARCHAR2) RETURN NUMBER IS
  BEGIN
    IF p_val IS NULL OR TRIM(p_val) = '' THEN RETURN NULL; END IF;
    RETURN TO_NUMBER(TRIM(p_val));
  EXCEPTION WHEN VALUE_ERROR THEN RETURN NULL;
  END safe_number;

  FUNCTION is_valid_code(p_group IN VARCHAR2, p_val IN VARCHAR2) RETURN BOOLEAN IS
    v_cnt NUMBER;
  BEGIN
    IF p_val IS NULL OR TRIM(p_val) = '' THEN RETURN FALSE; END IF;
    SELECT COUNT(*) INTO v_cnt
    FROM ref_indicator_codes
    WHERE indicator_group = p_group AND code_value = TRIM(p_val) AND is_valid = 'Y';
    RETURN v_cnt > 0;
  END is_valid_code;

  PROCEDURE log_reject(p_batch_id NUMBER, p_line_no NUMBER, p_raw VARCHAR2, p_reason VARCHAR2) IS
  BEGIN
    INSERT INTO rejected_rows(reject_id, batch_id, raw_line_no, raw_data, reject_reason)
    VALUES (seq_reject.NEXTVAL, p_batch_id, p_line_no, SUBSTR(p_raw,1,4000), SUBSTR(p_reason,1,500));
  END log_reject;

  PROCEDURE load_staging_from_external(p_batch_id OUT NUMBER, p_run_by IN VARCHAR2) IS
    CURSOR c_ext IS
      SELECT hh1,hh2,hh6,hh7,zone,hh48,hhsex,hhage,helevel,ws1,ws11,hc8,hc11,hc14,eu1,hw1,hw7a,windex5,wscore,hhweight
      FROM ext_hh_raw;
    TYPE t_ext_tab IS TABLE OF c_ext%ROWTYPE;
    TYPE t_num_tab IS TABLE OF NUMBER;
    v_rows t_ext_tab;
    v_ids  t_num_tab;
    v_lines t_num_tab;
    v_batch NUMBER;
    v_total NUMBER := 0;
  BEGIN
    assert_user_allowed(p_run_by, SYS.ODCIVARCHAR2LIST('DATA_OFFICER','ADMIN'));

    v_batch := seq_batch.NEXTVAL;
    INSERT INTO load_log(batch_id, source_file, status, run_by)
    VALUES (v_batch, 'hh_selected.csv (external table)', 'RUNNING', p_run_by);
    COMMIT;

    OPEN c_ext;
    LOOP
      FETCH c_ext BULK COLLECT INTO v_rows LIMIT 1000;
      EXIT WHEN v_rows.COUNT = 0;

      -- Pre-generate keys and line numbers so the FORALL index is used only for subscripts
      v_ids := t_num_tab();
      v_lines := t_num_tab();
      FOR j IN 1 .. v_rows.COUNT LOOP
        v_ids.EXTEND;   v_ids(j) := seq_stg_hh.NEXTVAL;
        v_lines.EXTEND; v_lines(j) := v_total + j;
      END LOOP;

      FORALL i IN 1 .. v_rows.COUNT
        INSERT INTO stg_hh_raw(
          stg_id,batch_id,raw_line_no,hh1,hh2,hh6,hh7,zone,hh48,hhsex,hhage,helevel,
          ws1,ws11,hc8,hc11,hc14,eu1,hw1,hw7a,windex5,wscore,hhweight
        ) VALUES (
          v_ids(i), v_batch, v_lines(i),
          v_rows(i).hh1, v_rows(i).hh2, v_rows(i).hh6, v_rows(i).hh7, v_rows(i).zone,
          v_rows(i).hh48, v_rows(i).hhsex, v_rows(i).hhage, v_rows(i).helevel,
          v_rows(i).ws1, v_rows(i).ws11, v_rows(i).hc8, v_rows(i).hc11, v_rows(i).hc14,
          v_rows(i).eu1, v_rows(i).hw1, v_rows(i).hw7a, v_rows(i).windex5, v_rows(i).wscore, v_rows(i).hhweight
        );
      v_total := v_total + v_rows.COUNT;
      COMMIT;
    END LOOP;
    CLOSE c_ext;

    UPDATE load_log SET total_rows = v_total WHERE batch_id = v_batch;
    COMMIT;
    p_batch_id := v_batch;
    DBMS_OUTPUT.PUT_LINE('Staging load complete. Batch=' || v_batch || ', rows staged=' || v_total);
  EXCEPTION
    WHEN OTHERS THEN
      IF c_ext%ISOPEN THEN CLOSE c_ext; END IF;
      UPDATE load_log SET status='FAILED', ended_at=SYSDATE WHERE batch_id = v_batch;
      COMMIT;
      RAISE;
  END load_staging_from_external;

  PROCEDURE clean_and_load(p_batch_id IN NUMBER, p_run_by IN VARCHAR2) IS
    CURSOR c_stg IS
      SELECT * FROM stg_hh_raw WHERE batch_id = p_batch_id ORDER BY stg_id;
    TYPE t_stg_tab IS TABLE OF c_stg%ROWTYPE;
    v_rows t_stg_tab;

    v_loaded   NUMBER := 0;
    v_rejected NUMBER := 0;
    v_exists   NUMBER;
    v_hh_id    NUMBER;
    v_period   NUMBER := 2021;

    -- parsed values
    v_hh1 NUMBER; v_hh2 NUMBER; v_hh6 NUMBER; v_hh7 NUMBER; v_zone NUMBER;
    v_hh48 NUMBER; v_hhsex VARCHAR2(10); v_hhage NUMBER; v_helevel NUMBER;
    v_ws1 NUMBER; v_ws11 NUMBER; v_hc8 NUMBER; v_hc11 NUMBER; v_hc14 NUMBER;
    v_eu1 NUMBER; v_hw1 NUMBER; v_windex5 NUMBER; v_wscore NUMBER; v_weight NUMBER;
    v_soap VARCHAR2(5);
    v_reason VARCHAR2(500);
    v_raw VARCHAR2(4000);
    v_key VARCHAR2(80);
  BEGIN
    assert_user_allowed(p_run_by, SYS.ODCIVARCHAR2LIST('DATA_OFFICER','ADMIN'));

    SELECT COUNT(*) INTO v_exists FROM load_log WHERE batch_id = p_batch_id;
    IF v_exists = 0 THEN
      RAISE_APPLICATION_ERROR(-20020, 'Batch not found: ' || p_batch_id);
    END IF;

    OPEN c_stg;
    LOOP
      FETCH c_stg BULK COLLECT INTO v_rows LIMIT 500;
      EXIT WHEN v_rows.COUNT = 0;

      FOR i IN 1 .. v_rows.COUNT LOOP
        v_reason := NULL;
        v_raw := 'HH1='||v_rows(i).hh1||',HH2='||v_rows(i).hh2||',HH6='||v_rows(i).hh6||',HH7='||v_rows(i).hh7||
                 ',WS1='||v_rows(i).ws1||',WS11='||v_rows(i).ws11||',HC8='||v_rows(i).hc8;

        v_hh1 := safe_number(v_rows(i).hh1);
        v_hh2 := safe_number(v_rows(i).hh2);
        v_hh6 := safe_number(v_rows(i).hh6);
        v_hh7 := safe_number(v_rows(i).hh7);
        v_zone := safe_number(v_rows(i).zone);
        v_hh48 := safe_number(v_rows(i).hh48);
        v_hhage := safe_number(v_rows(i).hhage);
        v_helevel := safe_number(v_rows(i).helevel);
        v_ws1 := safe_number(v_rows(i).ws1);
        v_ws11 := safe_number(v_rows(i).ws11);
        v_hc8 := safe_number(v_rows(i).hc8);
        v_hc11 := safe_number(v_rows(i).hc11);
        v_hc14 := safe_number(v_rows(i).hc14);
        v_eu1 := safe_number(v_rows(i).eu1);
        v_hw1 := safe_number(v_rows(i).hw1);
        v_windex5 := safe_number(v_rows(i).windex5);
        v_wscore := safe_number(v_rows(i).wscore);
        v_weight := safe_number(v_rows(i).hhweight);
        v_soap := TRIM(v_rows(i).hw7a);
        v_hhsex := CASE WHEN TRIM(v_rows(i).hhsex) = '1' THEN 'MALE'
                        WHEN TRIM(v_rows(i).hhsex) = '2' THEN 'FEMALE'
                        ELSE NULL END;

        -- Rule 1: valid references - area, state, period must be valid
        IF v_hh1 IS NULL OR v_hh2 IS NULL THEN
          v_reason := 'Missing household identifier (HH1/HH2).';
        ELSIF v_hh6 NOT IN (1,2) THEN
          v_reason := 'Invalid area code HH6=' || NVL(v_rows(i).hh6,'NULL') || '. Expected 1=URBAN or 2=RURAL.';
        ELSIF v_hh7 IS NULL OR v_hh7 NOT BETWEEN 1 AND 37 THEN
          v_reason := 'Invalid state code HH7=' || NVL(v_rows(i).hh7,'NULL') || '. Expected 1..37.';
        ELSIF v_zone IS NULL OR v_zone NOT BETWEEN 1 AND 6 THEN
          v_reason := 'Invalid zone code=' || NVL(v_rows(i).zone,'NULL') || '. Expected 1..6.';
        END IF;

        -- Rule 2: domain/range validation for key indicator codes
        IF v_reason IS NULL AND v_ws1 IS NOT NULL AND NOT is_valid_code('WATER', TRIM(v_rows(i).ws1)) THEN
          -- allow known-but-invalid codes like 99? is_valid_code returns false for 99; treat as missing/unknown, not reject
          IF TRIM(v_rows(i).ws1) NOT IN ('99') THEN
            v_reason := 'Water source code WS1=' || v_rows(i).ws1 || ' is outside allowed domain.';
          END IF;
        END IF;
        IF v_reason IS NULL AND v_ws11 IS NOT NULL AND NOT is_valid_code('SANITATION', TRIM(v_rows(i).ws11)) THEN
          IF TRIM(v_rows(i).ws11) NOT IN ('99') THEN
            v_reason := 'Sanitation code WS11=' || v_rows(i).ws11 || ' is outside allowed domain.';
          END IF;
        END IF;
        IF v_reason IS NULL AND v_hc8 IS NOT NULL AND NOT is_valid_code('ELECTRICITY', TRIM(v_rows(i).hc8)) THEN
          IF TRIM(v_rows(i).hc8) NOT IN ('9') THEN
            v_reason := 'Electricity code HC8=' || v_rows(i).hc8 || ' is outside allowed domain.';
          END IF;
        END IF;
        IF v_reason IS NULL AND v_eu1 IS NOT NULL AND TRIM(v_rows(i).eu1) NOT IN ('1','2','3','4','5','6','7','8','9','96','97','99','95') THEN
          v_reason := 'Cooking code EU1=' || v_rows(i).eu1 || ' is outside allowed domain.';
        END IF;

        -- Range checks - bad data should be rejected, not silently nulled
        IF v_reason IS NULL AND v_hh48 IS NOT NULL AND (v_hh48 < 1 OR v_hh48 > 80) THEN
          v_reason := 'Household size HH48=' || v_rows(i).hh48 || ' is out of plausible range (1..80).';
        END IF;
        IF v_reason IS NULL AND v_hhage IS NOT NULL AND (v_hhage < 10 OR v_hhage > 120) THEN
          v_reason := 'Head age HHAGE=' || v_rows(i).hhage || ' is out of plausible range (10..120).';
        END IF;
        IF v_reason IS NULL AND v_windex5 IS NOT NULL AND (v_windex5 < 1 OR v_windex5 > 5) THEN
          v_reason := 'Wealth quintile windex5=' || v_rows(i).windex5 || ' is out of range (1..5).';
        END IF;

        -- Rule 3: uniqueness / no duplicates
        v_key := 'MICS2021|C' || v_hh1 || '|H' || v_hh2;
        IF v_reason IS NULL THEN
          DECLARE v_dup NUMBER; BEGIN
            SELECT COUNT(*) INTO v_dup FROM households WHERE source_record_key = v_key;
            IF v_dup > 0 THEN
              v_reason := 'Duplicate household record for source key ' || v_key || '.';
            END IF;
          END;
        END IF;

        IF v_reason IS NOT NULL THEN
          log_reject(p_batch_id, v_rows(i).raw_line_no, v_raw, v_reason);
          v_rejected := v_rejected + 1;
        ELSE
          v_hh_id := seq_household.NEXTVAL;
          INSERT INTO households(
            household_id, cluster_no, hh_no, state_id, area_id, period_id,
            hh_size, head_sex, head_age, head_edu_code, wealth_quintile, wealth_score, hh_weight, source_record_key
          ) VALUES (
            v_hh_id, v_hh1, v_hh2, v_hh7, v_hh6, v_period,
            v_hh48, v_hhsex, v_hhage, v_helevel, v_windex5, v_wscore, v_weight, v_key
          );

          INSERT INTO household_services(
            service_id, household_id, water_source_code, toilet_code, electricity_code,
            cooking_code, handwash_code, soap_observed, computer_code, dwelling_own_code
          ) VALUES (
            seq_service.NEXTVAL, v_hh_id, v_ws1, v_ws11, v_hc8,
            v_eu1, v_hw1, v_soap, v_hc11, v_hc14
          );
          v_loaded := v_loaded + 1;
        END IF;
      END LOOP;
      COMMIT;
    END LOOP;
    CLOSE c_stg;

    UPDATE load_log
    SET loaded_rows = v_loaded, rejected_rows = v_rejected, status = 'COMPLETED', ended_at = SYSDATE
    WHERE batch_id = p_batch_id;
    COMMIT;

    DBMS_OUTPUT.PUT_LINE('Cleaning complete. Batch=' || p_batch_id);
    DBMS_OUTPUT.PUT_LINE('Loaded=' || v_loaded || ' | Rejected=' || v_rejected);
  EXCEPTION
    WHEN OTHERS THEN
      IF c_stg%ISOPEN THEN CLOSE c_stg; END IF;
      UPDATE load_log SET status='FAILED', ended_at=SYSDATE WHERE batch_id=p_batch_id;
      COMMIT;
      RAISE;
  END clean_and_load;

  PROCEDURE print_load_report(p_batch_id IN NUMBER) IS
    v_log load_log%ROWTYPE;
  BEGIN
    SELECT * INTO v_log FROM load_log WHERE batch_id = p_batch_id;
    DBMS_OUTPUT.PUT_LINE('=== LOAD REPORT ===');
    DBMS_OUTPUT.PUT_LINE('Batch ID      : ' || v_log.batch_id);
    DBMS_OUTPUT.PUT_LINE('Source        : ' || v_log.source_file);
    DBMS_OUTPUT.PUT_LINE('Status        : ' || v_log.status);
    DBMS_OUTPUT.PUT_LINE('Run by        : ' || v_log.run_by);
    DBMS_OUTPUT.PUT_LINE('Started       : ' || TO_CHAR(v_log.started_at,'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Ended         : ' || TO_CHAR(v_log.ended_at,'YYYY-MM-DD HH24:MI:SS'));
    DBMS_OUTPUT.PUT_LINE('Total staged  : ' || v_log.total_rows);
    DBMS_OUTPUT.PUT_LINE('Loaded        : ' || v_log.loaded_rows);
    DBMS_OUTPUT.PUT_LINE('Rejected      : ' || v_log.rejected_rows);
    DBMS_OUTPUT.PUT_LINE('--- Top rejection reasons ---');
    FOR r IN (
      SELECT reject_reason, COUNT(*) cnt
      FROM rejected_rows WHERE batch_id = p_batch_id
      GROUP BY reject_reason ORDER BY cnt DESC FETCH FIRST 10 ROWS ONLY
    ) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || r.cnt || ' x ' || r.reject_reason);
    END LOOP;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      DBMS_OUTPUT.PUT_LINE('No load log found for batch ' || p_batch_id);
  END print_load_report;

  FUNCTION get_rejection_count(p_batch_id IN NUMBER) RETURN NUMBER IS
    v_cnt NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_cnt FROM rejected_rows WHERE batch_id = p_batch_id;
    RETURN v_cnt;
  END get_rejection_count;

END pkg_data_load;
/

-- 06_scoring_pkg.sql
-- Equity scoring package
-- Student: Mpole Qketzia (29027)
-- Uses cursor, BULK COLLECT, FORALL. Applies Rule 4 (minimum completeness).

CREATE OR REPLACE PACKAGE pkg_equity_scoring AS
  PROCEDURE compute_scores(p_period_id IN NUMBER, p_run_by IN VARCHAR2);
  PROCEDURE compute_score_for_household(p_household_id IN NUMBER, p_period_id IN NUMBER, p_run_by IN VARCHAR2);
  FUNCTION  indicator_status(p_group VARCHAR2, p_code NUMBER) RETURN CHAR; -- Y/N/U
  PROCEDURE refresh_region_alerts(p_period_id IN NUMBER, p_run_by IN VARCHAR2);
END pkg_equity_scoring;
/

CREATE OR REPLACE PACKAGE BODY pkg_equity_scoring AS

  c_low_access_threshold CONSTANT NUMBER := 40; -- percent, used for alert generation

  FUNCTION indicator_status(p_group VARCHAR2, p_code NUMBER) RETURN CHAR IS
    v_improved ref_indicator_codes.is_improved%TYPE;
    v_valid    ref_indicator_codes.is_valid%TYPE;
  BEGIN
    IF p_code IS NULL THEN RETURN 'U'; END IF;
    BEGIN
      SELECT is_improved, is_valid INTO v_improved, v_valid
      FROM ref_indicator_codes
      WHERE indicator_group = p_group AND code_value = TO_CHAR(p_code);
    EXCEPTION WHEN NO_DATA_FOUND THEN RETURN 'U';
    END;
    IF v_valid = 'N' THEN RETURN 'U'; END IF;
    RETURN v_improved; -- Y or N
  END indicator_status;

  FUNCTION handwash_status(p_hw1 NUMBER, p_soap VARCHAR2) RETURN CHAR IS
    v_place CHAR(1);
  BEGIN
    v_place := indicator_status('HANDWASH', p_hw1);
    IF v_place = 'U' THEN RETURN 'U'; END IF;
    IF v_place = 'N' THEN RETURN 'N'; END IF;
    -- Basic handwashing: observed place + soap present (A)
    IF UPPER(TRIM(p_soap)) = 'A' THEN RETURN 'Y'; END IF;
    IF p_soap IS NULL OR TRIM(p_soap) = '' THEN RETURN 'U'; END IF; -- missing soap observation
    RETURN 'N';
  END handwash_status;

  PROCEDURE upsert_score(
    p_household_id NUMBER, p_period_id NUMBER, p_water CHAR, p_san CHAR,
    p_elec CHAR, p_cook CHAR, p_hw CHAR, p_score NUMBER, p_status VARCHAR2, p_run_by VARCHAR2
  ) IS
  BEGIN
    MERGE INTO equity_scores t
    USING (SELECT p_household_id hid, p_period_id pid FROM dual) s
    ON (t.household_id = s.hid AND t.period_id = s.pid)
    WHEN MATCHED THEN UPDATE SET
      water_improved=p_water, sanitation_improved=p_san, electricity_access=p_elec,
      clean_cooking=p_cook, handwash_basic=p_hw, service_access_score=p_score,
      score_status=p_status, computed_at=SYSDATE, computed_by=p_run_by
    WHEN NOT MATCHED THEN INSERT (
      score_id, household_id, period_id, water_improved, sanitation_improved,
      electricity_access, clean_cooking, handwash_basic, service_access_score, score_status, computed_at, computed_by
    ) VALUES (
      seq_score.NEXTVAL, p_household_id, p_period_id, p_water, p_san,
      p_elec, p_cook, p_hw, p_score, p_status, SYSDATE, p_run_by
    );
  END upsert_score;

  PROCEDURE compute_score_for_household(p_household_id IN NUMBER, p_period_id IN NUMBER, p_run_by IN VARCHAR2) IS
    v_ws1 NUMBER; v_ws11 NUMBER; v_hc8 NUMBER; v_eu1 NUMBER; v_hw1 NUMBER; v_soap VARCHAR2(5);
    v_water CHAR(1); v_san CHAR(1); v_elec CHAR(1); v_cook CHAR(1); v_hw CHAR(1);
    v_known NUMBER := 0; v_points NUMBER := 0; v_score NUMBER(5,2); v_status VARCHAR2(30);
  BEGIN
    SELECT s.water_source_code, s.toilet_code, s.electricity_code, s.cooking_code, s.handwash_code, s.soap_observed
    INTO v_ws1, v_ws11, v_hc8, v_eu1, v_hw1, v_soap
    FROM household_services s WHERE s.household_id = p_household_id;

    v_water := indicator_status('WATER', v_ws1);
    v_san   := indicator_status('SANITATION', v_ws11);
    v_elec  := indicator_status('ELECTRICITY', v_hc8);
    v_cook  := indicator_status('COOKING', v_eu1);
    v_hw    := handwash_status(v_hw1, v_soap);

    FOR rec IN (SELECT v_water s FROM dual UNION ALL SELECT v_san FROM dual UNION ALL SELECT v_elec FROM dual
                UNION ALL SELECT v_cook FROM dual UNION ALL SELECT v_hw FROM dual) LOOP
      IF rec.s IN ('Y','N') THEN
        v_known := v_known + 1;
        IF rec.s = 'Y' THEN v_points := v_points + 1; END IF;
      END IF;
    END LOOP;

    IF v_known < 4 THEN
      v_status := 'INSUFFICIENT_DATA';
      v_score := NULL;
    ELSE
      v_status := 'COMPUTED';
      v_score := ROUND((v_points / v_known) * 100, 2);
    END IF;

    upsert_score(p_household_id, p_period_id, v_water, v_san, v_elec, v_cook, v_hw, v_score, v_status, p_run_by);
  END compute_score_for_household;

  PROCEDURE compute_scores(p_period_id IN NUMBER, p_run_by IN VARCHAR2) IS
    v_count NUMBER := 0;
  BEGIN
    pkg_security_rules.assert_role(p_run_by, SYS.ODCIVARCHAR2LIST('PLANNER','ADMIN'));

    -- Set-based scoring: same rules as compute_score_for_household, but one statement.
    MERGE INTO equity_scores t
    USING (
      SELECT household_id, period_id,
             water, san, elec, cook, hw,
             CASE WHEN known >= 4 THEN ROUND(100 * yes_cnt / known, 2) END AS score,
             CASE WHEN known >= 4 THEN 'COMPUTED' ELSE 'INSUFFICIENT_DATA' END AS status
      FROM (
        SELECT h.household_id, h.period_id,
          CASE WHEN w.is_valid = 'Y' THEN w.is_improved ELSE 'U' END AS water,
          CASE WHEN s.is_valid = 'Y' THEN s.is_improved ELSE 'U' END AS san,
          CASE WHEN e.is_valid = 'Y' THEN e.is_improved ELSE 'U' END AS elec,
          CASE WHEN c.is_valid = 'Y' THEN c.is_improved ELSE 'U' END AS cook,
          CASE
            WHEN sv.handwash_code IS NULL THEN 'U'
            WHEN hv.is_valid = 'N' THEN 'U'
            WHEN sv.handwash_code = 4 THEN 'N'
            WHEN sv.handwash_code IN (1,2,3) THEN
              CASE WHEN UPPER(TRIM(sv.soap_observed)) = 'A' THEN 'Y'
                   WHEN sv.soap_observed IS NULL OR TRIM(sv.soap_observed) IS NULL THEN 'U'
                   ELSE 'N' END
            ELSE 'U' END AS hw,
          (CASE WHEN w.is_valid = 'Y' THEN 1 ELSE 0 END +
           CASE WHEN s.is_valid = 'Y' THEN 1 ELSE 0 END +
           CASE WHEN e.is_valid = 'Y' THEN 1 ELSE 0 END +
           CASE WHEN c.is_valid = 'Y' THEN 1 ELSE 0 END +
           CASE WHEN sv.handwash_code = 4 THEN 1
                WHEN sv.handwash_code IN (1,2,3)
                     AND sv.soap_observed IS NOT NULL AND TRIM(sv.soap_observed) IS NOT NULL THEN 1
                ELSE 0 END) AS known,
          (CASE WHEN w.is_improved = 'Y' AND w.is_valid = 'Y' THEN 1 ELSE 0 END +
           CASE WHEN s.is_improved = 'Y' AND s.is_valid = 'Y' THEN 1 ELSE 0 END +
           CASE WHEN e.is_improved = 'Y' AND e.is_valid = 'Y' THEN 1 ELSE 0 END +
           CASE WHEN c.is_improved = 'Y' AND c.is_valid = 'Y' THEN 1 ELSE 0 END +
           CASE WHEN UPPER(TRIM(sv.soap_observed)) = 'A' AND sv.handwash_code IN (1,2,3) THEN 1 ELSE 0 END) AS yes_cnt
        FROM households h
        JOIN household_services sv ON sv.household_id = h.household_id
        LEFT JOIN ref_indicator_codes w  ON w.indicator_group  = 'WATER'       AND w.code_value  = TO_CHAR(sv.water_source_code)
        LEFT JOIN ref_indicator_codes s  ON s.indicator_group  = 'SANITATION'  AND s.code_value  = TO_CHAR(sv.toilet_code)
        LEFT JOIN ref_indicator_codes e  ON e.indicator_group  = 'ELECTRICITY' AND e.code_value  = TO_CHAR(sv.electricity_code)
        LEFT JOIN ref_indicator_codes c  ON c.indicator_group  = 'COOKING'     AND c.code_value  = TO_CHAR(sv.cooking_code)
        LEFT JOIN ref_indicator_codes hv ON hv.indicator_group = 'HANDWASH'    AND hv.code_value = TO_CHAR(sv.handwash_code)
        WHERE h.period_id = p_period_id
      )
    ) s
    ON (t.household_id = s.household_id AND t.period_id = s.period_id)
    WHEN MATCHED THEN UPDATE SET
      water_improved = s.water, sanitation_improved = s.san, electricity_access = s.elec,
      clean_cooking = s.cook, handwash_basic = s.hw, service_access_score = s.score,
      score_status = s.status, computed_at = SYSDATE, computed_by = p_run_by
    WHEN NOT MATCHED THEN INSERT (
      score_id, household_id, period_id, water_improved, sanitation_improved,
      electricity_access, clean_cooking, handwash_basic, service_access_score, score_status, computed_at, computed_by
    ) VALUES (
      seq_score.NEXTVAL, s.household_id, s.period_id, s.water, s.san,
      s.elec, s.cook, s.hw, s.score, s.status, SYSDATE, p_run_by
    );

    SELECT COUNT(*) INTO v_count FROM equity_scores WHERE period_id = p_period_id;
    COMMIT;
    refresh_region_alerts(p_period_id, p_run_by);
    DBMS_OUTPUT.PUT_LINE('Score computation finished. Period=' || p_period_id || ', households processed=' || v_count);
  EXCEPTION
    WHEN OTHERS THEN
      RAISE;
  END compute_scores;

  PROCEDURE refresh_region_alerts(p_period_id IN NUMBER, p_run_by IN VARCHAR2) IS
    -- Automatic action support: generate alerts for regions below threshold
    CURSOR c_region IS
      SELECT s.state_name, s.state_id,
             ROUND(AVG(e.service_access_score),2) avg_score,
             COUNT(*) scored_households
      FROM equity_scores e
      JOIN households h ON h.household_id = e.household_id
      JOIN ref_states s ON s.state_id = h.state_id
      WHERE e.period_id = p_period_id AND e.score_status='COMPUTED'
      GROUP BY s.state_name, s.state_id;
    TYPE t_rec IS TABLE OF c_region%ROWTYPE;
    v_rows t_rec;
  BEGIN
    OPEN c_region;
    FETCH c_region BULK COLLECT INTO v_rows;
    CLOSE c_region;

    -- Re-running scoring refreshes the current region alert set instead of
    -- accumulating duplicate LOW_ACCESS rows on later dates.
    DELETE FROM alerts
     WHERE alert_type = 'LOW_ACCESS'
       AND scope_level = 'STATE'
       AND metric_name = 'AVG_SERVICE_ACCESS_SCORE';

    FORALL i IN 1 .. v_rows.COUNT
      INSERT INTO alerts(alert_id, alert_type, scope_level, scope_id, metric_name, metric_value, threshold_value, alert_message, created_by)
      SELECT seq_alert.NEXTVAL, 'LOW_ACCESS', 'STATE', TO_CHAR(v_rows(i).state_id),
             'AVG_SERVICE_ACCESS_SCORE', v_rows(i).avg_score, c_low_access_threshold,
             'State ' || v_rows(i).state_name || ' average access score is ' || v_rows(i).avg_score ||
             '% (below threshold ' || c_low_access_threshold || '%). Prioritize service interventions.',
             p_run_by
      FROM dual
      WHERE v_rows(i).avg_score < c_low_access_threshold;
    COMMIT;
  END refresh_region_alerts;

END pkg_equity_scoring;
/

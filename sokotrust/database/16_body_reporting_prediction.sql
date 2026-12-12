-- =====================================================================
-- SokoTrust | 16_body_reporting_prediction.sql   (run as SOKOTRUST)
-- Bodies: REPORT_PKG, PREDICTION_PKG
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

CREATE OR REPLACE PACKAGE BODY report_pkg AS

  FUNCTION import_report(p_batch IN NUMBER DEFAULT NULL) RETURN SYS_REFCURSOR IS
    rc SYS_REFCURSOR;
  BEGIN
    OPEN rc FOR
      SELECT entity_name, rows_processed, rows_imported, rows_rejected, import_status,
             duration_seconds, message
        FROM v_import_report
       WHERE batch_id = NVL(p_batch, (SELECT MAX(batch_id) FROM import_runs))
       ORDER BY import_id;
    RETURN rc;
  END import_report;

  FUNCTION dashboard_kpis RETURN SYS_REFCURSOR IS
    rc SYS_REFCURSOR;
  BEGIN
    OPEN rc FOR SELECT * FROM v_dashboard_kpis;
    RETURN rc;
  END dashboard_kpis;

  FUNCTION seller_history(p_actor_id IN NUMBER, p_seller_id IN NUMBER) RETURN SYS_REFCURSOR IS
    rc SYS_REFCURSOR;
  BEGIN
    security_pkg.require(p_actor_id, 'RICA_INSPECTOR,COMPLIANCE_OFFICER,RDB_OFFICER', 'VIEW_SELLER_HISTORY');
    OPEN rc FOR
      SELECT recorded_at event_time, evidence_type event_type, summary, seller_status_at_time, trust_score_at_time
        FROM evidence_records WHERE seller_id = p_seller_id
      UNION ALL
      SELECT decided_at, 'DECISION:' || decision_type, reason, NULL, NULL
        FROM compliance_decisions WHERE seller_id = p_seller_id
       ORDER BY 1;
    RETURN rc;
  END seller_history;

  PROCEDURE print_import_report(p_batch IN NUMBER DEFAULT NULL) IS
    v_batch NUMBER;
    v_tp NUMBER := 0; v_ti NUMBER := 0; v_tr NUMBER := 0; v_td NUMBER := 0;
  BEGIN
    SELECT NVL(p_batch, MAX(batch_id)) INTO v_batch FROM import_runs;
    DBMS_OUTPUT.PUT_LINE('SOKOTRUST IMPORT REPORT - batch ' || v_batch);
    DBMS_OUTPUT.PUT_LINE(RPAD('Entity', 18) || LPAD('Processed', 11) || LPAD('Imported', 11)
                         || LPAD('Rejected', 11) || LPAD('Seconds', 10) || '  Status');
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 72, '-'));
    FOR r IN (SELECT * FROM v_import_report WHERE batch_id = v_batch ORDER BY import_id) LOOP
      DBMS_OUTPUT.PUT_LINE(RPAD(r.entity_name, 18) || LPAD(r.rows_processed, 11) || LPAD(r.rows_imported, 11)
                           || LPAD(r.rows_rejected, 11) || LPAD(TO_CHAR(r.duration_seconds, 'FM99990.00'), 10)
                           || '  ' || r.import_status);
      IF r.entity_name <> 'POST_PROCESSING' THEN
        v_tp := v_tp + r.rows_processed; v_ti := v_ti + r.rows_imported; v_tr := v_tr + r.rows_rejected;
      END IF;
      v_td := v_td + NVL(r.duration_seconds, 0);
    END LOOP;
    DBMS_OUTPUT.PUT_LINE(RPAD('-', 72, '-'));
    DBMS_OUTPUT.PUT_LINE(RPAD('TOTAL (data)', 18) || LPAD(v_tp, 11) || LPAD(v_ti, 11) || LPAD(v_tr, 11)
                         || LPAD(TO_CHAR(v_td, 'FM99990.00'), 10));
    DBMS_OUTPUT.PUT_LINE(CHR(10) || 'Rejection reasons:');
    FOR r IN (SELECT * FROM v_import_reject_reasons WHERE batch_id = v_batch
               ORDER BY entity_name, rejected_rows DESC) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.entity_name, 16) || RPAD(r.reason_code, 26) || LPAD(r.rejected_rows, 8)
                           || NVL2(r.example_detail, '  e.g. ' || SUBSTR(r.example_detail, 1, 60), ''));
    END LOOP;
  END print_import_report;

  -- Prints the numbers needed to write the "findings" section of the report
  PROCEDURE print_findings IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE('=== Q1 Top 5 sellers by active violations ===');
    FOR r IN (SELECT * FROM (SELECT * FROM v_q1_seller_violations ORDER BY total_violations DESC, seller_id)
               WHERE ROWNUM <= 5) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || r.business_name || ': ' || r.total_violations || ' violations (response missed '
                           || r.response_deadline_missed || ', fake reviews ' || r.fake_reviews || '), status '
                           || r.seller_status || ', score ' || r.current_trust_score);
    END LOOP;
    FOR r IN (SELECT * FROM v_violations_by_category ORDER BY violations DESC) LOOP
      DBMS_OUTPUT.PUT_LINE('  type ' || r.violation_type || ': ' || r.violations || ' (' || r.sellers_involved || ' sellers)');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('=== Q2 Complaint timeliness ===');
    FOR r IN (SELECT * FROM v_q2_complaint_timeliness) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || r.complaint_source || ' (simulated handling=' || r.handling_simulated || '): '
                           || r.complaints || ' complaints, avg ack ' || r.avg_hours_to_ack || ' h, avg response '
                           || r.avg_days_to_response || ' d, missed ack ' || r.missed_ack_deadline || ' ('
                           || r.pct_missed_ack || '%), missed response ' || r.missed_response_deadline
                           || ' (' || r.pct_missed_response || '%)');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('=== Q3 Suspicious review patterns ===');
    FOR r IN (SELECT COUNT(*) sellers, NVL(SUM(flagged_days), 0) days, MAX(max_five_star_in_one_day) mx
                FROM v_q3_suspicious_reviews) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || r.sellers || ' sellers flagged on ' || r.days || ' seller-days; max '
                           || r.mx || ' five-star reviews in one day');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('=== Q4 Late deliveries ===');
    FOR r IN (SELECT * FROM v_q4_late_overall) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || r.late_orders || ' of ' || r.delivered_orders || ' delivered orders late ('
                           || r.late_pct || '%)');
    END LOOP;
    FOR r IN (SELECT * FROM (SELECT * FROM v_q4_late_by_district WHERE delivered_orders >= 100
                              ORDER BY late_pct DESC) WHERE ROWNUM <= 3) LOOP
      DBMS_OUTPUT.PUT_LINE('  worst: ' || r.district_name || ' ' || r.late_pct || '% of ' || r.delivered_orders);
    END LOOP;
    FOR r IN (SELECT * FROM (SELECT * FROM v_q4_late_by_district WHERE delivered_orders >= 100
                              ORDER BY late_pct) WHERE ROWNUM <= 3) LOOP
      DBMS_OUTPUT.PUT_LINE('  best : ' || r.district_name || ' ' || r.late_pct || '% of ' || r.delivered_orders);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('=== Q5 Late vs on-time ===');
    FOR r IN (SELECT * FROM v_q5_late_vs_complaints) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || r.delivery_group || ': ' || r.delivered_orders || ' orders, complaint rate '
                           || r.complaint_rate_pct || '%, avg review ' || r.avg_review_score || ', 1-2 star '
                           || r.pct_1_2_star || '%');
    END LOOP;
    FOR r IN (SELECT * FROM v_q5_correlation) LOOP
      DBMS_OUTPUT.PUT_LINE('  correlation(days late, review score) = ' || r.corr_days_late_vs_score
                           || ' over ' || r.reviewed_delivered_orders || ' reviewed orders');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('=== Q6 Latest forecast ===');
    FOR r IN (SELECT * FROM v_q6_latest_forecast ORDER BY method) LOOP
      DBMS_OUTPUT.PUT_LINE('  ' || r.method || ' -> ' || TO_CHAR(r.target_month, 'YYYY-MM') || ': '
                           || r.predicted_value || ' complaints (MAE ' || r.mae || ')'
                           || CASE WHEN r.is_best = 'Y' THEN '  <-- better method' END);
    END LOOP;
  END print_findings;
END report_pkg;
/

CREATE OR REPLACE PACKAGE BODY prediction_pkg AS
  TYPE t_num IS TABLE OF NUMBER INDEX BY PLS_INTEGER;
  TYPE t_dat IS TABLE OF DATE   INDEX BY PLS_INTEGER;

  -- Ordinary least squares on points (k, y(k)) for k = 1..p_n
  PROCEDURE fit_line(p_y IN t_num, p_n IN PLS_INTEGER, p_slope OUT NUMBER, p_intercept OUT NUMBER) IS
    sx NUMBER := 0; sy NUMBER := 0; sxy NUMBER := 0; sxx NUMBER := 0;
  BEGIN
    FOR k IN 1 .. p_n LOOP
      sx := sx + k; sy := sy + p_y(k); sxy := sxy + k * p_y(k); sxx := sxx + k * k;
    END LOOP;
    IF p_n * sxx - sx * sx = 0 THEN
      p_slope := 0;
    ELSE
      p_slope := (p_n * sxy - sx * sy) / (p_n * sxx - sx * sx);
    END IF;
    p_intercept := (sy - p_slope * sx) / p_n;
  END fit_line;

  FUNCTION moving_avg(p_y IN t_num, p_end IN PLS_INTEGER, p_win IN PLS_INTEGER) RETURN NUMBER IS
    s NUMBER := 0;
  BEGIN
    FOR k IN p_end - p_win + 1 .. p_end LOOP
      s := s + p_y(k);
    END LOOP;
    RETURN s / p_win;
  END moving_avg;

  FUNCTION run_forecast RETURN NUMBER IS
    v_win   PLS_INTEGER := util_pkg.cfg('PRED_MA_WINDOW');
    v_test  PLS_INTEGER := util_pkg.cfg('PRED_TEST_MONTHS');
    v_m     t_dat;  v_y t_num;  v_c t_dat;  v_cy t_num;
    v_flag  t_num;
    n       PLS_INTEGER;
    v_start PLS_INTEGER;
    v_run   NUMBER;
    v_ma    NUMBER; v_lr NUMBER; v_slope NUMBER; v_int NUMBER;
    v_err_ma NUMBER := 0; v_err_lr NUMBER := 0;
    v_mae_ma NUMBER; v_mae_lr NUMBER; v_best VARCHAR2(20);
    v_next  DATE;
    v_warn  NUMBER;
    e_short_history EXCEPTION;   -- local user-defined exception
  BEGIN
    -- 1. Data preparation: monthly complaint counts, complete months only
    SELECT month_start, complaints, CASE WHEN complete_month = 'Y' THEN 1 ELSE 0 END
      BULK COLLECT INTO v_m, v_y, v_flag
      FROM v_q6_monthly_complaints ORDER BY month_start;
    -- keep the longest run of consecutive complete months that ends at the last complete month
    n := 0;
    FOR k IN REVERSE 1 .. v_m.COUNT LOOP
      IF v_flag(k) = 1 AND (n = 0 OR ADD_MONTHS(v_m(k), 1) = v_c(n)) THEN
        n := n + 1; v_c(n) := v_m(k); v_cy(n) := v_y(k);
      ELSIF n > 0 THEN
        EXIT;
      END IF;
    END LOOP;
    -- v_c / v_cy are newest-first: reverse into chronological order
    v_m.DELETE; v_y.DELETE;
    FOR k IN 1 .. n LOOP
      v_m(k) := v_c(n - k + 1); v_y(k) := v_cy(n - k + 1);
    END LOOP;

    IF n < v_win + v_test + 2 THEN
      RAISE e_short_history;
    END IF;

    INSERT INTO prediction_runs (first_month, last_month, months_used, test_months, ma_window)
    VALUES (v_m(1), v_m(n), n, v_test, v_win)
    RETURNING run_id INTO v_run;

    -- 2. Walk-forward back-test on the last v_test months
    v_start := n - v_test + 1;
    FOR t IN v_start .. n LOOP
      v_ma := GREATEST(0, moving_avg(v_y, t - 1, v_win));
      fit_line(v_y, t - 1, v_slope, v_int);
      v_lr := GREATEST(0, v_int + v_slope * t);
      v_err_ma := v_err_ma + ABS(v_y(t) - v_ma);
      v_err_lr := v_err_lr + ABS(v_y(t) - v_lr);
      INSERT INTO predictions (run_id, method, target_month, prediction_kind, predicted_value, actual_value,
                               abs_error, model_params)
      VALUES (v_run, 'MOVING_AVERAGE', v_m(t), 'BACKTEST', ROUND(v_ma, 2), v_y(t), ROUND(ABS(v_y(t) - v_ma), 2),
              'window=' || v_win || ' months');
      INSERT INTO predictions (run_id, method, target_month, prediction_kind, predicted_value, actual_value,
                               abs_error, model_params)
      VALUES (v_run, 'LINEAR_REGRESSION', v_m(t), 'BACKTEST', ROUND(v_lr, 2), v_y(t), ROUND(ABS(v_y(t) - v_lr), 2),
              'trained on ' || (t - 1) || ' months; slope=' || ROUND(v_slope, 3) || ' intercept=' || ROUND(v_int, 2));
    END LOOP;
    v_mae_ma := ROUND(v_err_ma / v_test, 2);
    v_mae_lr := ROUND(v_err_lr / v_test, 2);
    v_best   := CASE WHEN v_mae_lr < v_mae_ma THEN 'LINEAR_REGRESSION' ELSE 'MOVING_AVERAGE' END;

    -- 3. Forecast for the month after the last complete month (models use all n months)
    v_next := ADD_MONTHS(v_m(n), 1);
    v_ma := GREATEST(0, moving_avg(v_y, n, v_win));
    fit_line(v_y, n, v_slope, v_int);
    v_lr := GREATEST(0, v_int + v_slope * (n + 1));
    INSERT INTO predictions (run_id, method, target_month, prediction_kind, predicted_value, mae, model_params, is_best)
    VALUES (v_run, 'MOVING_AVERAGE', v_next, 'FORECAST', ROUND(v_ma, 2), v_mae_ma,
            'average of ' || TO_CHAR(ADD_MONTHS(v_m(n), 1 - v_win), 'YYYY-MM') || '..' || TO_CHAR(v_m(n), 'YYYY-MM'),
            CASE WHEN v_best = 'MOVING_AVERAGE' THEN 'Y' ELSE 'N' END);
    INSERT INTO predictions (run_id, method, target_month, prediction_kind, predicted_value, mae, model_params, is_best)
    VALUES (v_run, 'LINEAR_REGRESSION', v_next, 'FORECAST', ROUND(v_lr, 2), v_mae_lr,
            'y = ' || ROUND(v_int, 2) || ' + ' || ROUND(v_slope, 3) || ' * month_index (index ' || (n + 1) || ')',
            CASE WHEN v_best = 'LINEAR_REGRESSION' THEN 'Y' ELSE 'N' END);
    UPDATE prediction_runs SET best_method = v_best WHERE run_id = v_run;
    util_pkg.audit('FORECAST', 'PREDICTIONS', v_run, NULL,
                   'MA=' || ROUND(v_ma, 2) || ' (MAE ' || v_mae_ma || '); LR=' || ROUND(v_lr, 2)
                   || ' (MAE ' || v_mae_lr || '); best=' || v_best);
    -- 4. Use the forecast: warn Compliance Officers if next month looks unusually busy
    v_warn := raise_warning(v_run);
    RETURN v_run;
  EXCEPTION
    WHEN e_short_history THEN
      RAISE_APPLICATION_ERROR(-20004, 'Not enough complete months of complaint history (' || n || ') for a '
                                       || v_test || '-month back-test with a ' || v_win || '-month window');
  END run_forecast;

  PROCEDURE run_forecast_job IS
    v NUMBER;
  BEGIN
    v := run_forecast;
    COMMIT;
  END run_forecast_job;

  FUNCTION raise_warning(p_run_id IN NUMBER) RETURN NUMBER IS
    r        prediction_runs%ROWTYPE;
    v_pred   predictions.predicted_value%TYPE;
    v_mae    predictions.mae%TYPE;
    v_method predictions.method%TYPE;
    v_month  DATE;
    v_base   NUMBER;
    v_pct    NUMBER;
    v_limit  NUMBER := util_pkg.cfg('PRED_WARN_PCT_ABOVE');
    v_sev    forecast_warnings.severity%TYPE;
    v_seen   NUMBER;
    v_msg    VARCHAR2(500);
    v_id     NUMBER;
  BEGIN
    SELECT * INTO r FROM prediction_runs WHERE run_id = p_run_id;
    SELECT predicted_value, mae, method, target_month INTO v_pred, v_mae, v_method, v_month
      FROM predictions
     WHERE run_id = p_run_id AND prediction_kind = 'FORECAST' AND is_best = 'Y';
    -- "Usual month" = median of the complete months the run was trained on
    SELECT MEDIAN(complaints) INTO v_base
      FROM v_q6_monthly_complaints
     WHERE month_start BETWEEN r.first_month AND r.last_month;
    IF NVL(v_base, 0) = 0 THEN
      RETURN NULL;
    END IF;
    v_pct := ROUND((v_pred - v_base) / v_base * 100, 2);
    IF v_pct <= v_limit THEN
      RETURN NULL;                      -- forecast is within the normal range
    END IF;
    -- HIGH when even forecast minus its typical error is above the usual month
    v_sev := CASE WHEN v_pred - NVL(v_mae, 0) > v_base THEN 'HIGH' ELSE 'MEDIUM' END;
    -- Already acknowledged for this month at this severity or higher: do not repeat
    SELECT COUNT(*) INTO v_seen FROM forecast_warnings
     WHERE target_month = v_month AND warning_status = 'ACKNOWLEDGED'
       AND (severity = v_sev OR severity = 'HIGH');
    IF v_seen > 0 THEN
      RETURN NULL;
    END IF;
    v_msg := 'Complaints forecast for ' || TO_CHAR(v_month, 'Mon YYYY', 'NLS_DATE_LANGUAGE=ENGLISH') || ': about '
          || ROUND(v_pred) || ' (' || LOWER(REPLACE(v_method, '_', ' ')) || ', typical error +/- ' || ROUND(v_mae)
          || '). That is ' || ROUND(v_pct) || '% above the usual month (median ' || v_base || ' over '
          || r.months_used || ' complete months). Plan complaint-handling capacity so the Rule 2 and 3 deadlines are met.';
    UPDATE forecast_warnings SET warning_status = 'SUPERSEDED'
     WHERE target_month = v_month AND warning_status = 'OPEN';
    INSERT INTO forecast_warnings (run_id, target_month, method, predicted_value, mae, baseline_value,
                                   pct_above, severity, message)
    VALUES (p_run_id, v_month, v_method, v_pred, v_mae, v_base, v_pct, v_sev, v_msg)
    RETURNING warning_id INTO v_id;
    util_pkg.audit('FORECAST_WARNING', 'FORECAST_WARNINGS', v_id, NULL, v_msg);
    RETURN v_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20003, 'Forecast run ' || p_run_id || ' not found or has no best forecast');
  END raise_warning;

  PROCEDURE acknowledge_warning(p_actor_id IN NUMBER, p_warning_id IN NUMBER, p_note IN VARCHAR2) IS
    v_status forecast_warnings.warning_status%TYPE;
    e_not_open EXCEPTION;          -- local user-defined exception
  BEGIN
    security_pkg.require(p_actor_id, 'COMPLIANCE_OFFICER,ADMIN', 'ACK_FORECAST_WARNING');
    SELECT warning_status INTO v_status FROM forecast_warnings WHERE warning_id = p_warning_id FOR UPDATE;
    IF v_status <> 'OPEN' THEN
      RAISE e_not_open;
    END IF;
    UPDATE forecast_warnings
       SET warning_status = 'ACKNOWLEDGED', acknowledged_by = p_actor_id, acknowledged_at = SYSDATE,
           ack_note = SUBSTR(TRIM(p_note), 1, 300)
     WHERE warning_id = p_warning_id;
    util_pkg.audit('ACK_FORECAST_WARNING', 'FORECAST_WARNINGS', p_warning_id, 'OPEN', 'ACKNOWLEDGED', p_note);
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20003, 'Forecast warning ' || p_warning_id || ' not found');
    WHEN e_not_open THEN
      RAISE_APPLICATION_ERROR(-20004, 'Forecast warning ' || p_warning_id || ' is already ' || LOWER(v_status));
  END acknowledge_warning;
END prediction_pkg;
/

PROMPT 16_body_reporting_prediction.sql completed

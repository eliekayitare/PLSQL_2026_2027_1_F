-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/07_forecast_pkg.sql
-- Purpose: Predict next-period loss % and billed volume with two methods:
--          (A) 3-period moving average
--          (B) linear regression on the last 12 periods
--          Both methods are back-tested with MAE / MAPE and stored in
--          FORECAST_RUNS.  A trigger turns risky predictions into alerts.
-- ============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE wlg_forecast_pkg AS
    PROCEDURE run_all(
        p_actor_user_id      IN  NUMBER,
        p_target_period_code IN  VARCHAR2 DEFAULT NULL,
        p_zones_scored       OUT NUMBER,
        p_forecasts_written  OUT NUMBER,
        p_commit             IN  BOOLEAN DEFAULT TRUE
    );
END wlg_forecast_pkg;
/

CREATE OR REPLACE PACKAGE BODY wlg_forecast_pkg AS

    TYPE t_num_tab IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

    -- Average of the last p_k values ending at p_end
    FUNCTION moving_avg(p_tab IN t_num_tab,
                        p_end IN PLS_INTEGER,
                        p_k   IN PLS_INTEGER) RETURN NUMBER IS
        v_start PLS_INTEGER;
        v_sum   NUMBER := 0;
        v_cnt   PLS_INTEGER := 0;
    BEGIN
        v_start := GREATEST(1, p_end - p_k + 1);
        FOR i IN v_start .. p_end LOOP
            v_sum := v_sum + p_tab(i);
            v_cnt := v_cnt + 1;
        END LOOP;
        IF v_cnt = 0 THEN
            RETURN 0;
        END IF;
        RETURN v_sum / v_cnt;
    END moving_avg;

    -- Linear regression on a window ending at p_end; prediction for p_end+1
    FUNCTION regression_predict(p_tab    IN t_num_tab,
                                p_end    IN PLS_INTEGER,
                                p_window IN PLS_INTEGER) RETURN NUMBER IS
        v_start PLS_INTEGER;
        v_m     PLS_INTEGER;
        v_sx    NUMBER := 0;
        v_sy    NUMBER := 0;
        v_sxy   NUMBER := 0;
        v_sxx   NUMBER := 0;
        v_y     NUMBER;
        v_slope NUMBER;
        v_int   NUMBER;
    BEGIN
        v_start := GREATEST(1, p_end - p_window + 1);
        v_m     := p_end - v_start + 1;
        IF v_m < 3 THEN
            RETURN moving_avg(p_tab, p_end, 3);
        END IF;

        FOR j IN 1 .. v_m LOOP
            v_y   := p_tab(v_start + j - 1);
            v_sx  := v_sx  + j;
            v_sy  := v_sy  + v_y;
            v_sxy := v_sxy + j * v_y;
            v_sxx := v_sxx + j * j;
        END LOOP;

        IF (v_m * v_sxx - v_sx * v_sx) = 0 THEN
            RETURN moving_avg(p_tab, p_end, 3);
        END IF;

        v_slope := (v_m * v_sxy - v_sx * v_sy) / (v_m * v_sxx - v_sx * v_sx);
        v_int   := (v_sy - v_slope * v_sx) / v_m;
        RETURN v_int + v_slope * (v_m + 1);
    END regression_predict;

    FUNCTION clamp_pct(p_value IN NUMBER) RETURN NUMBER IS
    BEGIN
        RETURN ROUND(GREATEST(0, LEAST(NVL(p_value, 0), 100)), 2);
    END clamp_pct;

    PROCEDURE run_all(
        p_actor_user_id      IN  NUMBER,
        p_target_period_code IN  VARCHAR2 DEFAULT NULL,
        p_zones_scored       OUT NUMBER,
        p_forecasts_written  OUT NUMBER,
        p_commit             IN  BOOLEAN DEFAULT TRUE
    ) IS
        v_target_id     NUMBER;
        v_target_code   VARCHAR2(7);
        v_warn_pct      NUMBER;
        v_high_pct      NUMBER;
        v_zone_id       NUMBER;
        v_zone_code     VARCHAR2(40);
        v_loss          t_num_tab;
        v_billed        t_num_tab;
        v_n             PLS_INTEGER;

        v_pred_loss_ma  NUMBER;
        v_pred_bill_ma  NUMBER;
        v_pred_loss_lr  NUMBER;
        v_pred_bill_lr  NUMBER;

        v_mae_ma        NUMBER;
        v_mape_ma       NUMBER;
        v_mae_lr        NUMBER;
        v_mape_lr       NUMBER;
        v_err_sum       NUMBER;
        v_actual_sum    NUMBER;
        v_err_cnt       PLS_INTEGER;
        v_pred          NUMBER;
        v_actual        NUMBER;

        v_risk_ma       VARCHAR2(10);
        v_risk_lr       VARCHAR2(10);

        CURSOR c_zones(p_target_id NUMBER) IS
            SELECT z.zone_id, z.zone_code
              FROM water_zones z
             WHERE z.status = 'ACTIVE'
               AND (SELECT COUNT(*)
                      FROM water_records w
                     WHERE w.zone_id = z.zone_id
                       AND w.period_id < p_target_id) >= 8
             ORDER BY z.zone_code;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST');

        -- Target period: explicit code, otherwise the latest period (2016-01)
        IF p_target_period_code IS NULL THEN
            SELECT period_id, period_code
              INTO v_target_id, v_target_code
              FROM reporting_periods
             WHERE period_start_date = (SELECT MAX(period_start_date) FROM reporting_periods);
        ELSE
            SELECT period_id, period_code
              INTO v_target_id, v_target_code
              FROM reporting_periods
             WHERE period_code = p_target_period_code;
        END IF;

        v_warn_pct := wlg_core_pkg.get_param('FORECAST_WARN_PCT');
        v_high_pct := wlg_core_pkg.get_param('FORECAST_HIGH_RISK_PCT');

        p_zones_scored      := 0;
        p_forecasts_written := 0;

        FOR z IN c_zones(v_target_id) LOOP
            v_zone_id   := z.zone_id;
            v_zone_code := z.zone_code;

            SELECT loss_pct, billed_vol
              BULK COLLECT INTO v_loss, v_billed
              FROM (SELECT loss_pct, billed_vol
                      FROM water_records
                     WHERE zone_id  = v_zone_id
                       AND period_id < v_target_id
                     ORDER BY period_id);
            v_n := v_loss.COUNT;
            CONTINUE WHEN v_n < 8;

            p_zones_scored := p_zones_scored + 1;

            -- ---------------- Method A: moving average of last 3 ----------
            v_pred_loss_ma := clamp_pct(moving_avg(v_loss, v_n, 3));
            v_pred_bill_ma := ROUND(GREATEST(moving_avg(v_billed, v_n, 3), 0), 2);

            v_err_sum := 0;
            v_err_cnt := 0;
            FOR h IN GREATEST(4, v_n - 2) .. v_n LOOP
                v_pred   := moving_avg(v_loss, h - 1, 3);
                v_actual := v_loss(h);
                v_err_sum := v_err_sum + ABS(v_actual - v_pred);
                v_err_cnt := v_err_cnt + 1;
            END LOOP;
            v_mae_ma := CASE WHEN v_err_cnt > 0 THEN ROUND(v_err_sum / v_err_cnt, 4) END;

            v_err_sum := 0;
            v_actual_sum := 0;
            v_err_cnt := 0;
            FOR h IN GREATEST(4, v_n - 2) .. v_n LOOP
                v_pred   := moving_avg(v_loss, h - 1, 3);
                v_actual := v_loss(h);
                v_err_sum    := v_err_sum + ABS(v_actual - v_pred);
                v_actual_sum := v_actual_sum + ABS(v_actual);
                v_err_cnt := v_err_cnt + 1;
            END LOOP;
            v_mape_ma := CASE WHEN v_actual_sum > 0
                              THEN ROUND(v_err_sum / v_actual_sum * 100, 4) END;

            -- ---------------- Method B: linear regression (12) ------------
            v_pred_loss_lr := clamp_pct(regression_predict(v_loss, v_n, 12));
            v_pred_bill_lr := ROUND(GREATEST(regression_predict(v_billed, v_n, 12), 0), 2);

            v_err_sum := 0;
            v_err_cnt := 0;
            FOR h IN GREATEST(4, v_n - 2) .. v_n LOOP
                v_pred   := regression_predict(v_loss, h - 1, 12);
                v_actual := v_loss(h);
                v_err_sum := v_err_sum + ABS(v_actual - v_pred);
                v_err_cnt := v_err_cnt + 1;
            END LOOP;
            v_mae_lr := CASE WHEN v_err_cnt > 0 THEN ROUND(v_err_sum / v_err_cnt, 4) END;

            v_err_sum := 0;
            v_actual_sum := 0;
            v_err_cnt := 0;
            FOR h IN GREATEST(4, v_n - 2) .. v_n LOOP
                v_pred   := regression_predict(v_loss, h - 1, 12);
                v_actual := v_loss(h);
                v_err_sum    := v_err_sum + ABS(v_actual - v_pred);
                v_actual_sum := v_actual_sum + ABS(v_actual);
                v_err_cnt := v_err_cnt + 1;
            END LOOP;
            v_mape_lr := CASE WHEN v_actual_sum > 0
                              THEN ROUND(v_err_sum / v_actual_sum * 100, 4) END;

            -- ---------------- Risk flags -----------------------------------
            v_risk_ma := CASE
                            WHEN v_pred_loss_ma > v_high_pct THEN 'HIGH_RISK'
                            WHEN v_pred_loss_ma > v_warn_pct THEN 'WARNING'
                            ELSE 'NORMAL' END;
            v_risk_lr := CASE
                            WHEN v_pred_loss_lr > v_high_pct THEN 'HIGH_RISK'
                            WHEN v_pred_loss_lr > v_warn_pct THEN 'WARNING'
                            ELSE 'NORMAL' END;

            -- ---------------- Store / refresh both rows --------------------
            MERGE INTO forecast_runs f
            USING (SELECT v_zone_id      AS zone_id,
                          v_target_id    AS target_period_id,
                          'MOVING_AVG_3' AS method_name,
                          v_pred_loss_ma AS predicted_loss_pct,
                          v_pred_bill_ma AS predicted_billed_m3,
                          v_mae_ma       AS mae,
                          v_mape_ma      AS mape,
                          v_risk_ma      AS risk_flag
                     FROM dual) s
            ON (f.zone_id = s.zone_id
                AND f.target_period_id = s.target_period_id
                AND f.method_name = s.method_name)
            WHEN MATCHED THEN
                UPDATE SET f.predicted_loss_pct  = s.predicted_loss_pct,
                           f.predicted_billed_m3 = s.predicted_billed_m3,
                           f.mae                 = s.mae,
                           f.mape                = s.mape,
                           f.risk_flag           = s.risk_flag,
                           f.created_at          = SYSTIMESTAMP
            WHEN NOT MATCHED THEN
                INSERT (zone_id, target_period_id, method_name, predicted_loss_pct,
                        predicted_billed_m3, mae, mape, risk_flag)
                VALUES (s.zone_id, s.target_period_id, s.method_name, s.predicted_loss_pct,
                        s.predicted_billed_m3, s.mae, s.mape, s.risk_flag);

            MERGE INTO forecast_runs f
            USING (SELECT v_zone_id      AS zone_id,
                          v_target_id    AS target_period_id,
                          'LINEAR_REGRESSION' AS method_name,
                          v_pred_loss_lr AS predicted_loss_pct,
                          v_pred_bill_lr AS predicted_billed_m3,
                          v_mae_lr       AS mae,
                          v_mape_lr      AS mape,
                          v_risk_lr      AS risk_flag
                     FROM dual) s
            ON (f.zone_id = s.zone_id
                AND f.target_period_id = s.target_period_id
                AND f.method_name = s.method_name)
            WHEN MATCHED THEN
                UPDATE SET f.predicted_loss_pct  = s.predicted_loss_pct,
                           f.predicted_billed_m3 = s.predicted_billed_m3,
                           f.mae                 = s.mae,
                           f.mape                = s.mape,
                           f.risk_flag           = s.risk_flag,
                           f.created_at          = SYSTIMESTAMP
            WHEN NOT MATCHED THEN
                INSERT (zone_id, target_period_id, method_name, predicted_loss_pct,
                        predicted_billed_m3, mae, mape, risk_flag)
                VALUES (s.zone_id, s.target_period_id, s.method_name, s.predicted_loss_pct,
                        s.predicted_billed_m3, s.mae, s.mape, s.risk_flag);

            p_forecasts_written := p_forecasts_written + 2;
        END LOOP;

        wlg_core_pkg.log_audit(
            p_user_id   => p_actor_user_id,
            p_action    => 'FORECAST_RUN',
            p_table     => 'FORECAST_RUNS',
            p_key       => v_target_code,
            p_old_value => 'Previous forecasts',
            p_new_value => 'zones=' || p_zones_scored ||
                           ', rows=' || p_forecasts_written ||
                           ', target=' || v_target_code
        );

        IF p_commit THEN
            COMMIT;
        END IF;
    END run_all;

END wlg_forecast_pkg;
/

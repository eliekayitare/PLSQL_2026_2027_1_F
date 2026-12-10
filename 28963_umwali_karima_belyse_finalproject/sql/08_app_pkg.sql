-- ============================================================================
-- WaterLossGuard - Non-Revenue Water & Leak-Risk Monitor
-- INSY 8311 Database Development with PL/SQL
-- Student: Umwali Karima Belyse (28963)
-- File:    sql/08_app_pkg.sql
-- Purpose: OPTION B interface. One procedure per user action, callable from
--          VS Code / SQL*Plus / SQL Developer.  Every procedure checks the
--          caller's role and prints clear DBMS_OUTPUT results.
-- ============================================================================

SET DEFINE OFF
SET SERVEROUTPUT ON

CREATE OR REPLACE PACKAGE wlg_app_pkg AS
    PROCEDURE show_users(p_actor_user_id IN NUMBER);
    PROCEDURE show_my_access(p_actor_user_id IN NUMBER);

    PROCEDURE run_etl(p_actor_user_id IN NUMBER,
                      p_batch_id      IN VARCHAR2);
    PROCEDURE show_batch_report(p_actor_user_id IN NUMBER,
                                p_batch_id      IN VARCHAR2);

    PROCEDURE show_kpis(p_actor_user_id IN NUMBER,
                        p_top_n         IN NUMBER DEFAULT 10);
    PROCEDURE show_zone_trend(p_actor_user_id IN NUMBER,
                              p_zone_code     IN VARCHAR2,
                              p_periods       IN NUMBER DEFAULT 12);

    PROCEDURE show_active_alerts(p_actor_user_id IN NUMBER,
                                 p_top_n         IN NUMBER DEFAULT 20);
    PROCEDURE start_inspection(p_actor_user_id IN NUMBER,
                               p_alert_id      IN NUMBER,
                               p_note          IN VARCHAR2 DEFAULT NULL);
    PROCEDURE complete_inspection(p_actor_user_id IN NUMBER,
                                  p_alert_id      IN NUMBER,
                                  p_findings      IN VARCHAR2,
                                  p_action_taken  IN VARCHAR2);
    PROCEDURE dismiss_alert(p_actor_user_id IN NUMBER,
                            p_alert_id      IN NUMBER,
                            p_reason        IN VARCHAR2);

    PROCEDURE run_forecasts(p_actor_user_id IN NUMBER);
    PROCEDURE show_forecasts(p_actor_user_id IN NUMBER,
                             p_top_n         IN NUMBER DEFAULT 15);

    PROCEDURE show_answers(p_actor_user_id IN NUMBER);
END wlg_app_pkg;
/

CREATE OR REPLACE PACKAGE BODY wlg_app_pkg AS

    PROCEDURE line(p_text IN VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE(p_text);
    END line;

    PROCEDURE banner(p_title IN VARCHAR2) IS
    BEGIN
        DBMS_OUTPUT.PUT_LINE('==================================================================');
        DBMS_OUTPUT.PUT_LINE(p_title);
        DBMS_OUTPUT.PUT_LINE('==================================================================');
    END banner;

    -- -----------------------------------------------------------------------
    -- ADMIN: user administration view
    -- -----------------------------------------------------------------------
    PROCEDURE show_users(p_actor_user_id IN NUMBER) IS
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN');
        banner('SYSTEM USERS');
        DBMS_OUTPUT.PUT_LINE(RPAD('ID',6) || RPAD('USERNAME',22) ||
                             RPAD('ROLE',16) || 'STATUS');
        DBMS_OUTPUT.PUT_LINE(RPAD('-',6,'-') || RPAD('-',22,'-') ||
                             RPAD('-',16,'-') || '------');
        FOR r IN (SELECT u.user_id, u.username, r.role_code, u.account_status
                    FROM sys_users u JOIN sys_roles r ON r.role_id = u.role_id
                   ORDER BY u.user_id) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.user_id, 6) || RPAD(r.username, 22) ||
                                 RPAD(r.role_code, 16) || r.account_status);
        END LOOP;
    END show_users;

    -- -----------------------------------------------------------------------
    -- Any active user: show what the caller is allowed to do
    -- -----------------------------------------------------------------------
    PROCEDURE show_my_access(p_actor_user_id IN NUMBER) IS
        v_user sys_users.username%TYPE;
        v_role sys_roles.role_code%TYPE;
        v_status sys_users.account_status%TYPE;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST,FIELD_OFFICER');
        SELECT u.username, r.role_code, u.account_status
          INTO v_user, v_role, v_status
          FROM sys_users u JOIN sys_roles r ON r.role_id = u.role_id
         WHERE u.user_id = p_actor_user_id;

        banner('ACCESS CHECK');
        DBMS_OUTPUT.PUT_LINE('User   : ' || v_user || ' (' || v_status || ')');
        DBMS_OUTPUT.PUT_LINE('Role   : ' || v_role);
        DBMS_OUTPUT.PUT_LINE('Allowed: ' ||
            CASE v_role
                WHEN 'ADMIN' THEN 'ETL, users, alerts, forecasts, all reports'
                WHEN 'ANALYST' THEN 'KPIs, trends, forecasts, answers'
                ELSE 'active alerts, inspections, alert resolution'
            END);
    END show_my_access;

    -- -----------------------------------------------------------------------
    -- ADMIN: run the PL/SQL ETL for a batch already loaded into staging
    -- -----------------------------------------------------------------------
    PROCEDURE run_etl(p_actor_user_id IN NUMBER,
                      p_batch_id      IN VARCHAR2) IS
        v_read     NUMBER;
        v_loaded   NUMBER;
        v_rejected NUMBER;
        v_records  NUMBER;
        v_pending  NUMBER;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN');
        banner('RUN ETL BATCH ' || p_batch_id);

        SELECT COUNT(*) INTO v_pending
          FROM stg_aguah_raw
         WHERE batch_id = p_batch_id
           AND load_status = 'PENDING';

        IF v_pending = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No PENDING staging rows for this batch.');
            DBMS_OUTPUT.PUT_LINE('The batch was already processed; run show_batch_report for details.');
            RETURN;
        END IF;

        wlg_etl_pkg.run_batch(p_actor_user_id, p_batch_id,
                              v_read, v_loaded, v_rejected, v_records, TRUE);
        DBMS_OUTPUT.PUT_LINE('Rows read from staging : ' || v_read);
        DBMS_OUTPUT.PUT_LINE('Rows clean (loaded)    : ' || v_loaded);
        DBMS_OUTPUT.PUT_LINE('Rows rejected          : ' || v_rejected);
        DBMS_OUTPUT.PUT_LINE('Zone-period records    : ' || v_records);
        DBMS_OUTPUT.PUT_LINE('Batch committed. Run show_batch_report for details.');
    END run_etl;

    -- -----------------------------------------------------------------------
    -- Any role: loaded vs rejected report and top rejection reasons
    -- -----------------------------------------------------------------------
    PROCEDURE show_batch_report(p_actor_user_id IN NUMBER,
                                p_batch_id      IN VARCHAR2) IS
        v_found BOOLEAN := FALSE;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST,FIELD_OFFICER');
        banner('ETL QUALITY REPORT - ' || p_batch_id);

        FOR r IN (SELECT * FROM vw_etl_batch_summary WHERE batch_id = p_batch_id) LOOP
            v_found := TRUE;
            DBMS_OUTPUT.PUT_LINE('Source        : ' || r.source_name);
            DBMS_OUTPUT.PUT_LINE('Status        : ' || r.status);
            DBMS_OUTPUT.PUT_LINE('Rows read     : ' || r.rows_read);
            DBMS_OUTPUT.PUT_LINE('Rows loaded   : ' || r.rows_loaded || ' (' || r.loaded_pct || '%)');
            DBMS_OUTPUT.PUT_LINE('Rows rejected : ' || r.rows_rejected);
            DBMS_OUTPUT.PUT_LINE('Run by        : ' || r.run_by);
            DBMS_OUTPUT.PUT_LINE('Finished at   : ' || TO_CHAR(r.finished_at, 'YYYY-MM-DD HH24:MI:SS'));
        END LOOP;

        IF NOT v_found THEN
            DBMS_OUTPUT.PUT_LINE('No batch found with id ' || p_batch_id);
            RETURN;
        END IF;

        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('TOP REJECTION REASONS');
        DBMS_OUTPUT.PUT_LINE(RPAD('CODE',26) || RPAD('COUNT',10) || 'REASON');
        FOR r IN (SELECT reject_code, rejected_rows, reject_reason
                    FROM vw_rejection_reasons
                   WHERE batch_id = p_batch_id
                   ORDER BY rejected_rows DESC) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.reject_code, 26) || RPAD(r.rejected_rows, 10) ||
                                 SUBSTR(r.reject_reason, 1, 90));
        END LOOP;
    END show_batch_report;

    -- -----------------------------------------------------------------------
    -- ANALYST/ADMIN: worst zones by average loss
    -- -----------------------------------------------------------------------
    PROCEDURE show_kpis(p_actor_user_id IN NUMBER,
                        p_top_n         IN NUMBER DEFAULT 10) IS
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST');
        banner('TOP ' || p_top_n || ' ZONES BY AVERAGE LOSS %');
        DBMS_OUTPUT.PUT_LINE(RPAD('ZONE',34) || RPAD('PER',5) || RPAD('AVG%',8) ||
                             RPAD('MAX%',8) || RPAD('LOSS m3',14) || 'ALERTS');
        DBMS_OUTPUT.PUT_LINE(RPAD('-',34,'-') || RPAD('-',5,'-') || RPAD('-',8,'-') ||
                             RPAD('-',8,'-') || RPAD('-',14,'-') || '------');
        FOR r IN (SELECT zone_code, periods_observed, avg_loss_pct, max_loss_pct,
                         total_loss_m3, active_alert_count
                    FROM vw_zone_kpis
                   ORDER BY avg_loss_pct DESC
                   FETCH FIRST p_top_n ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(SUBSTR(r.zone_code,1,33), 34) ||
                                 RPAD(r.periods_observed, 5) ||
                                 RPAD(r.avg_loss_pct, 8) ||
                                 RPAD(r.max_loss_pct, 8) ||
                                 RPAD(r.total_loss_m3, 14) ||
                                 r.active_alert_count);
        END LOOP;
    END show_kpis;

    -- -----------------------------------------------------------------------
    -- ANALYST/ADMIN: 12-month trend for one zone
    -- -----------------------------------------------------------------------
    PROCEDURE show_zone_trend(p_actor_user_id IN NUMBER,
                              p_zone_code     IN VARCHAR2,
                              p_periods       IN NUMBER DEFAULT 12) IS
        v_rows NUMBER := 0;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST');
        banner('TREND - ' || p_zone_code);
        DBMS_OUTPUT.PUT_LINE(RPAD('PERIOD',9) || RPAD('BILLED',14) ||
                             RPAD('SUPPLIED',14) || RPAD('LOSS',14) || 'LOSS%');
        FOR r IN (SELECT period_code, billed_vol, supplied_vol, loss_vol, loss_pct
                    FROM (SELECT * FROM vw_zone_period_loss
                           WHERE zone_code = p_zone_code
                           ORDER BY period_code DESC)
                   WHERE ROWNUM <= p_periods
                   ORDER BY period_code) LOOP
            v_rows := v_rows + 1;
            DBMS_OUTPUT.PUT_LINE(RPAD(r.period_code, 9) || RPAD(r.billed_vol, 14) ||
                                 RPAD(r.supplied_vol, 14) || RPAD(r.loss_vol, 14) ||
                                 r.loss_pct);
        END LOOP;
        IF v_rows = 0 THEN
            DBMS_OUTPUT.PUT_LINE('No data for zone ' || p_zone_code);
        END IF;
    END show_zone_trend;

    -- -----------------------------------------------------------------------
    -- ALL ROLES: active alerts
    -- -----------------------------------------------------------------------
    PROCEDURE show_active_alerts(p_actor_user_id IN NUMBER,
                                 p_top_n         IN NUMBER DEFAULT 20) IS
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST,FIELD_OFFICER');
        banner('ACTIVE LEAK / ANOMALY ALERTS (top ' || p_top_n || ')');
        DBMS_OUTPUT.PUT_LINE(RPAD('ID',6) || RPAD('ZONE',30) || RPAD('PERIOD',9) ||
                             RPAD('TYPE',15) || RPAD('SEV',10) || RPAD('STATUS',14) ||
                             RPAD('AGE(d)',8) || 'MESSAGE');
        FOR r IN (SELECT alert_id, zone_code, period_code, alert_type, severity,
                         alert_status, age_days, alert_message
                    FROM vw_active_alerts
                   ORDER BY CASE severity WHEN 'CRITICAL' THEN 1 WHEN 'HIGH' THEN 2
                                          WHEN 'MEDIUM' THEN 3 ELSE 4 END,
                            age_days DESC
                   FETCH FIRST p_top_n ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.alert_id, 6) || RPAD(SUBSTR(r.zone_code,1,29), 30) ||
                                 RPAD(r.period_code, 9) || RPAD(r.alert_type, 15) ||
                                 RPAD(r.severity, 10) || RPAD(r.alert_status, 14) ||
                                 RPAD(r.age_days, 8) || SUBSTR(r.alert_message, 1, 70));
        END LOOP;
    END show_active_alerts;

    -- -----------------------------------------------------------------------
    -- FIELD_OFFICER/ADMIN: start an inspection
    -- -----------------------------------------------------------------------
    PROCEDURE start_inspection(p_actor_user_id IN NUMBER,
                               p_alert_id      IN NUMBER,
                               p_note          IN VARCHAR2 DEFAULT NULL) IS
        v_zone_id NUMBER;
        v_status  VARCHAR2(20);
        v_ins_id  NUMBER;
        v_cnt     NUMBER;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,FIELD_OFFICER');

        BEGIN
            SELECT zone_id, alert_status
              INTO v_zone_id, v_status
              FROM leak_alerts
             WHERE alert_id = p_alert_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20006,
                    'Alert ' || p_alert_id || ' does not exist.');
        END;

        IF v_status IN ('RESOLVED','DISMISSED') THEN
            RAISE_APPLICATION_ERROR(-20006,
                'Alert ' || p_alert_id || ' is already ' || v_status ||
                ' and cannot be inspected again.');
        END IF;

        SELECT COUNT(*) INTO v_cnt
          FROM field_inspections
         WHERE alert_id = p_alert_id
           AND status IN ('SCHEDULED','IN_PROGRESS');

        IF v_cnt > 0 THEN
            SELECT MAX(inspection_id) INTO v_ins_id
              FROM field_inspections
             WHERE alert_id = p_alert_id AND status IN ('SCHEDULED','IN_PROGRESS');
            UPDATE field_inspections
               SET status = 'IN_PROGRESS',
                   officer_user_id = p_actor_user_id,
                   findings = NVL(p_note, findings)
             WHERE inspection_id = v_ins_id;
        ELSE
            INSERT INTO field_inspections
                   (alert_id, zone_id, officer_user_id, findings, status)
            VALUES (p_alert_id, v_zone_id, p_actor_user_id, p_note, 'IN_PROGRESS')
            RETURNING inspection_id INTO v_ins_id;
        END IF;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Inspection ' || v_ins_id || ' started for alert ' ||
                             p_alert_id || '. Alert status is now IN_PROGRESS.');
    END start_inspection;

    -- -----------------------------------------------------------------------
    -- FIELD_OFFICER/ADMIN: complete an inspection (trigger resolves alert)
    -- -----------------------------------------------------------------------
    PROCEDURE complete_inspection(p_actor_user_id IN NUMBER,
                                  p_alert_id      IN NUMBER,
                                  p_findings      IN VARCHAR2,
                                  p_action_taken  IN VARCHAR2) IS
        v_zone_id NUMBER;
        v_status  VARCHAR2(20);
        v_ins_id  NUMBER;
        v_cnt     NUMBER;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,FIELD_OFFICER');

        IF TRIM(p_findings) IS NULL OR TRIM(p_action_taken) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20006,
                'Both findings and action_taken are required to complete an inspection.');
        END IF;

        BEGIN
            SELECT zone_id, alert_status
              INTO v_zone_id, v_status
              FROM leak_alerts
             WHERE alert_id = p_alert_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20006,
                    'Alert ' || p_alert_id || ' does not exist.');
        END;

        IF v_status = 'DISMISSED' THEN
            RAISE_APPLICATION_ERROR(-20006,
                'Alert ' || p_alert_id || ' was dismissed and cannot be completed.');
        END IF;

        SELECT COUNT(*) INTO v_cnt
          FROM field_inspections
         WHERE alert_id = p_alert_id;

        IF v_cnt > 0 THEN
            SELECT MAX(inspection_id) INTO v_ins_id
              FROM field_inspections
             WHERE alert_id = p_alert_id;
            UPDATE field_inspections
               SET officer_user_id = p_actor_user_id,
                   findings        = p_findings,
                   action_taken    = p_action_taken,
                   status          = 'COMPLETED',
                   inspected_at    = SYSTIMESTAMP
             WHERE inspection_id = v_ins_id;
        ELSE
            INSERT INTO field_inspections
                   (alert_id, zone_id, officer_user_id, findings, action_taken,
                    status, inspected_at)
            VALUES (p_alert_id, v_zone_id, p_actor_user_id, p_findings,
                    p_action_taken, 'COMPLETED', SYSTIMESTAMP)
            RETURNING inspection_id INTO v_ins_id;
        END IF;

        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Inspection ' || v_ins_id || ' completed for alert ' ||
                             p_alert_id || '. The alert was resolved automatically.');
    END complete_inspection;

    -- -----------------------------------------------------------------------
    -- FIELD_OFFICER/ADMIN: dismiss a false alarm
    -- -----------------------------------------------------------------------
    PROCEDURE dismiss_alert(p_actor_user_id IN NUMBER,
                            p_alert_id      IN NUMBER,
                            p_reason        IN VARCHAR2) IS
        v_old VARCHAR2(100);
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,FIELD_OFFICER');

        IF TRIM(p_reason) IS NULL THEN
            RAISE_APPLICATION_ERROR(-20006,
                'A dismissal reason is required.');
        END IF;

        BEGIN
            SELECT alert_status INTO v_old
              FROM leak_alerts
             WHERE alert_id = p_alert_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20006,
                    'Alert ' || p_alert_id || ' does not exist.');
        END;

        IF v_old IN ('RESOLVED','DISMISSED') THEN
            RAISE_APPLICATION_ERROR(-20006,
                'Alert ' || p_alert_id || ' is already ' || v_old || '.');
        END IF;

        UPDATE leak_alerts
           SET alert_status = 'DISMISSED',
               resolved_by  = p_actor_user_id,
               resolved_at  = SYSTIMESTAMP
         WHERE alert_id = p_alert_id;

        wlg_core_pkg.log_audit(p_actor_user_id, 'ALERT_DISMISSED', 'LEAK_ALERTS',
                               TO_CHAR(p_alert_id), 'status=' || v_old,
                               'status=DISMISSED, reason=' || SUBSTR(p_reason, 1, 200));
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('Alert ' || p_alert_id || ' dismissed. Reason: ' || p_reason);
    END dismiss_alert;

    -- -----------------------------------------------------------------------
    -- ANALYST/ADMIN: run both forecasting models
    -- -----------------------------------------------------------------------
    PROCEDURE run_forecasts(p_actor_user_id IN NUMBER) IS
        v_zones NUMBER;
        v_rows  NUMBER;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST');
        banner('RUN TWO-MODEL FORECAST');
        wlg_forecast_pkg.run_all(p_actor_user_id, NULL, v_zones, v_rows, TRUE);
        DBMS_OUTPUT.PUT_LINE('Zones scored      : ' || v_zones);
        DBMS_OUTPUT.PUT_LINE('Forecast rows     : ' || v_rows || ' (2 methods per zone)');
        DBMS_OUTPUT.PUT_LINE('Risky predictions automatically created FORECAST_RISK alerts.');
    END run_forecasts;

    -- -----------------------------------------------------------------------
    -- ANALYST/ADMIN: compare both methods and show risk
    -- -----------------------------------------------------------------------
    PROCEDURE show_forecasts(p_actor_user_id IN NUMBER,
                             p_top_n         IN NUMBER DEFAULT 15) IS
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST');
        banner('FORECAST COMPARISON - NEXT PERIOD');
        DBMS_OUTPUT.PUT_LINE(RPAD('ZONE',32) || RPAD('PERIOD',9) ||
                             RPAD('METHOD',20) || RPAD('LOSS%',8) ||
                             RPAD('BILLED m3',14) || RPAD('MAE',9) || 'RISK');
        FOR r IN (SELECT zone_code, target_period, method_name, predicted_loss_pct,
                         predicted_billed_m3, mae, risk_flag
                    FROM vw_forecast_comparison
                   WHERE target_period = (SELECT MAX(period_code) FROM reporting_periods)
                   ORDER BY predicted_loss_pct DESC, zone_code, method_name
                   FETCH FIRST p_top_n ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(SUBSTR(r.zone_code,1,31), 32) ||
                                 RPAD(r.target_period, 9) ||
                                 RPAD(r.method_name, 20) ||
                                 RPAD(r.predicted_loss_pct, 8) ||
                                 RPAD(r.predicted_billed_m3, 14) ||
                                 RPAD(r.mae, 9) || r.risk_flag);
        END LOOP;
    END show_forecasts;

    -- -----------------------------------------------------------------------
    -- ANALYST/ADMIN: the five proposal questions answered inside PL/SQL
    -- -----------------------------------------------------------------------
    PROCEDURE show_answers(p_actor_user_id IN NUMBER) IS
        v_cnt NUMBER;
    BEGIN
        wlg_core_pkg.assert_access(p_actor_user_id, 'ADMIN,ANALYST');

        banner('Q1. ZONES/PERIODS WITH THE HIGHEST LOSS VOLUME AND LOSS %');
        DBMS_OUTPUT.PUT_LINE(RPAD('ZONE',32) || RPAD('PERIOD',9) ||
                             RPAD('LOSS m3',14) || RPAD('LOSS%',8) || 'STATUS');
        FOR r IN (SELECT zone_code, period_code, loss_vol, loss_pct, threshold_status
                    FROM vw_zone_period_loss
                   ORDER BY loss_vol DESC
                   FETCH FIRST 10 ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(SUBSTR(r.zone_code,1,31), 32) ||
                                 RPAD(r.period_code, 9) || RPAD(r.loss_vol, 14) ||
                                 RPAD(r.loss_pct, 8) || r.threshold_status);
        END LOOP;

        banner('Q2. WHERE AND WHEN HIGH-LOSS / SUDDEN-DROP ALERTS OCCUR');
        DBMS_OUTPUT.PUT_LINE(RPAD('ZONE',32) || RPAD('TYPE',15) ||
                             RPAD('COUNT',8) || RPAD('FIRST',9) || 'LAST');
        FOR r IN (SELECT z.zone_code, a.alert_type, COUNT(*) AS cnt,
                         MIN(p.period_code) AS first_period,
                         MAX(p.period_code) AS last_period
                    FROM leak_alerts a
                    JOIN water_zones z       ON z.zone_id  = a.zone_id
                    JOIN reporting_periods p ON p.period_id = a.period_id
                   WHERE a.alert_type IN ('HIGH_LOSS','SUDDEN_DROP')
                   GROUP BY z.zone_code, a.alert_type
                   ORDER BY cnt DESC
                   FETCH FIRST 10 ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(SUBSTR(r.zone_code,1,31), 32) ||
                                 RPAD(r.alert_type, 15) || RPAD(r.cnt, 8) ||
                                 RPAD(r.first_period, 9) || r.last_period);
        END LOOP;

        banner('Q3. SUPPLY, CONSUMPTION AND LOSS - LAST 12 PERIODS');
        DBMS_OUTPUT.PUT_LINE(RPAD('PERIOD',9) || RPAD('BILLED m3',14) ||
                             RPAD('SUPPLIED m3',15) || RPAD('LOSS m3',14) || 'LOSS%');
        FOR r IN (SELECT period_code, billed_m3, supplied_m3, loss_m3, loss_pct
                    FROM (SELECT * FROM vw_monthly_overview ORDER BY period_code DESC)
                   WHERE ROWNUM <= 12
                   ORDER BY period_code) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.period_code, 9) || RPAD(r.billed_m3, 14) ||
                                 RPAD(r.supplied_m3, 15) || RPAD(r.loss_m3, 14) ||
                                 r.loss_pct);
        END LOOP;

        banner('Q4. ETL LOADED vs REJECTED AND TOP REASONS');
        DBMS_OUTPUT.PUT_LINE(RPAD('BATCH',26) || RPAD('READ',10) ||
                             RPAD('LOADED',10) || RPAD('REJECTED',10) || 'STATUS');
        FOR r IN (SELECT batch_id, rows_read, rows_loaded, rows_rejected, status
                    FROM vw_etl_batch_summary ORDER BY started_at DESC) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.batch_id, 26) || RPAD(r.rows_read, 10) ||
                                 RPAD(r.rows_loaded, 10) || RPAD(r.rows_rejected, 10) ||
                                 r.status);
        END LOOP;
        DBMS_OUTPUT.PUT_LINE('');
        FOR r IN (SELECT reject_code, SUM(rejected_rows) AS cnt
                    FROM vw_rejection_reasons
                   GROUP BY reject_code ORDER BY cnt DESC) LOOP
            DBMS_OUTPUT.PUT_LINE('  ' || RPAD(r.reject_code, 26) || r.cnt || ' rows');
        END LOOP;

        banner('Q5. TWO-MODEL FORECAST AND ZONES AT RISK');
        DBMS_OUTPUT.PUT_LINE(RPAD('ZONE',32) || RPAD('METHOD',20) ||
                             RPAD('PRED LOSS%',12) || RPAD('MAE',9) || 'RISK');
        FOR r IN (SELECT zone_code, method_name, predicted_loss_pct, mae, risk_flag
                    FROM vw_forecast_comparison
                   WHERE target_period = (SELECT MAX(period_code) FROM reporting_periods)
                   ORDER BY predicted_loss_pct DESC
                   FETCH FIRST 10 ROWS ONLY) LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(SUBSTR(r.zone_code,1,31), 32) ||
                                 RPAD(r.method_name, 20) || RPAD(r.predicted_loss_pct, 12) ||
                                 RPAD(r.mae, 9) || r.risk_flag);
        END LOOP;

        SELECT COUNT(DISTINCT zone_id) INTO v_cnt
          FROM forecast_runs
         WHERE risk_flag = 'HIGH_RISK';
        DBMS_OUTPUT.PUT_LINE('');
        DBMS_OUTPUT.PUT_LINE('Zones predicted HIGH_RISK by at least one method: ' || v_cnt);
    END show_answers;

END wlg_app_pkg;
/

-- =====================================================================
-- 15_interface.sql   (run as CLIMATE_DEV)   SAFE TO RE-RUN
-- INTERFACE: Interactive PL/SQL Operational Dashboard and Menu Package (pkg_cli)
-- =====================================================================
SET DEFINE OFF;
SET SERVEROUTPUT ON SIZE UNLIMITED;

CREATE OR REPLACE PACKAGE pkg_cli AS
  PROCEDURE help_menu;
  PROCEDURE show_dashboard;
  PROCEDURE list_open_alerts(p_limit IN NUMBER DEFAULT 15);
  PROCEDURE acknowledge_alert(p_user_id IN NUMBER, p_alert_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE resolve_alert(p_user_id IN NUMBER, p_alert_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL);
  PROCEDURE create_and_publish_advisory(
    p_user_id      IN NUMBER,
    p_alert_id     IN NUMBER,
    p_message_text IN VARCHAR2
  );
  PROCEDURE show_forecast_summary(p_limit IN NUMBER DEFAULT 10);
END pkg_cli;
/

CREATE OR REPLACE PACKAGE BODY pkg_cli AS

  PROCEDURE line(p_char IN VARCHAR2 DEFAULT '=', p_len IN NUMBER DEFAULT 74) IS
  BEGIN
    DBMS_OUTPUT.PUT_LINE(RPAD(p_char, p_len, p_char));
  END line;

  PROCEDURE help_menu IS
  BEGIN
    line('=');
    DBMS_OUTPUT.PUT_LINE('  RWANDA COFFEE AND TEA CLIMATE ADVISOR - PL/SQL OPERATOR INTERFACE');
    line('=');
    DBMS_OUTPUT.PUT_LINE('Run SET SERVEROUTPUT ON SIZE UNLIMITED first, then call (with F5):');
    DBMS_OUTPUT.PUT_LINE('  1. EXEC pkg_cli.show_dashboard;');
    DBMS_OUTPUT.PUT_LINE('  2. EXEC pkg_cli.list_open_alerts(10);');
    DBMS_OUTPUT.PUT_LINE('  3. EXEC pkg_cli.acknowledge_alert(3, <alert_id>, ''Called coop lead'');');
    DBMS_OUTPUT.PUT_LINE('  4. EXEC pkg_cli.resolve_alert(2, <alert_id>, ''Shade/mulch verified'');');
    DBMS_OUTPUT.PUT_LINE('  5. EXEC pkg_cli.create_and_publish_advisory(2, <alert_id>, ''Irrigate and mulch'');');
    DBMS_OUTPUT.PUT_LINE('  6. EXEC pkg_cli.show_forecast_summary(10);');
    line('=');
  END help_menu;

  PROCEDURE show_dashboard IS
    v_sites       NUMBER;
    v_weather     NUMBER;
    v_rejected    NUMBER;
    v_open_crit   NUMBER;
    v_open_warn   NUMBER;
    v_open_watch  NUMBER;
    v_open_tasks  NUMBER;
    v_pub_adv     NUMBER;
    v_pred_rows   NUMBER;
    v_target_dt   DATE;
  BEGIN
    SELECT COUNT(*) INTO v_sites      FROM sites;
    SELECT COUNT(*) INTO v_weather    FROM weather_daily;
    SELECT COUNT(*) INTO v_rejected   FROM rejected_rows;
    SELECT COUNT(*) INTO v_open_crit  FROM alerts WHERE status <> 'RESOLVED' AND severity = 'CRITICAL';
    SELECT COUNT(*) INTO v_open_warn  FROM alerts WHERE status <> 'RESOLVED' AND severity = 'WARNING';
    SELECT COUNT(*) INTO v_open_watch FROM alerts WHERE status <> 'RESOLVED' AND severity = 'WATCH';
    SELECT COUNT(*) INTO v_open_tasks FROM contact_tasks WHERE status = 'OPEN';
    SELECT COUNT(*) INTO v_pub_adv    FROM advisories WHERE status = 'PUBLISHED';
    SELECT COUNT(*), MAX(target_date) INTO v_pred_rows, v_target_dt FROM predictions;

    line('=');
    DBMS_OUTPUT.PUT_LINE('  RWANDA CLIMATE ADVISOR - SYSTEM STATUS DASHBOARD');
    line('=');
    DBMS_OUTPUT.PUT_LINE(RPAD('Monitored Sites (Coffee and Tea):', 42) || v_sites);
    DBMS_OUTPUT.PUT_LINE(RPAD('Clean Daily Weather Records:', 42)       || v_weather);
    DBMS_OUTPUT.PUT_LINE(RPAD('Quarantined Dirty Rows (Audit):', 42)    || v_rejected);
    line('-');
    DBMS_OUTPUT.PUT_LINE('OPEN ALERTS QUEUE:');
    DBMS_OUTPUT.PUT_LINE('  CRITICAL : ' || v_open_crit ||
                         '   |   WARNING : ' || v_open_warn ||
                         '   |   WATCH : ' || v_open_watch);
    DBMS_OUTPUT.PUT_LINE(RPAD('Open Cooperative Phone Tasks:', 42)       || v_open_tasks);
    DBMS_OUTPUT.PUT_LINE(RPAD('Published Agronomist Advisories:', 42)    || v_pub_adv);
    line('-');
    DBMS_OUTPUT.PUT_LINE(RPAD('Stored Forecast Rows:', 42) || v_pred_rows ||
                         CASE WHEN v_target_dt IS NOT NULL
                              THEN ' (Week of ' || TO_CHAR(v_target_dt, 'YYYY-MM-DD') || ')'
                              ELSE '' END);
    FOR b IN (SELECT variable, method, mean_abs_error FROM v_best_method ORDER BY variable) LOOP
      DBMS_OUTPUT.PUT_LINE('  Winning Model [' || RPAD(b.variable, 8) || ']: ' ||
                           RPAD(b.method, 13) || ' (MAE = ' || b.mean_abs_error || ')');
    END LOOP;
    line('=');
  END show_dashboard;

  PROCEDURE list_open_alerts(p_limit IN NUMBER DEFAULT 15) IS
    v_cnt NUMBER := 0;
  BEGIN
    line('=');
    DBMS_OUTPUT.PUT_LINE('  OPEN ALERTS (NEW / ACKNOWLEDGED)');
    line('-');
    DBMS_OUTPUT.PUT_LINE(
      RPAD('ID', 6) || RPAD('SITE', 9) || RPAD('SOURCE', 11) ||
      RPAD('SEVERITY', 10) || RPAD('STATUS', 14) || 'DETAIL'
    );
    line('-');
    FOR r IN (
      SELECT a.alert_id, s.site_code, a.alert_source, a.severity, a.status,
             SUBSTR(a.detail, 1, 32) AS short_detail
      FROM   alerts a
      JOIN   sites s ON s.site_id = a.site_id
      WHERE  a.status <> 'RESOLVED'
      ORDER  BY CASE a.severity WHEN 'CRITICAL' THEN 1 WHEN 'WARNING' THEN 2 ELSE 3 END,
                a.alert_id DESC
      FETCH FIRST p_limit ROWS ONLY
    ) LOOP
      v_cnt := v_cnt + 1;
      DBMS_OUTPUT.PUT_LINE(
        RPAD(r.alert_id, 6) || RPAD(r.site_code, 9) || RPAD(r.alert_source, 11) ||
        RPAD(r.severity, 10) || RPAD(r.status, 14) || r.short_detail
      );
    END LOOP;
    IF v_cnt = 0 THEN
      DBMS_OUTPUT.PUT_LINE('  (No open alerts in queue)');
    END IF;
    line('=');
  END list_open_alerts;

  PROCEDURE acknowledge_alert(p_user_id IN NUMBER, p_alert_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    pkg_alert_flow.acknowledge_alert(p_user_id, p_alert_id);
    IF p_note IS NOT NULL THEN
      pkg_alert_flow.record_action(p_user_id, p_alert_id, p_note);
    END IF;
    DBMS_OUTPUT.PUT_LINE('[OK] Alert #' || p_alert_id || ' acknowledged by user #' || p_user_id || '.');
  END acknowledge_alert;

  PROCEDURE resolve_alert(p_user_id IN NUMBER, p_alert_id IN NUMBER, p_note IN VARCHAR2 DEFAULT NULL) IS
  BEGIN
    IF p_note IS NOT NULL THEN
      pkg_alert_flow.record_action(p_user_id, p_alert_id, p_note);
    END IF;
    pkg_alert_flow.resolve_alert(p_user_id, p_alert_id);
    DBMS_OUTPUT.PUT_LINE('[OK] Alert #' || p_alert_id || ' resolved (open phone tasks closed automatically).');
  END resolve_alert;

  PROCEDURE create_and_publish_advisory(
    p_user_id      IN NUMBER,
    p_alert_id     IN NUMBER,
    p_message_text IN VARCHAR2
  ) IS
    v_adv_id NUMBER;
  BEGIN
    pkg_advice.create_advisory(p_user_id, p_alert_id, p_message_text);
    SELECT MAX(advisory_id) INTO v_adv_id
    FROM   advisories
    WHERE  alert_id = p_alert_id;

    pkg_advice.approve_advisory(p_user_id, v_adv_id);
    pkg_advice.publish_advisory(p_user_id, v_adv_id);
    DBMS_OUTPUT.PUT_LINE('[OK] Advisory #' || v_adv_id || ' created, approved, and PUBLISHED for Alert #' || p_alert_id || '.');
  END create_and_publish_advisory;

  PROCEDURE show_forecast_summary(p_limit IN NUMBER DEFAULT 10) IS
  BEGIN
    line('=');
    DBMS_OUTPUT.PUT_LINE('  NEXT-WEEK WINNING FORECASTS (best_method = YES)');
    line('-');
    DBMS_OUTPUT.PUT_LINE(
      RPAD('SITE', 10) || RPAD('WEEK_START', 13) || RPAD('VARIABLE', 11) ||
      RPAD('METHOD', 15) || 'PREDICTED'
    );
    line('-');
    FOR f IN (
      SELECT site_code, TO_CHAR(target_date, 'YYYY-MM-DD') AS wk,
             variable, method, predicted_value
      FROM   v_forecast_next_week
      WHERE  best_method = 'YES'
      ORDER  BY variable, predicted_value DESC
      FETCH FIRST p_limit ROWS ONLY
    ) LOOP
      DBMS_OUTPUT.PUT_LINE(
        RPAD(f.site_code, 10) || RPAD(f.wk, 13) || RPAD(f.variable, 11) ||
        RPAD(f.method, 15) || f.predicted_value
      );
    END LOOP;
    line('=');
  END show_forecast_summary;

END pkg_cli;
/

-- CHECK 1: Compile errors (must return 0 rows)
SELECT name, type, line, text FROM user_errors WHERE name = 'PKG_CLI';

-- CHECK 2: Run the interactive dashboard, help menu, open alerts and forecast view (PRESS F5!)
BEGIN
  pkg_cli.help_menu;
  pkg_cli.show_dashboard;
  pkg_cli.list_open_alerts(10);
  pkg_cli.show_forecast_summary(10);
END;
/
SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- ============================================================================
-- PART A: ANALYTICAL & AI-SAFE READ-ONLY VIEWS (Answering All 5 Questions)
-- ============================================================================

-- View 1 (Q1): Fleet & Delay Cause Breakdown
CREATE OR REPLACE VIEW vw_fleet_and_cause_delays AS
SELECT
  f.aircraft_type,
  NVL(fd.cause_code, 'UNSPECIFIED') AS cause_code,
  NVL(dc.cause_description, 'Unspecified / Operational') AS cause_description,
  COUNT(DISTINCT f.flight_id) AS delayed_flights,
  ROUND(AVG(f.dep_delay_min), 1) AS avg_dep_delay_min,
  ROUND(
    COUNT(DISTINCT f.flight_id) * 100.0 /
    NULLIF(SUM(COUNT(DISTINCT f.flight_id)) OVER (), 0),
    2
  ) AS pct_share_of_delays
FROM FLIGHTS f
LEFT JOIN FLIGHT_DELAYS fd ON f.flight_id = fd.flight_id
LEFT JOIN DELAY_CAUSES dc  ON fd.cause_code = dc.cause_code
WHERE f.status = 'DELAYED'
GROUP BY f.aircraft_type, NVL(fd.cause_code, 'UNSPECIFIED'), NVL(dc.cause_description, 'Unspecified / Operational');

-- View 2 (Q2): Station Cancellations & Primary Cancellation Reason
CREATE OR REPLACE VIEW vw_station_cancellations AS
WITH base AS (
  SELECT
    f.origin_airport AS airport_code,
    a.airport_name,
    a.city,
    COUNT(*) AS total_flights,
    SUM(CASE WHEN f.status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled_flights
  FROM FLIGHTS f
  JOIN AIRPORTS a ON f.origin_airport = a.airport_code
  GROUP BY f.origin_airport, a.airport_name, a.city
),
top_reason AS (
  SELECT
    f.origin_airport AS airport_code,
    f.cancel_reason_code,
    cr.reason_description,
    COUNT(*) AS reason_cnt,
    ROW_NUMBER() OVER (PARTITION BY f.origin_airport ORDER BY COUNT(*) DESC, f.cancel_reason_code) AS rn
  FROM FLIGHTS f
  LEFT JOIN CANCEL_REASONS cr ON f.cancel_reason_code = cr.reason_code
  WHERE f.status = 'CANCELLED'
  GROUP BY f.origin_airport, f.cancel_reason_code, cr.reason_description
)
SELECT
  b.airport_code,
  b.airport_name,
  b.city,
  b.total_flights,
  b.cancelled_flights,
  ROUND(b.cancelled_flights * 100.0 / NULLIF(b.total_flights, 0), 2) AS cancellation_rate_pct,
  tr.cancel_reason_code AS primary_cancel_code,
  tr.reason_description AS primary_cancel_reason,
  NVL(tr.reason_cnt, 0) AS primary_reason_count
FROM base b
LEFT JOIN top_reason tr ON b.airport_code = tr.airport_code AND tr.rn = 1;

-- View 3 (Q3): Peak Delay Hours
CREATE OR REPLACE VIEW vw_hourly_delay_profile AS
SELECT
  TO_NUMBER(SUBSTR(sched_dep_time, 1, 2)) AS dep_hour,
  COUNT(*) AS total_flights,
  SUM(CASE WHEN status = 'DELAYED' THEN 1 ELSE 0 END) AS delayed_flights,
  ROUND(SUM(CASE WHEN status = 'DELAYED' THEN 1 ELSE 0 END) * 100.0 / NULLIF(COUNT(*), 0), 2) AS delay_rate_pct,
  ROUND(AVG(CASE WHEN status <> 'CANCELLED' THEN dep_delay_min END), 1) AS avg_dep_delay_min,
  MAX(CASE WHEN status <> 'CANCELLED' THEN dep_delay_min END) AS max_dep_delay_min
FROM FLIGHTS
WHERE REGEXP_LIKE(sched_dep_time, '^[0-2][0-9]:[0-5][0-9]$')
GROUP BY TO_NUMBER(SUBSTR(sched_dep_time, 1, 2));

-- View 4 (Q4): Problem Routes
CREATE OR REPLACE VIEW vw_problem_routes AS
SELECT
  f.origin_airport,
  ao.city AS origin_city,
  f.dest_airport,
  ad.city AS dest_city,
  f.origin_airport || '->' || f.dest_airport AS route_code,
  COUNT(*) AS total_flights,
  SUM(CASE WHEN f.status = 'DELAYED' THEN 1 ELSE 0 END) AS delayed_flights,
  SUM(CASE WHEN f.status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled_flights,
  ROUND(SUM(CASE WHEN f.status = 'DELAYED' THEN 1 ELSE 0 END) * 100.0 / NULLIF(COUNT(*), 0), 2) AS delay_rate_pct,
  ROUND(AVG(CASE WHEN f.status = 'DELAYED' THEN f.dep_delay_min END), 1) AS avg_delayed_min
FROM FLIGHTS f
JOIN AIRPORTS ao ON f.origin_airport = ao.airport_code
JOIN AIRPORTS ad ON f.dest_airport = ad.airport_code
GROUP BY f.origin_airport, ao.city, f.dest_airport, ad.city;

-- View 5 (Q5): Day-of-Week Reliability
CREATE OR REPLACE VIEW vw_day_of_week_reliability AS
SELECT
  TO_CHAR(flight_date, 'D') AS day_num,
  TRIM(TO_CHAR(flight_date, 'Day', 'NLS_DATE_LANGUAGE=ENGLISH')) AS day_name,
  COUNT(*) AS total_flights,
  SUM(CASE WHEN status = 'ON_TIME' THEN 1 ELSE 0 END) AS on_time_flights,
  SUM(CASE WHEN status = 'DELAYED' THEN 1 ELSE 0 END) AS delayed_flights,
  SUM(CASE WHEN status = 'CANCELLED' THEN 1 ELSE 0 END) AS cancelled_flights,
  ROUND(SUM(CASE WHEN status = 'ON_TIME' THEN 1 ELSE 0 END) * 100.0 / NULLIF(COUNT(*), 0), 2) AS on_time_pct,
  ROUND(SUM(CASE WHEN status IN ('DELAYED', 'CANCELLED') THEN 1 ELSE 0 END) * 100.0 / NULLIF(COUNT(*), 0), 2) AS disruption_rate_pct,
  ROUND(AVG(CASE WHEN status <> 'CANCELLED' THEN dep_delay_min END), 1) AS avg_dep_delay_min
FROM FLIGHTS
GROUP BY TO_CHAR(flight_date, 'D'), TRIM(TO_CHAR(flight_date, 'Day', 'NLS_DATE_LANGUAGE=ENGLISH'));

-- View 6 (AI-Safe Public Flight Status View - excludes APP_USERS/AUDIT_LOG)
CREATE OR REPLACE VIEW vw_ai_public_flights AS
SELECT
  f.flight_id,
  f.flight_date,
  f.airline_code,
  f.flight_number,
  f.aircraft_type,
  f.origin_airport,
  ao.city AS origin_city,
  f.dest_airport,
  ad.city AS dest_city,
  f.sched_dep_time,
  f.actual_dep_time,
  f.dep_delay_min,
  f.sched_arr_time,
  f.actual_arr_time,
  f.arr_delay_min,
  f.status,
  cr.reason_description AS cancel_reason
FROM FLIGHTS f
JOIN AIRPORTS ao ON f.origin_airport = ao.airport_code
JOIN AIRPORTS ad ON f.dest_airport = ad.airport_code
LEFT JOIN CANCEL_REASONS cr ON f.cancel_reason_code = cr.reason_code;

-- View 7 (AI-Safe Active Alerts & Forecasts View)
CREATE OR REPLACE VIEW vw_ai_alerts_and_forecasts AS
SELECT
  'ALERT' AS record_type,
  a.airport_code,
  ap.city AS airport_city,
  TRUNC(a.created_at) AS event_date,
  a.alert_type AS category,
  a.severity AS risk_or_severity,
  a.message AS details,
  a.is_resolved
FROM FLIGHT_ALERTS a
JOIN AIRPORTS ap ON a.airport_code = ap.airport_code
UNION ALL
SELECT
  'FORECAST' AS record_type,
  df.airport_code,
  ap.city AS airport_city,
  df.forecast_date AS event_date,
  df.method_name AS category,
  df.risk_level AS risk_or_severity,
  'Predicted delay rate: ' || ROUND(df.predicted_delay_rate * 100, 1) || '%' AS details,
  'N' AS is_resolved
FROM DELAY_FORECASTS df
JOIN AIRPORTS ap ON df.airport_code = ap.airport_code;

-- ============================================================================
-- PART B: PORTAL_UI_PKG (Role-Specific Formatted DBMS_OUTPUT Menus & Reports)
-- ============================================================================
CREATE OR REPLACE PACKAGE portal_ui_pkg AS
  PROCEDURE show_role_portal(p_user_id IN NUMBER);
  PROCEDURE admin_dashboard(p_user_id IN NUMBER);
  PROCEDURE station_board(p_user_id IN NUMBER);
  PROCEDURE analyst_executive_report(p_user_id IN NUMBER);
  PROCEDURE traveller_flight_lookup(
    p_user_id       IN NUMBER,
    p_flight_number IN VARCHAR2 DEFAULT NULL,
    p_origin        IN VARCHAR2 DEFAULT NULL,
    p_dest          IN VARCHAR2 DEFAULT NULL
  );
END portal_ui_pkg;
/

CREATE OR REPLACE PACKAGE BODY portal_ui_pkg AS

  PROCEDURE show_role_portal(p_user_id IN NUMBER) IS
    v_role    VARCHAR2(30);
    v_airport VARCHAR2(10);
    v_name    APP_USERS.full_name%TYPE;
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN,AIRPORT_OFFICER,AIRLINE_ANALYST,TRAVELLER', v_role, v_airport);
    SELECT full_name INTO v_name FROM APP_USERS WHERE user_id = p_user_id;

    DBMS_OUTPUT.PUT_LINE('====================================================================');
    DBMS_OUTPUT.PUT_LINE('  ZEBRA AIR (ZZ) FLIGHT DELAY MONITORING PORTAL — KIGALI HUB (KGL)  ');
    DBMS_OUTPUT.PUT_LINE('====================================================================');
    DBMS_OUTPUT.PUT_LINE('Logged In User : ' || v_name || ' (ID: ' || p_user_id || ')');
    DBMS_OUTPUT.PUT_LINE('Assigned Role  : ' || v_role || CASE WHEN v_airport IS NOT NULL THEN ' [Station: ' || v_airport || ']' ELSE '' END);
    DBMS_OUTPUT.PUT_LINE('--------------------------------------------------------------------');

    IF v_role = 'ADMIN' THEN
      DBMS_OUTPUT.PUT_LINE('Available Actions: [1] admin_dashboard  [2] etl_pkg.run_etl_load');
      DBMS_OUTPUT.PUT_LINE('                   [3] create_user / set_user_active_status  [4] resolve_alert');
    ELSIF v_role = 'AIRPORT_OFFICER' THEN
      DBMS_OUTPUT.PUT_LINE('Available Actions: [1] station_board  [2] schedule_flight (' || v_airport || ')');
      DBMS_OUTPUT.PUT_LINE('                   [3] record_flight_delay (' || v_airport || ')  [4] cancel_flight');
    ELSIF v_role = 'AIRLINE_ANALYST' THEN
      DBMS_OUTPUT.PUT_LINE('Available Actions: [1] analyst_executive_report (Read-Only Network Analytics)');
    ELSE
      DBMS_OUTPUT.PUT_LINE('Available Actions: [1] traveller_flight_lookup (Read-Only Live Flight & Risk Check)');
    END IF;
    DBMS_OUTPUT.PUT_LINE('====================================================================');
  END show_role_portal;

  PROCEDURE admin_dashboard(p_user_id IN NUMBER) IS
    v_role       VARCHAR2(30);
    v_airport    VARCHAR2(10);
    v_flights    NUMBER;
    v_rejected   NUMBER;
    v_open_alert NUMBER;
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN', v_role, v_airport);

    SELECT COUNT(*) INTO v_flights FROM FLIGHTS;
    SELECT COUNT(*) INTO v_rejected FROM REJECTED_FLIGHTS;
    SELECT COUNT(*) INTO v_open_alert FROM FLIGHT_ALERTS WHERE is_resolved = 'N';

    DBMS_OUTPUT.PUT_LINE('*** ADMIN SYSTEM CONTROL & AUDIT DASHBOARD ***');
    DBMS_OUTPUT.PUT_LINE('Total Valid Flights : ' || v_flights || ' | ETL Rejected Rows : ' || v_rejected || ' | Open Alerts : ' || v_open_alert);
    DBMS_OUTPUT.PUT_LINE('--- Recent Audit Log Entries (Top 5) ---');
    FOR r IN (
      SELECT log_id, user_id, action_type, record_id, SUBSTR(new_values, 1, 70) AS summary
      FROM AUDIT_LOG
      ORDER BY log_id DESC FETCH FIRST 5 ROWS ONLY
    ) LOOP
      DBMS_OUTPUT.PUT_LINE('#' || r.log_id || ' | User ' || r.user_id || ' | ' || RPAD(r.action_type, 6) || ' | Flight ' || r.record_id || ' | ' || r.summary);
    END LOOP;
  END admin_dashboard;

  PROCEDURE station_board(p_user_id IN NUMBER) IS
    v_role    VARCHAR2(30);
    v_airport VARCHAR2(10);
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN,AIRPORT_OFFICER', v_role, v_airport);
    v_airport := NVL(v_airport, 'KGL');

    DBMS_OUTPUT.PUT_LINE('*** STATION OPERATIONS BOARD: ' || v_airport || ' ***');
    DBMS_OUTPUT.PUT_LINE('--- Open Station Alerts ---');
    FOR a IN (
      SELECT alert_id, alert_type, severity, SUBSTR(message, 1, 75) AS msg
      FROM FLIGHT_ALERTS
      WHERE airport_code = v_airport AND is_resolved = 'N'
      ORDER BY alert_id DESC FETCH FIRST 5 ROWS ONLY
    ) LOOP
      DBMS_OUTPUT.PUT_LINE('Alert #' || a.alert_id || ' [' || a.severity || ' - ' || a.alert_type || ']: ' || a.msg);
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('--- Latest 8 Flights Touching ' || v_airport || ' ---');
    FOR f IN (
      SELECT flight_id, TO_CHAR(flight_date, 'YYYY-MM-DD') AS fdt, flight_number,
             origin_airport || '->' || dest_airport AS route, status, NVL(dep_delay_min, 0) AS dly
      FROM FLIGHTS
      WHERE origin_airport = v_airport OR dest_airport = v_airport
      ORDER BY flight_date DESC, flight_id DESC FETCH FIRST 8 ROWS ONLY
    ) LOOP
      DBMS_OUTPUT.PUT_LINE('ID ' || RPAD(f.flight_id, 6) || ' | ' || f.fdt || ' | ' || RPAD(f.flight_number, 6) || ' | ' || f.route || ' | ' || RPAD(f.status, 9) || ' | Delay: ' || f.dly || 'm');
    END LOOP;
  END station_board;

  PROCEDURE analyst_executive_report(p_user_id IN NUMBER) IS
    v_role    VARCHAR2(30);
    v_airport VARCHAR2(10);
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN,AIRLINE_ANALYST', v_role, v_airport);

    DBMS_OUTPUT.PUT_LINE('====================================================================');
    DBMS_OUTPUT.PUT_LINE('        ZEBRA AIR NETWORK ANALYTICS REPORT (ALL 5 QUESTIONS)        ');
    DBMS_OUTPUT.PUT_LINE('====================================================================');

    DBMS_OUTPUT.PUT_LINE('[Q1] Top Fleet & Delay Cause Shares:');
    FOR r IN (SELECT * FROM vw_fleet_and_cause_delays ORDER BY delayed_flights DESC FETCH FIRST 5 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE('  - ' || RPAD(r.aircraft_type, 24) || ' | ' || RPAD(r.cause_code, 13) || ' | ' || r.delayed_flights || ' flts (' || r.pct_share_of_delays || '%)');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('[Q2] Top Stations by Cancellations:');
    FOR r IN (SELECT * FROM vw_station_cancellations WHERE cancelled_flights > 0 ORDER BY cancelled_flights DESC FETCH FIRST 5 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE('  - ' || r.airport_code || ' (' || r.city || '): ' || r.cancelled_flights || ' cancelled (' || r.cancellation_rate_pct || '%) | Primary: ' || NVL(r.primary_cancel_code, 'N/A'));
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('[Q3] Top Peak Delay Departure Hours:');
    FOR r IN (SELECT * FROM vw_hourly_delay_profile ORDER BY avg_dep_delay_min DESC FETCH FIRST 5 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE('  - Hour ' || LPAD(r.dep_hour, 2, '0') || ':00 | Avg Delay: ' || r.avg_dep_delay_min || ' min | Delay Rate: ' || r.delay_rate_pct || '%');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('[Q4] Top Problem Routes (Most Delayed):');
    FOR r IN (SELECT * FROM vw_problem_routes WHERE total_flights >= 10 ORDER BY delay_rate_pct DESC FETCH FIRST 5 ROWS ONLY) LOOP
      DBMS_OUTPUT.PUT_LINE('  - ' || r.route_code || ' (' || r.origin_city || ' -> ' || r.dest_city || '): ' || r.delay_rate_pct || '% delayed (' || r.delayed_flights || '/' || r.total_flights || ')');
    END LOOP;

    DBMS_OUTPUT.PUT_LINE('[Q5] Day-of-Week Reliability Ranking (Best to Worst):');
    FOR r IN (SELECT * FROM vw_day_of_week_reliability ORDER BY on_time_pct DESC) LOOP
      DBMS_OUTPUT.PUT_LINE('  - ' || RPAD(r.day_name, 10) || ' | On-Time: ' || r.on_time_pct || '% | Disruption: ' || r.disruption_rate_pct || '% | Avg Delay: ' || r.avg_dep_delay_min || 'm');
    END LOOP;
    DBMS_OUTPUT.PUT_LINE('====================================================================');
  END analyst_executive_report;

  PROCEDURE traveller_flight_lookup(
    p_user_id       IN NUMBER,
    p_flight_number IN VARCHAR2 DEFAULT NULL,
    p_origin        IN VARCHAR2 DEFAULT NULL,
    p_dest          IN VARCHAR2 DEFAULT NULL
  ) IS
    v_role    VARCHAR2(30);
    v_airport VARCHAR2(10);
  BEGIN
    security_pkg.assert_authorized(p_user_id, 'ADMIN,AIRPORT_OFFICER,AIRLINE_ANALYST,TRAVELLER', v_role, v_airport);

    DBMS_OUTPUT.PUT_LINE('*** TRAVELLER LIVE FLIGHT & RISK LOOKUP ***');
    FOR f IN (
      SELECT TO_CHAR(flight_date, 'YYYY-MM-DD') AS fdt, flight_number,
             origin_airport || '->' || dest_airport AS route, sched_dep_time,
             status, NVL(dep_delay_min, 0) AS dly, cancel_reason
      FROM vw_ai_public_flights
      WHERE (p_flight_number IS NULL OR flight_number = UPPER(TRIM(p_flight_number)))
        AND (p_origin IS NULL OR origin_airport = UPPER(TRIM(p_origin)))
        AND (p_dest IS NULL OR dest_airport = UPPER(TRIM(p_dest)))
      ORDER BY flight_date DESC FETCH FIRST 8 ROWS ONLY
    ) LOOP
      DBMS_OUTPUT.PUT_LINE(f.fdt || ' | ' || RPAD(f.flight_number, 6) || ' | ' || f.route || ' | Dep ' || f.sched_dep_time ||
                           ' | ' || RPAD(f.status, 9) || CASE WHEN f.status = 'CANCELLED' THEN ' (' || f.cancel_reason || ')' ELSE ' (Delay: ' || f.dly || 'm)' END);
    END LOOP;
  END traveller_flight_lookup;

END portal_ui_pkg;
/
-- 1. Summarize scheduled, completed and pending flights by date.
CREATE OR REPLACE VIEW v_flights_by_date AS
SELECT operation_date,
       COUNT(*) scheduled_flights,
       COUNT(CASE WHEN in_time IS NOT NULL THEN 1 END) completed_flights,
       COUNT(CASE WHEN status = 'DELAYED' THEN 1 END) delayed_flights,
       COUNT(CASE WHEN status = 'ON_TIME' THEN 1 END) on_time_flights,
       COUNT(CASE WHEN status = 'NOT_YET_OPERATED' THEN 1 END) not_yet_operated,
       COUNT(CASE WHEN status = 'IN_PROGRESS' THEN 1 END) in_progress
FROM clean_flights
GROUP BY operation_date;


-- 2. Calculate flight counts and percentages for each status.
CREATE OR REPLACE VIEW v_status_summary AS
SELECT d.operation_date,
       s.status,
       NVL(x.flight_count, 0) flight_count,
       ROUND(100 * NVL(x.flight_count, 0) / d.scheduled_flights, 2) percentage
FROM v_flights_by_date d
CROSS JOIN (
    SELECT 'ON_TIME' status FROM dual UNION ALL
    SELECT 'DELAYED' FROM dual UNION ALL
    SELECT 'NOT_YET_OPERATED' FROM dual UNION ALL
    SELECT 'IN_PROGRESS' FROM dual
) s
LEFT JOIN (
    SELECT operation_date, status, COUNT(*) flight_count
    FROM clean_flights
    GROUP BY operation_date, status
) x
ON x.operation_date = d.operation_date
AND x.status = s.status;


-- 3. Summarize scheduled and completed flights by aircraft.
CREATE OR REPLACE VIEW v_flights_by_aircraft AS
SELECT operation_date,
       aircraft_registration,
       COUNT(*) scheduled_flights,
       COUNT(CASE WHEN in_time IS NOT NULL THEN 1 END) operated_flights
FROM clean_flights
GROUP BY operation_date, aircraft_registration;


-- 4. Calculate flight volumes for each route.
CREATE OR REPLACE VIEW v_busiest_routes AS
SELECT operation_date,
       origin_airport || ' - ' || destination_airport route,
       COUNT(*) scheduled_flights,
       COUNT(CASE WHEN in_time IS NOT NULL THEN 1 END) completed_flights
FROM clean_flights
GROUP BY operation_date, origin_airport, destination_airport;


-- 5. Calculate on-time performance and average delay by service type.
CREATE OR REPLACE VIEW v_service_performance AS
SELECT f.operation_date,
       s.service_label,
       COUNT(*) scheduled_flights,
       COUNT(f.in_time) completed_flights,
       COUNT(CASE WHEN f.status = 'ON_TIME' THEN 1 END) on_time_flights,
       ROUND(
           100 * COUNT(CASE WHEN f.status = 'ON_TIME' THEN 1 END)
           / NULLIF(COUNT(f.in_time), 0), 2
       ) on_time_pct,
       ROUND(AVG(f.delay_minutes), 2) avg_signed_delay_min
FROM clean_flights f
JOIN service_types s
ON s.service_code = f.service_type
GROUP BY f.operation_date, s.service_label;


-- 6. Provide detailed information about individual flights.
CREATE OR REPLACE VIEW v_flight_details AS
SELECT flight_id,
       operation_date,
       schedule_date,
       flight_number,
       NULLIF(suffix, '~') suffix,
       aircraft_registration,
       origin_airport,
       destination_airport,
       std_local,
       sta_local,
       in_time,
       status,
       delay_minutes,
       last_file_id
FROM clean_flights;


-- 7. Monitor incoming files, processing results and errors.
CREATE OR REPLACE VIEW v_pipeline_health AS
SELECT file_id,
       file_name,
       received_at,
       processed_at,
       status,
       rows_read,
       rows_loaded,
       rows_cleaned,
       rows_rejected,
       rows_stale,
       error_message
FROM file_log;


-- 8. Provide the configured flight delay threshold to the dashboard.
CREATE OR REPLACE VIEW v_dashboard_settings AS
SELECT number_value delay_threshold_min
FROM settings
WHERE setting_name = 'DELAY_THRESHOLD_MIN';
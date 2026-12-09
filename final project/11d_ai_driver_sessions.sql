-- =====================================================================
-- EV Charge Watch  |  11d_ai_driver_sessions.sql
-- Session-level view for the AI assistant, limited by the user's role.
--
-- The three v_ai_* views in 11b hold totals only. This view adds one row
-- per charging session with the driver's username, so the assistant can
-- answer questions about individual sessions:
--   DRIVER  the application loads only the signed-in driver's rows
--   ADMIN   the application loads every driver's rows
--   others  the view is not offered to the assistant at all
-- The rows are selected by the application according to the role of the
-- signed-in user (APP_USERS / ROLES) before the question is asked, so
-- the assistant's query can only ever see the rows that role permits.
-- AI_READER receives no grant on this view.
-- =====================================================================

CREATE OR REPLACE VIEW v_ai_driver_sessions AS
SELECT cs.session_id,
       u.user_id,
       u.username,
       REPLACE(s.site_name, 'PALO ALTO CA / ', '')     AS site,
       REPLACE(c.station_name, 'PALO ALTO CA / ', '')  AS station,
       c.port_number,
       cs.start_time,
       cs.end_time,
       cs.total_minutes,
       cs.charging_minutes,
       cs.idle_minutes,
       cs.energy_kwh,
       cs.fee_billed,
       cs.status                                       AS session_status,
       b.result                                        AS billing_result,
       b.expected_fee,
       b.difference                                    AS billing_difference,
       cs.source
FROM   charging_sessions cs
JOIN   app_users u       ON u.user_id    = cs.user_id
JOIN   chargers c        ON c.charger_id = cs.charger_id
JOIN   sites s           ON s.site_id    = c.site_id
LEFT   JOIN billing_checks b ON b.session_id = cs.session_id;

-- Rows per driver (the ten most active drivers)
SELECT username, COUNT(*) AS sessions, MIN(start_time) AS first_session, MAX(start_time) AS last_session
FROM   v_ai_driver_sessions
GROUP  BY username
ORDER  BY sessions DESC
FETCH FIRST 10 ROWS ONLY;

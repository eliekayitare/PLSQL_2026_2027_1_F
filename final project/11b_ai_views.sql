-- =====================================================================
-- EV Charge Watch  |  11b_ai_views.sql
-- The three views the AI_READER account may read, and nothing else.
--
-- They contain totals per site, month, year or charger port only: no
-- driver ids, no individual sessions, nothing that identifies a person.
--   v_ai_sessions_monthly  use per site per month
--   v_ai_billing_summary   billing outcomes per site per year (paid period)
--   v_ai_charger_health    one row per charger port, with its open alerts
-- SELECT is granted to AI_READER, and the views are exported to CSV for
-- ask_data.py and the web application.
-- =====================================================================

CREATE OR REPLACE VIEW v_ai_sessions_monthly AS
SELECT TRUNC(cs.start_time, 'MM')                  AS month,
       REPLACE(s.site_name, 'PALO ALTO CA / ', '') AS site,
       COUNT(*)                                    AS sessions,
       ROUND(SUM(cs.energy_kwh), 1)                AS total_kwh,
       ROUND(SUM(cs.fee_billed), 2)                AS revenue_usd,
       ROUND(AVG(cs.energy_kwh), 2)                AS avg_kwh_per_session,
       ROUND(AVG(cs.idle_minutes), 1)              AS avg_idle_min
FROM   charging_sessions cs
JOIN   chargers c ON c.charger_id = cs.charger_id
JOIN   sites s    ON s.site_id    = c.site_id
WHERE  cs.source = 'LOAD'
GROUP  BY TRUNC(cs.start_time, 'MM'), REPLACE(s.site_name, 'PALO ALTO CA / ', '');

CREATE OR REPLACE VIEW v_ai_billing_summary AS
SELECT EXTRACT(YEAR FROM cs.start_time)                                   AS yr,
       REPLACE(s.site_name, 'PALO ALTO CA / ', '')                        AS site,
       COUNT(*)                                                           AS paid_sessions,
       SUM(CASE WHEN b.result = 'OK'                   THEN 1 ELSE 0 END) AS ok_sessions,
       SUM(CASE WHEN b.result = 'OVERSTAY_CHARGED'     THEN 1 ELSE 0 END) AS overstay_charged,
       SUM(CASE WHEN b.result = 'OVERSTAY_NOT_CHARGED' THEN 1 ELSE 0 END) AS overstay_not_charged,
       SUM(CASE WHEN b.result = 'OVERBILLED'           THEN 1 ELSE 0 END) AS overbilled,
       SUM(CASE WHEN b.result = 'UNDERBILLED'          THEN 1 ELSE 0 END) AS underbilled,
       ROUND(100 * AVG(CASE WHEN b.result IN ('OVERBILLED', 'UNDERBILLED', 'OVERSTAY_NOT_CHARGED')
                            THEN 1 ELSE 0 END), 2)                        AS error_pct,
       ROUND(NVL(SUM(CASE WHEN b.result = 'OVERBILLED'  THEN  b.difference END), 0), 2) AS overbilled_usd,
       ROUND(NVL(SUM(CASE WHEN b.result = 'UNDERBILLED' THEN -b.difference END), 0), 2) AS underbilled_usd,
       ROUND(NVL(SUM(CASE WHEN b.result = 'OVERSTAY_NOT_CHARGED' THEN -b.difference END), 0), 2) AS missed_overstay_usd
FROM   charging_sessions cs
JOIN   billing_checks b ON b.session_id = cs.session_id
JOIN   tariffs t        ON t.tariff_id  = cs.tariff_id
JOIN   chargers c       ON c.charger_id = cs.charger_id
JOIN   sites s          ON s.site_id    = c.site_id
WHERE  cs.source = 'LOAD'
AND    t.rate_per_kwh > 0
GROUP  BY EXTRACT(YEAR FROM cs.start_time), REPLACE(s.site_name, 'PALO ALTO CA / ', '');

CREATE OR REPLACE VIEW v_ai_charger_health AS
SELECT c.charger_id,
       REPLACE(c.station_name, 'PALO ALTO CA / ', '')                       AS station,
       REPLACE(s.site_name, 'PALO ALTO CA / ', '')                          AS site,
       c.port_number,
       c.port_level,
       c.status                                                             AS charger_status,
       COUNT(cs.session_id)                                                 AS sessions,
       ROUND(100 * AVG(CASE WHEN cs.energy_kwh < 0.1 THEN 1 ELSE 0 END), 2) AS low_kwh_pct,
       TRUNC(MAX(cs.start_time))                                            AS last_session,
       (SELECT COUNT(*) FROM charger_alerts a
        WHERE  a.charger_id = c.charger_id AND a.status = 'OPEN')           AS open_alerts
FROM   chargers c
JOIN   sites s ON s.site_id = c.site_id
LEFT   JOIN charging_sessions cs ON cs.charger_id = c.charger_id AND cs.source = 'LOAD'
GROUP  BY c.charger_id, c.station_name, s.site_name, c.port_number, c.port_level, c.status;

-- AI_READER may read these three views, and only these
GRANT SELECT ON v_ai_sessions_monthly TO ai_reader;
GRANT SELECT ON v_ai_billing_summary  TO ai_reader;
GRANT SELECT ON v_ai_charger_health   TO ai_reader;

SELECT grantee, table_name, privilege FROM user_tab_privs_made WHERE grantee = 'AI_READER';

-- ---------------------------------------------------------------------
-- Export for ask_data.py and the web application (same folder as 09b)
-- ---------------------------------------------------------------------
DEFINE out = "C:\Users\Hp\Documents\AUCA\Database PL\final project\exports"

SET ECHO OFF
SET VERIFY OFF
SET FEEDBACK OFF
SET SQLFORMAT csv
ALTER SESSION SET NLS_DATE_FORMAT = 'YYYY-MM-DD';
ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

SPOOL "&out\v_ai_sessions_monthly.csv"
SELECT * FROM v_ai_sessions_monthly ORDER BY month, site;
SPOOL OFF

SPOOL "&out\v_ai_billing_summary.csv"
SELECT * FROM v_ai_billing_summary ORDER BY yr, site;
SPOOL OFF

SPOOL "&out\v_ai_charger_health.csv"
SELECT * FROM v_ai_charger_health ORDER BY charger_id;
SPOOL OFF

SET SQLFORMAT
SET FEEDBACK ON
PROMPT Exported the 3 AI views to &out

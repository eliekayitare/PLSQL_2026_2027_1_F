-- =====================================================================
-- EV Charge Watch  |  09_views.sql
-- Analysis views: one view per question of the proposal.
--
-- The Python notebook and the Power BI report both read these views (via
-- 09b_export_views.sql), so every chart is computed by the database and
-- shows the same numbers everywhere. Only sessions from the source file
-- (source = 'LOAD') are counted, so sessions entered while testing the
-- application never change the findings.
--
--   v_q1_mismatch_rate        Q1  billing errors by site and year
--   v_q2_billing_gap_monthly  Q2  over / under / missed money by month
--   v_q3_faulty_chargers      Q3  ports that deliver ~0 kWh most often
--   v_q4_peak_hours           Q4  energy and sessions by weekday and hour
--   v_q5_before_after_fees    Q5  monthly use, free vs paid period
--   v_kpi_overview                one-row headline totals
-- =====================================================================

-- Q1: Which site had the highest share of wrongly billed sessions each year?
CREATE OR REPLACE VIEW v_q1_mismatch_rate AS
SELECT REPLACE(s.site_name, 'PALO ALTO CA / ', '')                   AS site,
       EXTRACT(YEAR FROM cs.start_time)                              AS yr,
       COUNT(*)                                                      AS paid_sessions,
       SUM(CASE WHEN b.result IN ('OVERBILLED', 'UNDERBILLED', 'OVERSTAY_NOT_CHARGED')
                THEN 1 ELSE 0 END)                                   AS error_sessions,
       ROUND(100 * AVG(CASE WHEN b.result IN ('OVERBILLED', 'UNDERBILLED', 'OVERSTAY_NOT_CHARGED')
                            THEN 1 ELSE 0 END), 2)                   AS mismatch_pct,
       SUM(CASE WHEN b.result = 'OVERBILLED'           THEN 1 ELSE 0 END) AS overbilled,
       SUM(CASE WHEN b.result = 'UNDERBILLED'          THEN 1 ELSE 0 END) AS underbilled,
       SUM(CASE WHEN b.result = 'OVERSTAY_NOT_CHARGED' THEN 1 ELSE 0 END) AS overstay_not_charged,
       SUM(CASE WHEN b.result = 'OVERSTAY_CHARGED'     THEN 1 ELSE 0 END) AS overstay_charged
FROM   charging_sessions cs
JOIN   billing_checks b ON b.session_id = cs.session_id
JOIN   tariffs t        ON t.tariff_id  = cs.tariff_id
JOIN   chargers c       ON c.charger_id = cs.charger_id
JOIN   sites s          ON s.site_id    = c.site_id
WHERE  cs.source = 'LOAD'
AND    t.rate_per_kwh > 0                                   -- paid period only
GROUP  BY REPLACE(s.site_name, 'PALO ALTO CA / ', ''), EXTRACT(YEAR FROM cs.start_time);

-- Q2: How much was overbilled and underbilled each month, and the net?
--     (difference = billed - expected, so under / missed are negative)
CREATE OR REPLACE VIEW v_q2_billing_gap_monthly AS
SELECT TRUNC(cs.start_time, 'MM')                                                AS month,
       COUNT(*)                                                                  AS paid_sessions,
       ROUND(SUM(CASE WHEN b.result = 'OVERBILLED'           THEN b.difference ELSE 0 END), 2) AS overbilled_usd,
       ROUND(SUM(CASE WHEN b.result = 'UNDERBILLED'          THEN b.difference ELSE 0 END), 2) AS underbilled_usd,
       ROUND(SUM(CASE WHEN b.result = 'OVERSTAY_NOT_CHARGED' THEN b.difference ELSE 0 END), 2) AS missed_overstay_usd,
       ROUND(SUM(CASE WHEN b.result = 'OVERSTAY_CHARGED'
                      THEN cs.fee_billed - ROUND(cs.energy_kwh * t.rate_per_kwh, 2) ELSE 0 END), 2) AS overstay_fees_usd,
       ROUND(SUM(CASE WHEN b.result IN ('OVERBILLED', 'UNDERBILLED', 'OVERSTAY_NOT_CHARGED')
                      THEN b.difference ELSE 0 END), 2)                          AS net_error_usd
FROM   charging_sessions cs
JOIN   billing_checks b ON b.session_id = cs.session_id
JOIN   tariffs t        ON t.tariff_id  = cs.tariff_id
WHERE  cs.source = 'LOAD'
AND    t.rate_per_kwh > 0
GROUP  BY TRUNC(cs.start_time, 'MM');

-- Q3: Which chargers deliver zero or very low energy most often (likely faulty)?
--     Ports with fewer than 100 sessions are left out (too few to judge).
CREATE OR REPLACE VIEW v_q3_faulty_chargers AS
SELECT c.charger_id,
       REPLACE(c.station_name, 'PALO ALTO CA / ', '')                AS station,
       REPLACE(s.site_name, 'PALO ALTO CA / ', '')                   AS site,
       c.port_number,
       c.port_level,
       c.status                                                      AS charger_status,
       COUNT(*)                                                      AS sessions,
       SUM(CASE WHEN cs.energy_kwh = 0   THEN 1 ELSE 0 END)          AS zero_kwh_sessions,
       SUM(CASE WHEN cs.energy_kwh < 0.1 THEN 1 ELSE 0 END)          AS low_kwh_sessions,
       ROUND(100 * AVG(CASE WHEN cs.energy_kwh < 0.1 THEN 1 ELSE 0 END), 2) AS low_kwh_pct,
       ROUND(AVG(cs.energy_kwh), 2)                                  AS avg_kwh,
       RANK() OVER (ORDER BY AVG(CASE WHEN cs.energy_kwh < 0.1 THEN 1 ELSE 0 END) DESC) AS rank_low_kwh
FROM   charging_sessions cs
JOIN   chargers c ON c.charger_id = cs.charger_id
JOIN   sites s    ON s.site_id    = c.site_id
WHERE  cs.source = 'LOAD'
GROUP  BY c.charger_id, c.station_name, s.site_name, c.port_number, c.port_level, c.status
HAVING COUNT(*) >= 100;

-- Q4: When is demand highest, by weekday and hour? (1 = Monday)
CREATE OR REPLACE VIEW v_q4_peak_hours AS
SELECT MOD(TRUNC(cs.start_time) - TRUNC(cs.start_time, 'IW'), 7) + 1        AS weekday_no,
       TO_CHAR(cs.start_time, 'Dy', 'NLS_DATE_LANGUAGE=ENGLISH')            AS weekday,
       EXTRACT(HOUR FROM cs.start_time)                                     AS hour_of_day,
       COUNT(*)                                                             AS sessions,
       ROUND(SUM(cs.energy_kwh), 1)                                         AS total_kwh,
       ROUND(AVG(cs.energy_kwh), 2)                                         AS avg_kwh
FROM   charging_sessions cs
WHERE  cs.source = 'LOAD'
GROUP  BY MOD(TRUNC(cs.start_time) - TRUNC(cs.start_time, 'IW'), 7) + 1,
          TO_CHAR(cs.start_time, 'Dy', 'NLS_DATE_LANGUAGE=ENGLISH'),
          EXTRACT(HOUR FROM cs.start_time);

-- Q5: How did sessions, energy and idle time change after fees started?
CREATE OR REPLACE VIEW v_q5_before_after_fees AS
SELECT TRUNC(cs.start_time, 'MM')                                   AS month,
       CASE WHEN t.rate_per_kwh > 0 THEN 'PAID' ELSE 'FREE' END     AS period,
       COUNT(*)                                                     AS sessions,
       ROUND(SUM(cs.energy_kwh), 1)                                 AS total_kwh,
       ROUND(AVG(cs.energy_kwh), 2)                                 AS avg_kwh,
       ROUND(AVG(cs.total_minutes), 1)                              AS avg_plugged_min,
       ROUND(AVG(cs.idle_minutes), 1)                               AS avg_idle_min,
       ROUND(SUM(cs.fee_billed), 2)                                 AS revenue_usd
FROM   charging_sessions cs
JOIN   tariffs t ON t.tariff_id = cs.tariff_id
WHERE  cs.source = 'LOAD'
GROUP  BY TRUNC(cs.start_time, 'MM'),
          CASE WHEN t.rate_per_kwh > 0 THEN 'PAID' ELSE 'FREE' END;

-- One row of headline numbers (dashboard cards)
CREATE OR REPLACE VIEW v_kpi_overview AS
SELECT k.*,
       (SELECT COUNT(*) FROM billing_disputes WHERE status = 'OPEN') AS open_disputes,
       (SELECT COUNT(*) FROM charger_alerts   WHERE status = 'OPEN') AS open_alerts
FROM  (SELECT COUNT(*)                                                           AS sessions,
              ROUND(SUM(cs.energy_kwh))                                          AS total_kwh,
              ROUND(SUM(cs.fee_billed), 2)                                       AS revenue_usd,
              SUM(CASE WHEN t.rate_per_kwh > 0 THEN 1 ELSE 0 END)                AS paid_sessions,
              SUM(CASE WHEN b.result IN ('OVERBILLED', 'UNDERBILLED', 'OVERSTAY_NOT_CHARGED')
                       THEN 1 ELSE 0 END)                                        AS error_sessions,
              SUM(CASE WHEN b.result = 'OVERSTAY_NOT_CHARGED' THEN 1 ELSE 0 END) AS overstay_not_charged,
              SUM(CASE WHEN b.result = 'OVERSTAY_CHARGED'     THEN 1 ELSE 0 END) AS overstay_charged,
              ROUND(-SUM(CASE WHEN b.result = 'OVERSTAY_NOT_CHARGED'
                              THEN b.difference ELSE 0 END), 2)                  AS missed_overstay_usd
       FROM   charging_sessions cs
       JOIN   billing_checks b ON b.session_id = cs.session_id
       LEFT   JOIN tariffs t   ON t.tariff_id  = cs.tariff_id
       WHERE  cs.source = 'LOAD') k;

-- Row count of each view
SELECT 'v_q1' AS view_name, COUNT(*) AS rows_ FROM v_q1_mismatch_rate
UNION ALL SELECT 'v_q2', COUNT(*) FROM v_q2_billing_gap_monthly
UNION ALL SELECT 'v_q3', COUNT(*) FROM v_q3_faulty_chargers
UNION ALL SELECT 'v_q4', COUNT(*) FROM v_q4_peak_hours
UNION ALL SELECT 'v_q5', COUNT(*) FROM v_q5_before_after_fees;

SELECT * FROM v_kpi_overview;

-- =====================================================================
-- EV Charge Watch  |  05a_overstay_analysis.sql
-- Analysis that led to the overstay fee in 05b_overstay_fee.sql.
--
-- After the tariffs were derived (05), about 12,000 paid sessions were
-- billed more than kWh x $0.23. These queries test whether that extra
-- amount is a billing error or a hidden time-based fee:
--   0) when fees started and the price per kWh by year
--   1) idle time of correctly billed vs overbilled sessions
--   2) share overbilled by hours plugged in
--   3) share overbilled by site
--   4) regression of the extra amount on idle hours and plugged hours
--   5) share overbilled by idle-time band (finds the grace period)
-- Result: ~1.45 USD per idle hour after a 30-minute grace period,
-- applied to only part of the qualifying sessions.
--
-- The paid tariff and its rate are looked up from TARIFFS (paid_tariff
-- below), so the queries do not depend on a particular tariff_id.
-- Classification here uses energy only (kWh x rate), as before the fee
-- was known: tolerance 2% of the expected fee, never less than 1 cent.
-- =====================================================================

-- 0) When did fees start, and what was the price per kWh each year?
SELECT TO_CHAR(start_time, 'YYYY') AS yr,
       COUNT(*)                                          AS sessions,
       SUM(CASE WHEN fee_billed > 0 THEN 1 ELSE 0 END)   AS paid_sessions,
       ROUND(MEDIAN(CASE WHEN fee_billed > 0 AND energy_kwh > 0
                         THEN fee_billed / energy_kwh END), 4) AS median_price_per_kwh
FROM   charging_sessions
WHERE  source = 'LOAD'
GROUP  BY TO_CHAR(start_time, 'YYYY')
ORDER  BY yr;

-- 1) Do overbilled sessions stay plugged in much longer after charging?
WITH paid_tariff AS (
  SELECT tariff_id, rate_per_kwh FROM tariffs
  WHERE  source = 'DERIVED_FROM_DATA' AND rate_per_kwh > 0),
chk AS (
  SELECT cs.idle_minutes, cs.total_minutes,
         ROUND(cs.energy_kwh * p.rate_per_kwh, 2)                 AS expected,
         cs.fee_billed - ROUND(cs.energy_kwh * p.rate_per_kwh, 2) AS diff
  FROM   charging_sessions cs JOIN paid_tariff p ON p.tariff_id = cs.tariff_id
  WHERE  cs.source = 'LOAD')
SELECT result, COUNT(*) AS sessions,
       ROUND(AVG(idle_minutes))  AS avg_idle_min,
       ROUND(AVG(total_minutes)) AS avg_plugged_min,
       ROUND(MEDIAN(diff), 2)    AS median_diff
FROM  (SELECT c.*, CASE WHEN diff >  GREATEST(expected * 0.02, 0.01) THEN 'OVERBILLED'
                        WHEN diff < -GREATEST(expected * 0.02, 0.01) THEN 'UNDERBILLED'
                        ELSE 'OK' END AS result
       FROM chk c)
GROUP  BY result;

-- 2) Does the extra charge grow with the hours plugged in?
WITH paid_tariff AS (
  SELECT tariff_id, rate_per_kwh FROM tariffs
  WHERE  source = 'DERIVED_FROM_DATA' AND rate_per_kwh > 0),
chk AS (
  SELECT cs.total_minutes,
         ROUND(cs.energy_kwh * p.rate_per_kwh, 2)                 AS expected,
         cs.fee_billed - ROUND(cs.energy_kwh * p.rate_per_kwh, 2) AS diff
  FROM   charging_sessions cs JOIN paid_tariff p ON p.tariff_id = cs.tariff_id
  WHERE  cs.source = 'LOAD')
SELECT FLOOR(total_minutes / 60) AS plugged_hours,
       COUNT(*)                  AS sessions,
       SUM(CASE WHEN diff > GREATEST(expected * 0.02, 0.01) THEN 1 ELSE 0 END) AS overbilled,
       ROUND(MEDIAN(CASE WHEN diff > GREATEST(expected * 0.02, 0.01) THEN diff END), 2) AS median_extra_usd
FROM   chk
GROUP  BY FLOOR(total_minutes / 60)
ORDER  BY 1;

-- 3) Is the extra charge tied to particular sites?
WITH paid_tariff AS (
  SELECT tariff_id, rate_per_kwh FROM tariffs
  WHERE  source = 'DERIVED_FROM_DATA' AND rate_per_kwh > 0),
chk AS (
  SELECT c.site_id, cs.idle_minutes,
         ROUND(cs.energy_kwh * p.rate_per_kwh, 2)                 AS expected,
         cs.fee_billed - ROUND(cs.energy_kwh * p.rate_per_kwh, 2) AS diff
  FROM   charging_sessions cs
  JOIN   paid_tariff p ON p.tariff_id = cs.tariff_id
  JOIN   chargers c    ON c.charger_id = cs.charger_id
  WHERE  cs.source = 'LOAD')
SELECT REPLACE(s.site_name, 'PALO ALTO CA / ', '') AS site,
       COUNT(*) AS sessions,
       SUM(CASE WHEN diff > GREATEST(expected * 0.02, 0.01) THEN 1 ELSE 0 END) AS overbilled,
       ROUND(100 * AVG(CASE WHEN diff > GREATEST(expected * 0.02, 0.01) THEN 1 ELSE 0 END), 1) AS pct_overbilled,
       ROUND(AVG(idle_minutes)) AS avg_idle_min
FROM   chk JOIN sites s ON s.site_id = chk.site_id
GROUP  BY s.site_name
ORDER  BY pct_overbilled DESC;

-- 4) How much per hour? Linear regression of the extra amount on idle
--    hours and on plugged-in hours (overbilled sessions only). The
--    higher r2 shows which time the fee is charged on; slope = USD per
--    hour, and -intercept / slope = the free period before it starts.
WITH paid_tariff AS (
  SELECT tariff_id, rate_per_kwh FROM tariffs
  WHERE  source = 'DERIVED_FROM_DATA' AND rate_per_kwh > 0),
chk AS (
  SELECT cs.idle_minutes / 60  AS idle_h,
         cs.total_minutes / 60 AS plugged_h,
         cs.fee_billed - ROUND(cs.energy_kwh * p.rate_per_kwh, 2) AS diff,
         ROUND(cs.energy_kwh * p.rate_per_kwh, 2)                 AS expected
  FROM   charging_sessions cs JOIN paid_tariff p ON p.tariff_id = cs.tariff_id
  WHERE  cs.source = 'LOAD')
SELECT 'extra vs idle hours'    AS model,
       ROUND(REGR_SLOPE(diff, idle_h), 2)     AS usd_per_hour,
       ROUND(REGR_INTERCEPT(diff, idle_h), 2) AS intercept,
       ROUND(REGR_R2(diff, idle_h), 3)        AS r2,
       COUNT(*)                               AS n
FROM   chk WHERE diff > GREATEST(expected * 0.02, 0.01)
UNION ALL
SELECT 'extra vs plugged hours',
       ROUND(REGR_SLOPE(diff, plugged_h), 2),
       ROUND(REGR_INTERCEPT(diff, plugged_h), 2),
       ROUND(REGR_R2(diff, plugged_h), 3),
       COUNT(*)
FROM   chk WHERE diff > GREATEST(expected * 0.02, 0.01);

-- 5) Share overbilled by idle-time band: the jump between bands marks
--    the grace period after which the fee starts.
WITH paid_tariff AS (
  SELECT tariff_id, rate_per_kwh FROM tariffs
  WHERE  source = 'DERIVED_FROM_DATA' AND rate_per_kwh > 0),
chk AS (
  SELECT cs.idle_minutes,
         ROUND(cs.energy_kwh * p.rate_per_kwh, 2)                 AS expected,
         cs.fee_billed - ROUND(cs.energy_kwh * p.rate_per_kwh, 2) AS diff
  FROM   charging_sessions cs JOIN paid_tariff p ON p.tariff_id = cs.tariff_id
  WHERE  cs.source = 'LOAD'),
banded AS (
  SELECT c.*,
         CASE WHEN idle_minutes < 15  THEN '0: < 15 min'
              WHEN idle_minutes < 30  THEN '1: 15-30 min'
              WHEN idle_minutes < 60  THEN '2: 30-60 min'
              WHEN idle_minutes < 120 THEN '3: 1-2 h'
              WHEN idle_minutes < 240 THEN '4: 2-4 h'
              ELSE                         '5: 4 h +' END AS idle_time
  FROM   chk c)
SELECT idle_time,
       COUNT(*) AS sessions,
       ROUND(100 * AVG(CASE WHEN diff > GREATEST(expected * 0.02, 0.01) THEN 1 ELSE 0 END), 1) AS pct_overbilled,
       ROUND(MEDIAN(CASE WHEN diff > GREATEST(expected * 0.02, 0.01) THEN diff END), 2) AS median_extra_usd
FROM   banded
GROUP  BY idle_time
ORDER  BY idle_time;
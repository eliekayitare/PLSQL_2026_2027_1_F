-- =====================================================================
-- EV Charge Watch  |  05b_overstay_fee.sql
-- Overstay fee discovered in the data, added to the paid tariff.
--
-- Analysis of the loaded sessions (paid period):
--   * Sessions billed above the energy cost stayed plugged in ~100 min
--     after charging ended, against ~10 min for the rest.
--   * Below 30 idle minutes almost nobody paid extra (0.2-1.6%); from 30
--     minutes the share jumps to 47%, then 73-74% at 1-4 h, 52% at 4 h+.
--   * Extra charge regressed on idle hours: about 1.45 USD per hour
--     (r2 = 0.69).
-- Conclusion: an overstay fee of ~1.45 USD per idle hour after a
-- 30-minute grace period, applied to only part of the qualifying sessions.
--
-- Changes made:
--   1) TARIFFS gets idle_grace_minutes; the paid tariff gets the fee
--   2) BILLING_CHECKS accepts the five outcomes rule R4 distinguishes
--   3) Preview of rule R4 with those outcomes
-- =====================================================================

SET SERVEROUTPUT ON

-- 1) Grace period column (re-runnable)
DECLARE
  e_col_exists EXCEPTION;
  PRAGMA EXCEPTION_INIT (e_col_exists, -1430);
BEGIN
  EXECUTE IMMEDIATE 'ALTER TABLE tariffs ADD (idle_grace_minutes NUMBER(4) DEFAULT 0 NOT NULL '
                 || 'CONSTRAINT ck_tariffs_grace CHECK (idle_grace_minutes BETWEEN 0 AND 600))';
EXCEPTION
  WHEN e_col_exists THEN NULL;   -- column already there
END;
/

UPDATE tariffs
SET    idle_fee_per_hour  = 1.45,   -- estimated from the data (query B)
       idle_grace_minutes = 30      -- from query C
WHERE  source = 'DERIVED_FROM_DATA'
AND    rate_per_kwh > 0;

INSERT INTO audit_log (changed_by, action, table_name, record_id, new_value)
SELECT 1, 'UPDATE', 'TARIFFS', tariff_id,
       'Overstay fee 1.45 USD/h after 30 min idle, estimated from data'
FROM   tariffs
WHERE  source = 'DERIVED_FROM_DATA' AND rate_per_kwh > 0;

COMMIT;

-- 2) Five billing outcomes
ALTER TABLE billing_checks DROP CONSTRAINT ck_billchk_result;
ALTER TABLE billing_checks ADD CONSTRAINT ck_billchk_result CHECK (result IN
  ('OK',                    -- energy billed right, no overstay
   'OVERSTAY_CHARGED',      -- extra charge, idle past grace period: correct
   'OVERSTAY_NOT_CHARGED',  -- idle past grace period, no extra charge: lost revenue
   'OVERBILLED',            -- extra charge without an overstay: error
   'UNDERBILLED',           -- less than the energy cost: error
   'NO_TARIFF'));

-- 3) Tariffs after the change
SELECT tariff_id, rate_per_kwh, idle_fee_per_hour, idle_grace_minutes, valid_from, valid_to
FROM   tariffs ORDER BY valid_from;

-- 4) Preview of R4 with 5 outcomes (paid period only)
--    missed_usd = overstay fee that should have been charged but was not
WITH chk AS (
  SELECT cs.fee_billed,
         cs.idle_minutes,
         t.idle_fee_per_hour,
         ROUND(cs.energy_kwh * t.rate_per_kwh, 2)                           AS energy_fee,
         GREATEST(cs.idle_minutes - t.idle_grace_minutes, 0)               AS overstay_min
  FROM   charging_sessions cs
  JOIN   tariffs t ON t.tariff_id = cs.tariff_id
  WHERE  t.rate_per_kwh > 0),
classed AS (
  SELECT c.*,
         c.fee_billed - c.energy_fee                    AS diff,
         GREATEST(c.energy_fee * 0.02, 0.01)            AS tol,
         CASE
           WHEN c.fee_billed - c.energy_fee < -GREATEST(c.energy_fee * 0.02, 0.01) THEN 'UNDERBILLED'
           WHEN c.fee_billed - c.energy_fee <= GREATEST(c.energy_fee * 0.02, 0.01) THEN
                CASE WHEN c.overstay_min > 0 AND c.idle_fee_per_hour > 0
                     THEN 'OVERSTAY_NOT_CHARGED' ELSE 'OK' END
           ELSE CASE WHEN c.overstay_min > 0 THEN 'OVERSTAY_CHARGED' ELSE 'OVERBILLED' END
         END AS result
  FROM   chk c)
SELECT result,
       COUNT(*)                                                         AS sessions,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1)                AS pct,
       ROUND(SUM(diff), 2)                                              AS billed_minus_energy_usd,
       ROUND(SUM(CASE WHEN result = 'OVERSTAY_NOT_CHARGED'
                      THEN overstay_min / 60 * idle_fee_per_hour END), 2) AS missed_overstay_usd
FROM   classed
GROUP  BY result
ORDER  BY sessions DESC;

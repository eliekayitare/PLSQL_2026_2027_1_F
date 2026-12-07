-- =====================================================================
-- EV Charge Watch  |  05_derive_tariffs.sql
-- Tariffs derived from the data.
--
-- The source file contains fees but no price list, so the tariffs are
-- reconstructed from the sessions themselves:
--   * free period: from the first session up to the first paid session
--   * paid period: from the first paid session on, at the median fee per
--     kWh of paid sessions, rounded to the cent ($0.23)
-- Every session is then linked to the tariff in force when it started:
--   start_time >= valid_from AND (valid_to IS NULL OR start_time < valid_to)
-- Re-runnable: earlier DERIVED_FROM_DATA tariffs are removed first.
-- =====================================================================

SET SERVEROUTPUT ON

DECLARE
  l_first_data   DATE;
  l_first_paid   DATE;
  l_exact_rate   NUMBER;
  l_rate         tariffs.rate_per_kwh%TYPE;
  l_free_id      tariffs.tariff_id%TYPE;
  l_paid_id      tariffs.tariff_id%TYPE;
  l_free_linked  PLS_INTEGER;
  l_paid_linked  PLS_INTEGER;
  c_admin        CONSTANT NUMBER := 1;     -- user 1 = admin_main
BEGIN
  -- 1) Clean re-run
  UPDATE charging_sessions SET tariff_id = NULL
  WHERE  tariff_id IN (SELECT tariff_id FROM tariffs WHERE source = 'DERIVED_FROM_DATA');
  DELETE FROM billing_checks
  WHERE  tariff_id IN (SELECT tariff_id FROM tariffs WHERE source = 'DERIVED_FROM_DATA');
  DELETE FROM tariffs WHERE source = 'DERIVED_FROM_DATA';

  -- 2) Find the dates and the rate in the data
  SELECT TRUNC(MIN(start_time)) INTO l_first_data FROM charging_sessions;

  SELECT TRUNC(MIN(start_time)) INTO l_first_paid
  FROM   charging_sessions WHERE fee_billed > 0;

  -- sessions of 1 kWh or more, so cent rounding does not skew the median
  SELECT MEDIAN(fee_billed / energy_kwh) INTO l_exact_rate
  FROM   charging_sessions
  WHERE  fee_billed > 0 AND energy_kwh >= 1;

  l_rate := ROUND(l_exact_rate, 2);

  -- 3) Insert the two tariffs (site_id NULL = all sites)
  INSERT INTO tariffs (site_id, rate_per_kwh, idle_fee_per_hour, valid_from, valid_to,
                       status, source, proposed_by, approved_by)
  VALUES (NULL, 0, 0, l_first_data, l_first_paid,
          'ACTIVE', 'DERIVED_FROM_DATA', c_admin, c_admin)
  RETURNING tariff_id INTO l_free_id;

  INSERT INTO tariffs (site_id, rate_per_kwh, idle_fee_per_hour, valid_from, valid_to,
                       status, source, proposed_by, approved_by)
  VALUES (NULL, l_rate, 0, l_first_paid, NULL,
          'ACTIVE', 'DERIVED_FROM_DATA', c_admin, c_admin)
  RETURNING tariff_id INTO l_paid_id;

  -- 4) Link every session to the tariff in force at its start time
  UPDATE charging_sessions SET tariff_id = l_free_id WHERE start_time <  l_first_paid;
  l_free_linked := SQL%ROWCOUNT;
  UPDATE charging_sessions SET tariff_id = l_paid_id WHERE start_time >= l_first_paid;
  l_paid_linked := SQL%ROWCOUNT;

  INSERT INTO audit_log (changed_by, action, table_name, record_id, new_value)
  VALUES (c_admin, 'INSERT', 'TARIFFS', l_paid_id,
          'Derived from data: free until ' || TO_CHAR(l_first_paid, 'DD-MON-YYYY')
          || ', then ' || l_rate || ' USD/kWh');

  COMMIT;

  DBMS_OUTPUT.PUT_LINE('First session in data ........ ' || TO_CHAR(l_first_data, 'DD-MON-YYYY'));
  DBMS_OUTPUT.PUT_LINE('First paid session ........... ' || TO_CHAR(l_first_paid, 'DD-MON-YYYY'));
  DBMS_OUTPUT.PUT_LINE('Median fee per kWh ........... ' || ROUND(l_exact_rate, 4)
                       || '  -> tariff rate ' || l_rate || ' USD/kWh');
  DBMS_OUTPUT.PUT_LINE('Tariff ' || l_free_id || ' (free)  linked to ... '
                       || TO_CHAR(l_free_linked, 'FM999,999,990') || ' sessions');
  DBMS_OUTPUT.PUT_LINE('Tariff ' || l_paid_id || ' (' || l_rate || ') linked to ... '
                       || TO_CHAR(l_paid_linked, 'FM999,999,990') || ' sessions');
END;
/

-- ---------------------------------------------------------------------
-- Verification
-- ---------------------------------------------------------------------

-- a) The tariffs
SELECT tariff_id, rate_per_kwh, valid_from, valid_to, status, source
FROM   tariffs ORDER BY valid_from;

-- b) Did the price ever change? Months whose median is more than 2% away
--    from the tariff rate. No rows = one rate the whole time.
SELECT TO_CHAR(TRUNC(cs.start_time, 'MM'), 'YYYY-MM') AS month,
       COUNT(*)                                       AS paid_sessions,
       ROUND(MEDIAN(cs.fee_billed / cs.energy_kwh), 4) AS median_per_kwh
FROM   charging_sessions cs
JOIN   tariffs t ON t.tariff_id = cs.tariff_id
WHERE  cs.fee_billed > 0 AND cs.energy_kwh >= 1 AND t.rate_per_kwh > 0
GROUP  BY TRUNC(cs.start_time, 'MM'), t.rate_per_kwh
HAVING ABS(MEDIAN(cs.fee_billed / cs.energy_kwh) - t.rate_per_kwh) > t.rate_per_kwh * 0.02
ORDER  BY 1;

-- c) Preview of rule R4 on the loaded data (the permanent check is done
--    by TRG_BILLING_CHECK and stored in BILLING_CHECKS).
--    Tolerance: 2% of the expected fee, but never less than 1 cent,
--    because fees are rounded to the cent.
SELECT result,
       COUNT(*)                         AS sessions,
       ROUND(SUM(fee_billed - expected), 2) AS net_difference_usd
FROM  (SELECT cs.fee_billed,
              ROUND(cs.energy_kwh * t.rate_per_kwh, 2) AS expected,
              CASE
                WHEN ABS(cs.fee_billed - ROUND(cs.energy_kwh * t.rate_per_kwh, 2))
                     <= GREATEST(ROUND(cs.energy_kwh * t.rate_per_kwh, 2) * 0.02, 0.01) THEN 'OK'
                WHEN cs.fee_billed > ROUND(cs.energy_kwh * t.rate_per_kwh, 2)          THEN 'OVERBILLED'
                ELSE 'UNDERBILLED'
              END AS result
       FROM   charging_sessions cs
       JOIN   tariffs t ON t.tariff_id = cs.tariff_id)
GROUP  BY result
ORDER  BY sessions DESC;

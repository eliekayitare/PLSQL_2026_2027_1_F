-- =====================================================================
-- EV Charge Watch  |  12_reset_test_data.sql
-- Returns the database to its state after the load and the backfill.
--
-- Removes what the test scripts (07_tests, 08_tests) and the website
-- created, without touching the loaded Palo Alto data:
--   * sessions entered through the packages (source = 'APP'), with their
--     billing checks and disputes
--   * tariffs proposed in tests (MANUAL tariffs that were rejected or are
--     still waiting for approval)
--   * open charger alerts (zero-kWh streak, fault) resolved; chargers
--     back to ACTIVE
--   * the five test accounts back to ACTIVE
-- Loaded sessions, their billing checks, the derived tariffs, the
-- predictions with their CAPACITY_WARNING alerts, and the audit history
-- are kept.
-- =====================================================================

SET SERVEROUTPUT ON

DECLARE
  l_sessions  PLS_INTEGER;
  l_disputes  PLS_INTEGER;
  l_tariffs   PLS_INTEGER;
  l_alerts    PLS_INTEGER;
  l_chargers  PLS_INTEGER;
  l_users     PLS_INTEGER;
BEGIN
  -- Disputes and billing checks first: they reference the sessions
  DELETE FROM billing_disputes
  WHERE  session_id IN (SELECT session_id FROM charging_sessions WHERE source = 'APP');
  l_disputes := SQL%ROWCOUNT;

  DELETE FROM billing_checks
  WHERE  session_id IN (SELECT session_id FROM charging_sessions WHERE source = 'APP');

  -- TRG_SITE_TOTALS subtracts each deleted session from its site total
  DELETE FROM charging_sessions WHERE source = 'APP';
  l_sessions := SQL%ROWCOUNT;

  -- Tariffs proposed during testing (never in force for any session)
  DELETE FROM tariffs
  WHERE  source = 'MANUAL'
  AND    status IN ('REJECTED', 'PENDING_APPROVAL')
  AND    tariff_id NOT IN (SELECT tariff_id FROM charging_sessions WHERE tariff_id IS NOT NULL);
  l_tariffs := SQL%ROWCOUNT;

  -- Charger alerts from the tests; capacity warnings belong to the prediction
  UPDATE charger_alerts SET status = 'RESOLVED'
  WHERE  status = 'OPEN' AND alert_type <> 'CAPACITY_WARNING';
  l_alerts := SQL%ROWCOUNT;

  UPDATE chargers SET status = 'ACTIVE' WHERE status <> 'ACTIVE';
  l_chargers := SQL%ROWCOUNT;

  UPDATE app_users SET status = 'ACTIVE' WHERE user_id BETWEEN 1 AND 5 AND status <> 'ACTIVE';
  l_users := SQL%ROWCOUNT;

  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Test sessions removed ......... ' || l_sessions);
  DBMS_OUTPUT.PUT_LINE('Their disputes removed ........ ' || l_disputes);
  DBMS_OUTPUT.PUT_LINE('Test tariffs removed .......... ' || l_tariffs);
  DBMS_OUTPUT.PUT_LINE('Alerts resolved ............... ' || l_alerts);
  DBMS_OUTPUT.PUT_LINE('Chargers set back to ACTIVE ... ' || l_chargers);
  DBMS_OUTPUT.PUT_LINE('Test accounts reactivated ..... ' || l_users);
END;
/

-- State after the reset: only loaded sessions remain, nothing is open
SELECT source, COUNT(*) AS sessions FROM charging_sessions GROUP BY source;

SELECT (SELECT COUNT(*) FROM charger_alerts WHERE status = 'OPEN'
                                            AND   alert_type <> 'CAPACITY_WARNING') AS open_charger_alerts,
       (SELECT COUNT(*) FROM charger_alerts WHERE status = 'OPEN'
                                            AND   alert_type = 'CAPACITY_WARNING')  AS open_capacity_warnings,
       (SELECT COUNT(*) FROM chargers       WHERE status <> 'ACTIVE')  AS chargers_not_active,
       (SELECT COUNT(*) FROM app_users      WHERE user_id <= 5
                                            AND   status <> 'ACTIVE')  AS inactive_test_users
FROM   dual;

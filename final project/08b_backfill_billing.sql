-- =====================================================================
-- EV Charge Watch  |  08b_backfill_billing.sql
-- One-time billing check of the historical sessions.
--
-- Insert triggers fire only for new rows, so the sessions loaded before
-- TRG_BILLING_CHECK existed have no BILLING_CHECKS row. This block applies
-- the same rule R4 logic (pkg_billing.classify + record_check) to every
-- session without a check, in batches of 5,000, and flags the sessions
-- with a billing error.
-- The two audit triggers are disabled during the run and re-enabled at
-- the end: one summary row replaces ~10,000 individual dispute entries,
-- keeping AUDIT_LOG readable.
-- =====================================================================

SET SERVEROUTPUT ON SIZE UNLIMITED

ALTER TRIGGER trg_audit_sessions DISABLE;
ALTER TRIGGER trg_audit_disputes DISABLE;

DECLARE
  CURSOR c_todo IS
    SELECT cs.session_id, cs.tariff_id, cs.energy_kwh, cs.fee_billed, cs.idle_minutes
    FROM   charging_sessions cs
    WHERE  NOT EXISTS (SELECT 1 FROM billing_checks b WHERE b.session_id = cs.session_id);

  TYPE t_rows IS TABLE OF c_todo%ROWTYPE;
  TYPE t_num  IS TABLE OF NUMBER INDEX BY PLS_INTEGER;

  l_rows      t_rows;
  l_flag_ids  t_num;
  l_expected  NUMBER;
  l_result    VARCHAR2(30);
  l_checked   PLS_INTEGER := 0;
  l_flagged   PLS_INTEGER := 0;
  l_started   TIMESTAMP := SYSTIMESTAMP;
BEGIN
  OPEN c_todo;
  LOOP
    FETCH c_todo BULK COLLECT INTO l_rows LIMIT 5000;
    EXIT WHEN l_rows.COUNT = 0;
    l_flag_ids.DELETE;

    FOR i IN 1 .. l_rows.COUNT LOOP
      pkg_billing.classify(l_rows(i).tariff_id, l_rows(i).energy_kwh, l_rows(i).fee_billed,
                           l_rows(i).idle_minutes, l_expected, l_result);
      pkg_billing.record_check(l_rows(i).session_id, l_rows(i).tariff_id, l_rows(i).fee_billed,
                               l_expected, l_result);
      IF pkg_billing.is_error(l_result) THEN
        l_flag_ids(l_flag_ids.COUNT + 1) := l_rows(i).session_id;
      END IF;
    END LOOP;

    FORALL k IN 1 .. l_flag_ids.COUNT
      UPDATE charging_sessions SET status = 'FLAGGED' WHERE session_id = l_flag_ids(k);

    l_checked := l_checked + l_rows.COUNT;
    l_flagged := l_flagged + l_flag_ids.COUNT;
    COMMIT;
  END LOOP;
  CLOSE c_todo;

  INSERT INTO audit_log (changed_by, action, table_name, new_value)
  VALUES (1, 'UPDATE', 'BILLING_CHECKS',
          'Backfill: ' || l_checked || ' sessions checked, ' || l_flagged || ' flagged');
  COMMIT;

  DBMS_OUTPUT.PUT_LINE('Sessions checked ... ' || TO_CHAR(l_checked, 'FM999,999,990'));
  DBMS_OUTPUT.PUT_LINE('Sessions flagged ... ' || TO_CHAR(l_flagged, 'FM999,999,990'));
  DBMS_OUTPUT.PUT_LINE('Took ' || EXTRACT(MINUTE FROM (SYSTIMESTAMP - l_started)) || ' min '
                       || ROUND(EXTRACT(SECOND FROM (SYSTIMESTAMP - l_started))) || ' s');
END;
/

ALTER TRIGGER trg_audit_sessions ENABLE;
ALTER TRIGGER trg_audit_disputes ENABLE;

-- Billing results and disputes after the backfill
SELECT result,
       COUNT(*)                                          AS sessions,
       ROUND(100 * RATIO_TO_REPORT(COUNT(*)) OVER (), 1) AS pct,
       ROUND(SUM(difference), 2)                         AS total_difference_usd
FROM   billing_checks
GROUP  BY result
ORDER  BY sessions DESC;

SELECT status, opened_reason, COUNT(*) AS disputes
FROM   billing_disputes
GROUP  BY status, opened_reason
ORDER  BY disputes DESC;

-- =====================================================================
-- EV Charge Watch  |  08_tests.sql
-- Test cases for the triggers and the audit history.
--
--   * three sessions on one charger: billed correctly (OK), overbilled
--     (FLAGGED + dispute), and an unbilled overstay (OVERSTAY_NOT_CHARGED)
--   * three zero-kWh sessions in a row on another charger: an alert is
--     raised and the charger moves to NEEDS_INSPECTION
--   * the site totals, the trigger list and the latest audit entries
-- Two active Level 2 chargers are picked at run time.
-- =====================================================================

SET SERVEROUTPUT ON
SET DEFINE ON
SET VERIFY OFF

COLUMN c1 NEW_VALUE chb NOPRINT
COLUMN c2 NEW_VALUE chz NOPRINT
SELECT MAX(charger_id) AS c1 FROM chargers WHERE port_level = 'LEVEL_2' AND status = 'ACTIVE';
SELECT MAX(charger_id) AS c2 FROM chargers WHERE port_level = 'LEVEL_2' AND status = 'ACTIVE'
                                             AND charger_id < &chb;
PROMPT ===== Billing tests on charger &chb, zero-kWh tests on charger &chz

PROMPT ===== TRG_BILLING_CHECK 1: 18 kWh x 0.23 = 4.14, billed 4.14 -> OK
EXEC pkg_operator.record_session(2, &chb, SYSTIMESTAMP - INTERVAL '12' HOUR, SYSTIMESTAMP - INTERVAL '9' HOUR, 18, 4.14);

PROMPT ===== TRG_BILLING_CHECK 2: same energy, billed 6.10 -> OVERBILLED, FLAGGED, dispute
EXEC pkg_operator.record_session(2, &chb, SYSTIMESTAMP - INTERVAL '9' HOUR, SYSTIMESTAMP - INTERVAL '6' HOUR, 18, 6.10);

PROMPT ===== TRG_BILLING_CHECK 3: plugged 3 h, charged 2 h (60 min idle), no overstay fee -> OVERSTAY_NOT_CHARGED
EXEC pkg_operator.record_session(p_user_id => 2, p_charger_id => &chb, p_start => SYSTIMESTAMP - INTERVAL '6' HOUR, p_end => SYSTIMESTAMP - INTERVAL '3' HOUR, p_kwh => 12, p_fee => 2.76, p_charging_minutes => 120);

PROMPT ===== TRG_CHARGER_HEALTH: three 0 kWh sessions in a row on charger &chz
EXEC pkg_operator.record_session(2, &chz, SYSTIMESTAMP - INTERVAL '3' HOUR, SYSTIMESTAMP - INTERVAL '170' MINUTE, 0, 0);
EXEC pkg_operator.record_session(2, &chz, SYSTIMESTAMP - INTERVAL '2' HOUR, SYSTIMESTAMP - INTERVAL '110' MINUTE, 0, 0);
EXEC pkg_operator.record_session(2, &chz, SYSTIMESTAMP - INTERVAL '1' HOUR, SYSTIMESTAMP - INTERVAL '50' MINUTE, 0, 0);

SELECT charger_id, status FROM chargers WHERE charger_id = &chz;
SELECT alert_id, charger_id, alert_type, status, message
FROM   charger_alerts ORDER BY alert_id DESC FETCH FIRST 1 ROWS ONLY;

PROMPT ===== TRG_SITE_TOTALS: the site total includes the new sessions
SELECT s.site_name, s.total_kwh, s.total_revenue
FROM   sites s JOIN chargers c ON c.site_id = s.site_id
WHERE  c.charger_id = &chb;

PROMPT ===== The triggers
SELECT trigger_name, triggering_event, table_name FROM user_triggers ORDER BY table_name, trigger_name;

PROMPT ===== Audit history: who, what, when
SELECT TO_CHAR(a.changed_at, 'DD-MON HH24:MI:SS') AS changed_at,
       u.username AS changed_by, a.action, a.table_name, a.record_id, a.new_value
FROM   audit_log a LEFT JOIN app_users u ON u.user_id = a.changed_by
ORDER  BY a.audit_id DESC
FETCH FIRST 8 ROWS ONLY;

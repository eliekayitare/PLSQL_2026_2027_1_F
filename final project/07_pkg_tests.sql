-- =====================================================================
-- EV Charge Watch  |  07_tests.sql
-- Test cases for business rules R1-R8.
--
-- Each rule is first violated on purpose, then satisfied, so the output
-- shows both the custom error and the successful case. Expected errors:
-- R1 ORA-20011, R2 ORA-20012, R5 ORA-20015, R3 ORA-20013, R7 ORA-20017,
-- R6 ORA-20016, R8 ORA-20002 (wrong role) and ORA-20018 (amount).
-- Users: 1 admin, 2 operator, 3 billing officer, 4 inactive billing
-- officer, 5 driver. Charger and record ids are looked up at run time.
-- =====================================================================

SET SERVEROUTPUT ON
SET DEFINE ON
SET VERIFY OFF

-- Pick an active Level 2 charger for the tests
COLUMN cid NEW_VALUE ch NOPRINT
SELECT MIN(charger_id) AS cid FROM chargers WHERE port_level = 'LEVEL_2' AND status = 'ACTIVE';
PROMPT ===== Using charger &ch

PROMPT ===== Correct session: 2 h, 10 kWh, 2.30 USD, for driver 5
EXEC pkg_operator.record_session(p_user_id => 2, p_charger_id => &ch, p_start => SYSTIMESTAMP - INTERVAL '5' HOUR, p_end => SYSTIMESTAMP - INTERVAL '3' HOUR, p_kwh => 10, p_fee => 2.30, p_driver_id => 5);

PROMPT ===== R1: 95 kWh in 1 hour on a 7.2 kW port
EXEC pkg_operator.record_session(2, &ch, SYSTIMESTAMP - INTERVAL '2' HOUR, SYSTIMESTAMP - INTERVAL '1' HOUR, 95, 21.85);

PROMPT ===== R2: session ends before it starts
EXEC pkg_operator.record_session(2, &ch, SYSTIMESTAMP - INTERVAL '1' HOUR, SYSTIMESTAMP - INTERVAL '2' HOUR, 5, 1.15);

PROMPT ===== R5: same charger, overlapping the correct session
EXEC pkg_operator.record_session(2, &ch, SYSTIMESTAMP - INTERVAL '4' HOUR, SYSTIMESTAMP - INTERVAL '2' HOUR, 8, 1.84);

PROMPT ===== R3: charger set OUT_OF_SERVICE, then a session is tried
EXEC pkg_operator.set_charger_status(2, &ch, 'OUT_OF_SERVICE');
EXEC pkg_operator.record_session(2, &ch, SYSTIMESTAMP - INTERVAL '1' HOUR, SYSTIMESTAMP - INTERVAL '30' MINUTE, 2, 0.46);
EXEC pkg_operator.set_charger_status(2, &ch, 'ACTIVE');

PROMPT ===== R7: rate 0.40 from next month is 74% above 0.23 -> saved as PENDING_APPROVAL
EXEC pkg_billing.propose_tariff(p_user_id => 3, p_rate => 0.40, p_valid_from => TRUNC(SYSDATE) + 30);

PROMPT ===== R6: another tariff while one is waiting / overlapping
EXEC pkg_billing.propose_tariff(p_user_id => 3, p_rate => 0.25, p_valid_from => TRUNC(SYSDATE) + 10);

PROMPT ===== Admin rejects the pending tariff (keeps 0.23 in force)
COLUMN tid NEW_VALUE t NOPRINT
SELECT MAX(tariff_id) AS tid FROM tariffs WHERE status = 'PENDING_APPROVAL';
EXEC pkg_billing.decide_tariff(p_admin_id => 1, p_tariff_id => &t, p_decision => 'REJECT');

PROMPT ===== Driver 5 disputes the correct session
COLUMN sid NEW_VALUE s NOPRINT
SELECT MAX(session_id) AS sid FROM charging_sessions WHERE user_id = 5;
EXEC pkg_driver.raise_dispute(p_user_id => 5, p_session_id => &s, p_claimed_amount => 1.00, p_reason => 'Charger stopped early but I paid for the full session');

COLUMN did NEW_VALUE d NOPRINT
SELECT MAX(dispute_id) AS did FROM billing_disputes WHERE session_id = &s;

PROMPT ===== R8: the driver tries to approve their own refund (wrong role)
EXEC pkg_billing.approve_refund(p_user_id => 5, p_dispute_id => &d, p_amount => 1.00);

PROMPT ===== R8: refund 9.00 on a 2.30 bill
EXEC pkg_billing.approve_refund(p_user_id => 3, p_dispute_id => &d, p_amount => 9.00);

PROMPT ===== R8 done right: billing officer refunds 1.00
EXEC pkg_billing.approve_refund(p_user_id => 3, p_dispute_id => &d, p_amount => 1.00, p_note => 'Partial refund: session cut short');

PROMPT ===== Result
SELECT d.dispute_id, d.session_id, d.opened_reason, d.status, d.claimed_amount,
       d.refund_amount, d.resolved_by, d.claim_reason
FROM   billing_disputes d WHERE d.dispute_id = &d;

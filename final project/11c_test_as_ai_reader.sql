-- =====================================================================
-- EV Charge Watch  |  11c_test_as_ai_reader.sql
-- Test cases for the AI_READER account, executed while connected as
-- AI_READER.
--
-- Statements 1-2 succeed: the account can see its own privileges and read
-- the three AI views. Statements 3-5 are refused by design (ORA-00942 /
-- ORA-01031): base tables, driver accounts, writes and packages are all
-- out of reach, which is the isolation the AI module relies on.
-- =====================================================================

-- 1) Who am I, and what may I do?
SELECT USER FROM dual;
SELECT * FROM session_privs;

-- 2) The three AI views work
SELECT * FROM v_ai_billing_summary WHERE yr = 2019 ORDER BY error_pct DESC;
SELECT * FROM v_ai_charger_health  WHERE open_alerts > 0;

-- 3) A base table is invisible        -> ORA-00942: table or view does not exist
SELECT * FROM rena.charging_sessions WHERE ROWNUM <= 5;

-- 4) Driver accounts are invisible    -> ORA-00942
SELECT username, email FROM rena.app_users;

-- 5) No writing, no packages          -> ORA-00942 / ORA-01031
UPDATE rena.app_users SET status = 'INACTIVE' WHERE user_id = 1;
EXEC rena.pkg_billing.approve_refund(3, 1, 1);

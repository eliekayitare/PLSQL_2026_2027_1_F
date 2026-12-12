-- =====================================================================
-- SokoTrust | 80_unlock_account.sql   (run as SOKOTRUST)
-- Reactivates an account that was locked after too many failed logins
-- (MAX_FAILED_LOGINS in SYSTEM_CONFIG). Normally an administrator does
-- this on the User Management page; this script is the way back in when
-- the locked account is the only administrator.
--   sqlplus sokotrust/"SokoTrust#2026"@localhost:1521/XEPDB1 "@80_unlock_account.sql" admin
-- The change is written to AUDIT_LOGS with database user SOKOTRUST.
-- =====================================================================
SET VERIFY OFF
SET SERVEROUTPUT ON
DEFINE uname = '&1'

BEGIN
  UPDATE users SET account_status = 'ACTIVE', failed_logins = 0
   WHERE username = LOWER(TRIM('&uname'));
  DBMS_OUTPUT.PUT_LINE(SQL%ROWCOUNT || ' account(s) reactivated: &uname');
END;
/
COMMIT;

SELECT username, account_status, failed_logins FROM users WHERE username = LOWER(TRIM('&uname'));
EXIT

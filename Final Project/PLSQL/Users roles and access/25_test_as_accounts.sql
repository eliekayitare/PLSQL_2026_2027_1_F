-- STEP 2 test, part 2: the two connection accounts. Run this file TWICE: once connected as OUTAGE_GUEST, once as OUTAGE_ADMIN
-- (create the two connections in SQL Developer with the passwords from 20_dba_roles_accounts.sql, service name XEPDB1).
-- Expected results are written next to each check.
SET SERVEROUTPUT ON SIZE UNLIMITED
ALTER SESSION SET CURRENT_SCHEMA = EKDEV;
DECLARE
  r CLOB;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Connected as: ' || SYS_CONTEXT('USERENV', 'SESSION_USER'));
  r := pkg_session.start_guest('demo-session');
  DBMS_OUTPUT.PUT_LINE('start_guest      -> ' || r);                     -- expect OK, role GUEST, in both accounts
  r := pkg_session.login_admin('admin');
  DBMS_OUTPUT.PUT_LINE('login_admin      -> ' || r);                     -- OUTAGE_GUEST: ERROR E014.  OUTAGE_ADMIN: OK, role ADMIN
  r := pkg_advisor.check_activity_at_place('Gisenyi', NULL, 'Average urban home', NULL, 'account test');
  DBMS_OUTPUT.PUT_LINE('advisor answer   -> ' || SUBSTR(r, 1, 90) || ' ...');   -- expect status OK in both accounts
END;
/
-- Direct table access must be closed for BOTH accounts. Expect: ORA-00942 table or view does not exist.
SELECT COUNT(*) FROM ekdev.sector;
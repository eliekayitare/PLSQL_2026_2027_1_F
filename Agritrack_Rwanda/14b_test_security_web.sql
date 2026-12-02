/* =====================================================================
   AgriTrack Rwanda - 14b_test_web_account.sql
   Proves the least-privilege idea: the website account can run the
   packages, but cannot touch any table directly.

   ===================================================================== */

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- Test A: reading a table directly  -> must FAIL
-- expected: ORA-00942: table or view does not exist
-- ---------------------------------------------------------------------
SELECT COUNT(*) FROM agritrack.farmer;

-- ---------------------------------------------------------------------
-- Test B: deleting directly  -> must FAIL
-- expected: ORA-00942: table or view does not exist
-- ---------------------------------------------------------------------
DELETE FROM agritrack.harvest;

-- ---------------------------------------------------------------------
-- Test C: using the package  -> must WORK
-- expected: Logged in through the website account as aline (ANALYST)
-- ---------------------------------------------------------------------
BEGIN
  pkg_security.login('aline', 'Analyst#2026');
  DBMS_OUTPUT.PUT_LINE('Logged in through the website account as ' ||
                       pkg_security.get_username || ' (' || pkg_security.get_role || ')');
  pkg_security.logout;
END;
/

-- ---------------------------------------------------------------------
-- Test D: the package still checks the role  -> must FAIL with a clear message
-- expected: ORA-20004: Access denied: ANALYST cannot add harvests ...
-- ---------------------------------------------------------------------
BEGIN
  pkg_security.login('aline', 'Analyst#2026');
  pkg_security.require_role('ADMIN,DATA_ENTRY', 'add harvests');
END;
/
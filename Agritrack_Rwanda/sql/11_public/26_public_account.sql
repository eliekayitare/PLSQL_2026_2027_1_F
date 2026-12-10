/* =====================================================================
   AgriTrack Rwanda - 26_public_account.sql
   The PUBLIC account: what the open home page (graphs, prediction,
   Ask the AI) uses. Nobody logs in to read public statistics.

   AGRITRACK_PUBLIC may only:
     - connect (CREATE SESSION)
     - SELECT from the V_PUB_* views (granted in file 27 by AGRITRACK)
   No tables, no packages, no INSERT / UPDATE / DELETE. Even if someone
   tricked the AI into writing a harmful SQL statement, Oracle itself
   would refuse it: this is the second wall behind the website's checks.

   Run as: SYSTEM (Agritrack_admin) on XEPDB1  (F5) - before 27
   Safe to re-run.
   ===================================================================== */

DECLARE
  v_n PLS_INTEGER;
BEGIN
  SELECT COUNT(*) INTO v_n FROM dba_users WHERE username = 'AGRITRACK_PUBLIC';
  IF v_n = 0 THEN
    EXECUTE IMMEDIATE 'CREATE USER agritrack_public IDENTIFIED BY "PublicAUCA2025"';
  END IF;
END;
/

-- only the right to connect; no tablespace quota, so it can never create anything
GRANT CREATE SESSION TO agritrack_public;
ALTER USER agritrack_public QUOTA 0 ON users;

-- what it can do (expected: only CREATE SESSION)
SELECT privilege FROM dba_sys_privs WHERE grantee = 'AGRITRACK_PUBLIC';
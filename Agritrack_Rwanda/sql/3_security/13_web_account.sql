-- ---------------------------------------------------------------------
-- 1. Create the account (drop it first if it already exists)
-- ---------------------------------------------------------------------
BEGIN
  FOR u IN (SELECT username FROM dba_users WHERE username = 'AGRITRACK_WEB') LOOP
    EXECUTE IMMEDIATE 'DROP USER agritrack_web CASCADE';
  END LOOP;
END;
/

CREATE USER agritrack_web IDENTIFIED BY "WebAUCA2025";

-- ---------------------------------------------------------------------
-- 2. System privilege: only the right to connect
-- ---------------------------------------------------------------------
GRANT CREATE SESSION TO agritrack_web;

-- ---------------------------------------------------------------------
-- 3. Object privileges: EXECUTE on the packages, nothing on tables.
--    More packages will be added here later (data entry, reports, AI).
-- ---------------------------------------------------------------------
GRANT EXECUTE ON agritrack.pkg_errors   TO agritrack_web;
GRANT EXECUTE ON agritrack.pkg_security TO agritrack_web;

-- short names, so the website can write  pkg_security.login(...)
-- instead of  agritrack.pkg_security.login(...)
CREATE OR REPLACE SYNONYM agritrack_web.pkg_errors   FOR agritrack.pkg_errors;
CREATE OR REPLACE SYNONYM agritrack_web.pkg_security FOR agritrack.pkg_security;

-- ---------------------------------------------------------------------
-- 4. Check: what can AGRITRACK_WEB do?
--    expected:  CREATE SESSION  +  EXECUTE on PKG_ERRORS, PKG_SECURITY
--    (and no SELECT / INSERT / UPDATE / DELETE on any table)
-- ---------------------------------------------------------------------
SELECT 'SYSTEM'  AS kind, privilege, NULL AS object_name
FROM   dba_sys_privs
WHERE  grantee = 'AGRITRACK_WEB'
UNION ALL
SELECT 'OBJECT', privilege, owner || '.' || table_name
FROM   dba_tab_privs
WHERE  grantee = 'AGRITRACK_WEB'
ORDER  BY 1, 3;
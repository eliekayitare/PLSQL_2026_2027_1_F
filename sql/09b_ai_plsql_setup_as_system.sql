-- =====================================================================
-- Food Safe Watch - 09b_ai_plsql_setup_as_system.sql
-- Run as SYSTEM (XEPDB1), AFTER 09a and 09_ai_views.sql.
--
-- The AI runs INSIDE the database (brief section 9: "from PL/SQL by calling a
-- free local Ollama model"). For that, AI_READER needs two more things:
--   1. the right to create its own code (the package pkg_ask)
--   2. permission to call Ollama on this computer (localhost, port 11434)
-- It still gets NO right to change any data and NO access to the tables.
-- =====================================================================

-- 1. AI_READER may create its own package (code, not data)
GRANT CREATE PROCEDURE TO ai_reader;

-- 2. AI_READER may use UTL_HTTP (Oracle's tool for calling a web address).
--    If this line gives ORA-01031, skip it: UTL_HTTP is usually already
--    available to everyone (PUBLIC) - the check at the end shows it.
GRANT EXECUTE ON SYS.UTL_HTTP TO ai_reader;

-- 3. Network permission (ACL): AI_READER may open HTTP connections to
--    Ollama on this computer ONLY - no other address, no other port.
--    If this block gives PLS-00201 (DBMS_NETWORK_ACL_ADMIN must be declared),
--    run this block again connected as SYS AS SYSDBA (see the explanation).
BEGIN
  DBMS_NETWORK_ACL_ADMIN.APPEND_HOST_ACE(
    host       => 'localhost',
    lower_port => 11434,
    upper_port => 11434,
    ace        => xs$ace_type(privilege_list => xs$name_list('connect', 'http'),
                              principal_name => 'AI_READER',
                              principal_type => xs_acl.ptype_db));
  DBMS_NETWORK_ACL_ADMIN.APPEND_HOST_ACE(
    host       => '127.0.0.1',
    lower_port => 11434,
    upper_port => 11434,
    ace        => xs$ace_type(privilege_list => xs$name_list('connect', 'http'),
                              principal_name => 'AI_READER',
                              principal_type => xs_acl.ptype_db));
END;
/

-- Checks
SELECT grantee, privilege FROM dba_sys_privs WHERE grantee = 'AI_READER' ORDER BY privilege;
-- expected: CREATE PROCEDURE, CREATE SESSION (and nothing that changes data)

SELECT grantee FROM dba_tab_privs WHERE table_name = 'UTL_HTTP' AND grantee IN ('PUBLIC', 'AI_READER');
-- expected: PUBLIC and/or AI_READER

SELECT host, lower_port, upper_port, principal, privilege
FROM   dba_host_aces
WHERE  principal = 'AI_READER';
-- expected: 4 rows (localhost and 127.0.0.1, port 11434, privileges CONNECT and HTTP)

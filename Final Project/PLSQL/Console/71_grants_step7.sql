-- 71_grants_step7.sql
GRANT EXECUTE ON pkg_console TO role_advisor_guest;
GRANT EXECUTE ON pkg_console TO role_advisor_admin;

SELECT grantee,table_name,privilege
  FROM user_tab_privs_made
 WHERE grantee IN ('ROLE_ADVISOR_GUEST','ROLE_ADVISOR_ADMIN')
   AND table_name='PKG_CONSOLE'
 ORDER BY grantee;

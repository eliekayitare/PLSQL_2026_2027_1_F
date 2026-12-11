-- 64_grants_step6.sql
GRANT EXECUTE ON pkg_tools TO role_advisor_guest;
GRANT EXECUTE ON pkg_render TO role_advisor_guest;

SELECT grantee,table_name,privilege
  FROM user_tab_privs_made
 WHERE grantee='ROLE_ADVISOR_GUEST'
   AND table_name IN ('PKG_TOOLS','PKG_RENDER')
 ORDER BY table_name;

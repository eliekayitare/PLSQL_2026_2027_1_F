-- 53_grants_step5.sql
GRANT EXECUTE ON pkg_contrib TO role_advisor_guest;
GRANT EXECUTE ON pkg_admin TO role_advisor_admin;

SELECT grantee, table_name, privilege
  FROM user_tab_privs_made
 WHERE grantee IN ('ROLE_ADVISOR_GUEST', 'ROLE_ADVISOR_ADMIN')
   AND table_name IN ('PKG_CONTRIB', 'PKG_ADMIN')
 ORDER BY grantee, table_name;

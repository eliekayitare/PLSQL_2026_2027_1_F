-- =====================================================================
-- SokoTrust | 40_security_grants.sql   (run as SOKOTRUST)
-- Least privilege:
--   SOKO_APP: EXECUTE on API packages + SELECT on views and lookup tables.
--             No INSERT/UPDATE/DELETE on any table: every change must go
--             through a package (and therefore through role checks).
--   SOKO_AI : SELECT on the AI_* views only. Nothing else.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR EXIT FAILURE

-- Packages the web application may call
GRANT EXECUTE ON security_pkg  TO soko_app;
GRANT EXECUTE ON seller_pkg    TO soko_app;
GRANT EXECUTE ON order_pkg     TO soko_app;
GRANT EXECUTE ON payment_pkg   TO soko_app;
GRANT EXECUTE ON complaint_pkg TO soko_app;
GRANT EXECUTE ON review_pkg    TO soko_app;
GRANT EXECUTE ON officer_pkg   TO soko_app;
GRANT EXECUTE ON report_pkg    TO soko_app;

-- Read access for screens: every V_* view plus small lookup tables
BEGIN
  FOR v IN (SELECT view_name FROM user_views WHERE view_name LIKE 'V\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO soko_app';
  END LOOP;
END;
/
GRANT SELECT ON districts       TO soko_app;
GRANT SELECT ON roles           TO soko_app;
GRANT SELECT ON system_config   TO soko_app;
GRANT SELECT ON violation_types TO soko_app;

-- AI assistant: approved views only
BEGIN
  FOR v IN (SELECT view_name FROM user_views WHERE view_name LIKE 'AI\_%' ESCAPE '\') LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO soko_ai';
  END LOOP;
END;
/

-- Evidence: list what each account can do
SELECT grantee, table_name, privilege FROM user_tab_privs_made
 WHERE grantee IN ('SOKO_APP','SOKO_AI') ORDER BY grantee, table_name;

PROMPT 40_security_grants.sql completed

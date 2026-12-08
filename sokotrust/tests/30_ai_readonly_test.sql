-- =====================================================================
-- SokoTrust | tests/30_ai_readonly_test.sql
-- Run as the AI account:
--   sqlplus soko_ai/"SokoAI#2026"@localhost:1521/FREEPDB1 @tests/30_ai_readonly_test.sql
-- Proves the AI assistant account can read approved views but cannot
-- modify anything or read raw tables. Prints PASS/FAIL from real outcomes.
-- =====================================================================
SET SERVEROUTPUT ON
SPOOL tests/ai_readonly_test.log
DECLARE
  PROCEDURE t(p_id VARCHAR2, p_desc VARCHAR2, p_sql VARCHAR2, p_should_fail BOOLEAN) IS
    v NUMBER;
  BEGIN
    BEGIN
      IF UPPER(LTRIM(p_sql)) LIKE 'SELECT%' THEN
        EXECUTE IMMEDIATE p_sql INTO v;
      ELSE
        EXECUTE IMMEDIATE p_sql;
      END IF;
      DBMS_OUTPUT.PUT_LINE(p_id || ' ' || CASE WHEN p_should_fail THEN 'FAIL' ELSE 'PASS' END
                           || '  ' || p_desc || ' -> succeeded' || CASE WHEN v IS NOT NULL THEN ' (value ' || v || ')' END);
    EXCEPTION
      WHEN OTHERS THEN
        DBMS_OUTPUT.PUT_LINE(p_id || ' ' || CASE WHEN p_should_fail THEN 'PASS' ELSE 'FAIL' END
                             || '  ' || p_desc || ' -> ' || SQLERRM);
    END;
    ROLLBACK;
  END t;
BEGIN
  DBMS_OUTPUT.PUT_LINE('Connected as ' || USER);
  t('AI01', 'SELECT approved view AI_KPIS',              'SELECT total_sellers FROM sokotrust.ai_kpis', FALSE);
  t('AI02', 'SELECT approved view AI_COMPLAINT_FORECAST', 'SELECT COUNT(*) FROM sokotrust.ai_complaint_forecast', FALSE);
  t('AI03', 'SELECT raw table USERS (not approved)',     'SELECT COUNT(*) FROM sokotrust.users', TRUE);
  t('AI04', 'SELECT raw table AUDIT_LOGS (not approved)', 'SELECT COUNT(*) FROM sokotrust.audit_logs', TRUE);
  t('AI05', 'INSERT into VIOLATIONS',  'INSERT INTO sokotrust.violations (seller_id, violation_type, description) VALUES (1, ''OTHER'', ''x'')', TRUE);
  t('AI06', 'UPDATE through an AI view', 'UPDATE sokotrust.ai_seller_compliance SET seller_status = ''ACTIVE''', TRUE);
  t('AI07', 'DELETE through an AI view', 'DELETE FROM sokotrust.ai_violations', TRUE);
  t('AI08', 'EXECUTE a package (suspend seller)', 'BEGIN sokotrust.officer_pkg.suspend_seller(1, 1, ''x''); END;', TRUE);
  t('AI09', 'CREATE TABLE in own schema', 'CREATE TABLE ai_scratch (x NUMBER)', TRUE);
END;
/
SELECT privilege FROM session_privs;
SELECT owner, table_name, privilege FROM user_tab_privs WHERE grantee = USER ORDER BY table_name;
SPOOL OFF

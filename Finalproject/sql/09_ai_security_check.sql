SET DEFINE OFF;
SET SERVEROUTPUT ON;

-- 1. Verify exact object privileges granted to AI_READER
SELECT grantee, table_name, privilege
FROM user_tab_privs
WHERE grantee = 'AI_READER'
ORDER BY table_name, privilege;

-- 2. Run Natural-Language AI Assistant query against masked views
BEGIN
    pkg_dsms_ai_assistant.ask_dsms('What are the UK DVSA historical pass rates by age group and gender?');
    pkg_dsms_ai_assistant.ask_dsms('Which students are high risk of failing the road test?');
END;
/
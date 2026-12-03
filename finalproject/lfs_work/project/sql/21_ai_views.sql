/* =====================================================================
   File    : 21_ai_views.sql             Run as: LFS_OWNER   (a few seconds)
   Purpose : Step 8 - "Ask the system". Give the AI account LFS_AI
             READ-ONLY access to the answer views, and nothing else.

   How the AI works (ai/ask.py)
     1. Ollama (local model) only decides WHICH question was asked
        and which year / group  -> e.g. {"intent": "districts_high", "year": 2025}
     2. Python runs a fixed, safe SELECT on these views as LFS_AI
     3. The sentence is built from the rows Oracle returned
   So the AI cannot invent numbers, cannot write SQL, cannot change data.

   LFS_AI can only SELECT the 10 views below: no tables, no packages,
   no INSERT / UPDATE / DELETE (tested in ai/test_ask.py).
   ===================================================================== */

SET SERVEROUTPUT ON SIZE UNLIMITED

-- The chosen forecast only (the AI never shows the losing method as "the forecast")
CREATE OR REPLACE VIEW v_ai_forecast AS
SELECT group_value, target_year, method, predicted_value, backtest_mae
FROM   forecast
WHERE  indicator_code = 'YOUTH_UR' AND is_selected = 'Y';

-- The backtest result of both methods (one row per group and method)
CREATE OR REPLACE VIEW v_ai_backtest AS
SELECT DISTINCT group_value, method, backtest_mae, is_selected
FROM   forecast
WHERE  indicator_code = 'YOUTH_UR';

-- Read-only access for the AI account
BEGIN
  FOR v IN (SELECT column_value AS view_name FROM TABLE(sys.odcivarchar2list(
              'V_Q1_TREND', 'V_Q2_BY_SEX', 'V_Q2_BY_AREA', 'V_Q2_BY_PROVINCE', 'V_Q2_BY_DISTRICT',
              'V_Q3_BY_EDUCATION', 'V_Q4_HIGH_RISK_GROUPS', 'V_Q5_SECTOR_EVIDENCE',
              'V_AI_FORECAST', 'V_AI_BACKTEST'))) LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON ' || v.view_name || ' TO lfs_ai';
  END LOOP;
END;
/

-- ---------------------------------------------------------------------
-- Check: exactly these 10 views, SELECT only
-- ---------------------------------------------------------------------
COLUMN table_name FORMAT A22
COLUMN privilege  FORMAT A10
SELECT table_name, privilege
FROM   user_tab_privs_made
WHERE  grantee = 'LFS_AI'
ORDER  BY table_name;

SELECT COUNT(*) AS lfs_ai_grants,
       SUM(CASE WHEN privilege = 'SELECT' THEN 1 ELSE 0 END) AS select_only
FROM   user_tab_privs_made
WHERE  grantee = 'LFS_AI';

SELECT object_name, status FROM user_objects
WHERE  object_name IN ('V_AI_FORECAST', 'V_AI_BACKTEST');

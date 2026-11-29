-- =====================================================================
-- 11_ai_readonly_user.sql
-- Cancer Burden and Health Spending Monitor for Africa
-- Leslie Munana (29638)
--
-- RUN AS: SYSTEM (connected to XEPDB1)
--
-- Creates CM_AI, the database account used by the "ask your system" AI.
-- CM_AI can log in and SELECT from the analysis views - nothing else:
--   * no access to the tables themselves
--   * no INSERT / UPDATE / DELETE anywhere
--   * cannot create anything
-- So even if the AI produced a harmful statement, Oracle would refuse it.
--
-- Before running: replace ChangeMe_AI_2026 with a password of your choice
-- (and put it back to ChangeMe_AI_2026 before committing).
-- =====================================================================

ALTER SESSION SET CONTAINER = XEPDB1;

-- Re-runnable: drop the account if it already exists
BEGIN
  EXECUTE IMMEDIATE 'DROP USER cm_ai CASCADE';
EXCEPTION
  WHEN OTHERS THEN
    IF SQLCODE != -1918 THEN RAISE; END IF;   -- -1918 = user does not exist
END;
/

CREATE USER cm_ai IDENTIFIED BY "ChangeMe_AI_2026";
GRANT CREATE SESSION TO cm_ai;                -- may log in; nothing more

-- Read-only access to the analysis views only
BEGIN
  FOR v IN (SELECT view_name
            FROM   dba_views
            WHERE  owner = 'CANCER_MONITOR'
            AND    view_name IN ('V_CANCER_YEARLY', 'V_WOMEN_LOST_RANKING', 'V_TREND_CHANGE',
                                 'V_MIR_RANKING', 'V_TOP_CASES_2024', 'V_SPENDING_VS_MIR',
                                 'V_LOW_SPEND_HIGH_MIR', 'V_OPEN_ALERTS', 'V_PREDICTIONS',
                                 'V_PREDICTION_WARNINGS', 'V_PREDICTION_VS_GLOBOCAN',
                                 'V_SPENDING_FORECAST', 'V_PREDICTION_ACCURACY')) LOOP
    EXECUTE IMMEDIATE 'GRANT SELECT ON cancer_monitor.' || v.view_name || ' TO cm_ai';
  END LOOP;
END;
/

-- Check: should list 13 views, all with privilege SELECT
SELECT table_name AS view_name, privilege
FROM   dba_tab_privs
WHERE  grantee = 'CM_AI'
ORDER  BY table_name;

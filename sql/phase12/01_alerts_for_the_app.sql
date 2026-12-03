-- =====================================================================
-- Tactical Intelligence System
-- Phase 12 / Task 12.1 : Alerts in the app, through authorized calls only
--
-- Found while preparing the live-rule demo: the app account had EXECUTE on
-- the whole TIS_ALERTS_PKG, and its EVALUATE_ALL procedure (written for the
-- nightly job) checks no permission - so ANY app connection, even with
-- nobody signed in, could run it. It only creates alerts from real data,
-- but it was still an unauthorized write path. Now:
--
--   TIS_ALERT_APP_PKG   the ONLY alert entry points the app may call
--     acknowledge(alert)  -> TIS_ALERTS_PKG.acknowledge_alert (ACKNOWLEDGE_ALERT,
--                            own club only - checked there)
--     evaluate_now        -> EDIT_BUSINESS_RULES; re-checks every current team
--                            and player with the rules AS THEY ARE NOW (the live
--                            demo: change a threshold, evaluate, see the effect);
--                            returns how many new alerts were raised
--   REVOKE EXECUTE ON TIS_ALERTS_PKG FROM the app (the nightly job and the
--   triggers run as the owner and are not affected)
--
--   V_APP_ALERTS   ADMIN every alert, COACH their own club's (team alerts
--                  and alerts on their players), SCOUT none, nobody: none
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase12/01_alerts_for_the_app.sql
--     SQL> @sql/tests/test_alerts_for_app.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A20
COLUMN object_type FORMAT A13
COLUMN table_name  FORMAT A20
COLUMN grantee     FORMAT A16
COLUMN privilege   FORMAT A10

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase12/phase12_step01_alerts_for_the_app.txt

-- ---------------------------------------------------------------------
-- The app's alert entry points
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE tis_alert_app_pkg AUTHID DEFINER AS

  -- COACH: acknowledge an OPEN alert about their own club (ORA-20002 otherwise)
  PROCEDURE acknowledge(p_alert_id IN NUMBER);

  -- ADMIN (EDIT_BUSINESS_RULES): evaluate every current team and player with
  -- the CURRENT thresholds; returns the number of new alerts raised
  FUNCTION evaluate_now RETURN NUMBER;

END tis_alert_app_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_alert_app_pkg AS

  PROCEDURE acknowledge(p_alert_id IN NUMBER) IS
  BEGIN
    tis_alerts_pkg.acknowledge_alert(p_alert_id);       -- authorizes ACKNOWLEDGE_ALERT and the club itself
  END acknowledge;

  FUNCTION evaluate_now RETURN NUMBER IS
    v_user_id NUMBER := tis_security_pkg.authorize('EDIT_BUSINESS_RULES');
    v_before  NUMBER;
    v_after   NUMBER;
  BEGIN
    SELECT COUNT(*) INTO v_before FROM alerts;
    tis_alerts_pkg.evaluate_all;
    SELECT COUNT(*) INTO v_after FROM alerts;
    RETURN v_after - v_before;
  END evaluate_now;

END tis_alert_app_pkg;
/

SHOW ERRORS PACKAGE tis_alert_app_pkg
SHOW ERRORS PACKAGE BODY tis_alert_app_pkg

GRANT  EXECUTE ON tis_alert_app_pkg TO   tis_app_role;
REVOKE EXECUTE ON tis_alerts_pkg    FROM tis_app_role;

-- ---------------------------------------------------------------------
-- Alerts the signed-in user may see
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_alerts AS
SELECT a.alert_id, a.alert_type, a.severity, a.status, a.message,
       NVL(a.team_id, p.current_team_id) AS team_id, t.team_name, p.full_name AS player_name,
       a.match_id, a.created_at, u.username AS acknowledged_by, a.acknowledged_at
FROM   alerts a
LEFT JOIN players p   ON p.player_id = a.player_id
LEFT JOIN teams t     ON t.team_id = NVL(a.team_id, p.current_team_id)
LEFT JOIN app_users u ON u.user_id = a.acknowledged_by
JOIN   app_users me   ON me.username = SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')
                     AND me.status = 'ACTIVE'
WHERE  me.role_code = 'ADMIN'
   OR (me.role_code = 'COACH' AND NVL(a.team_id, p.current_team_id) = me.team_id);

COMMENT ON TABLE v_app_alerts IS 'Alerts the signed-in user may see: ADMIN all, COACH own club, SCOUT none';

GRANT SELECT ON v_app_alerts TO tis_app_role;

-- ---------------------------------------------------------------------
-- Verification
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('TIS_ALERT_APP_PKG', 'V_APP_ALERTS') ORDER BY object_name, object_type;

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  table_name IN ('TIS_ALERTS_PKG', 'TIS_ALERT_APP_PKG', 'V_APP_ALERTS') ORDER BY table_name;

SELECT status, alert_type, COUNT(*) AS alerts FROM alerts GROUP BY status, alert_type ORDER BY 1, 2;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_alerts_for_app.sql ===

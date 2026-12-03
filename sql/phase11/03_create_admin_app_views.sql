-- =====================================================================
-- Tactical Intelligence System
-- Phase 11 / Task 11.9 : Views the Admin page reads
--
--   V_APP_BUSINESS_RULES    the live thresholds (any signed-in, active user)
--   V_APP_USERS             accounts, never the password hash   (MANAGE_USERS)
--   V_APP_LOGIN_HISTORY     every sign-in attempt               (VIEW_AUDIT_LOG)
--   V_APP_ETL_RUNS          pipeline runs and their balance     (RUN_ETL)
--   V_APP_REJECTED_RECORDS  rows the validation rejected        (VIEW_REJECTED_RECORDS)
--
-- Unlike the squad/lineup views, these do not name a role: each one asks
-- ROLE_PERMISSIONS whether the role of the user signed in on this session
-- (CLIENT_IDENTIFIER) holds the ACTION the data belongs to. Change the
-- permissions and the views follow. Nobody signed in, or an INACTIVE
-- account: no rows. The audit log itself is read through
-- TIS_AUDIT_PKG.audit_trail, which already checks VIEW_AUDIT_LOG.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase11/03_create_admin_app_views.sql
--     SQL> @sql/tests/test_admin_app_views.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A24
COLUMN table_name  FORMAT A24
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

SPOOL docs/evidence/phase11/phase11_step09_admin_app_views.txt

-- ---------------------------------------------------------------------
-- The signed-in user and the actions their role holds (helper view,
-- not granted: the views below use it)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_session_actions AS
SELECT me.user_id, me.role_code, rp.action_code
FROM   app_users me
JOIN   role_permissions rp ON rp.role_code = me.role_code
WHERE  me.username = SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER')
AND    me.status = 'ACTIVE';

COMMENT ON TABLE v_session_actions IS 'Actions the user signed in on this session may perform (empty when nobody / inactive)';

-- ---------------------------------------------------------------------
-- Business rules: not secret - every signed-in, active user may read them
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_business_rules AS
SELECT b.rule_code, b.rule_value, b.min_value, b.max_value, b.unit, b.description, b.is_active,
       u.username AS updated_by, b.updated_at
FROM   business_rules b
LEFT JOIN app_users u ON u.user_id = b.updated_by
WHERE  EXISTS (SELECT 1 FROM app_users me
               WHERE  me.username = SYS_CONTEXT('USERENV', 'CLIENT_IDENTIFIER') AND me.status = 'ACTIVE');

COMMENT ON TABLE v_app_business_rules IS 'Live business-rule thresholds and who changed them last (signed-in users)';

-- ---------------------------------------------------------------------
-- Users (MANAGE_USERS) - the password hash is never selected
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_users AS
SELECT u.user_id, u.username, u.full_name, u.role_code, u.team_id, t.team_name, u.status,
       u.failed_attempts, u.locked_until, u.last_login_at, u.password_changed_at, u.created_at
FROM   app_users u
LEFT JOIN teams t ON t.team_id = u.team_id
WHERE  EXISTS (SELECT 1 FROM v_session_actions a WHERE a.action_code = 'MANAGE_USERS');

COMMENT ON TABLE v_app_users IS 'Application accounts without password hashes (users allowed to MANAGE_USERS)';

-- ---------------------------------------------------------------------
-- Login history (VIEW_AUDIT_LOG)
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_login_history AS
SELECT h.login_id, h.attempted_at, h.username_attempted, u.full_name, u.role_code,
       h.success, h.failure_reason
FROM   login_history h
LEFT JOIN app_users u ON u.user_id = h.user_id
WHERE  EXISTS (SELECT 1 FROM v_session_actions a WHERE a.action_code = 'VIEW_AUDIT_LOG');

COMMENT ON TABLE v_app_login_history IS 'Every sign-in attempt, successful or not (users allowed to VIEW_AUDIT_LOG)';

-- ---------------------------------------------------------------------
-- ETL runs (RUN_ETL), with the balance rule checked per run
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_etl_runs AS
SELECT r.run_id, r.source, r.status, r.started_at, r.finished_at,
       r.rows_read, r.rows_loaded, r.rows_rejected,
       CASE WHEN r.rows_read = r.rows_loaded + r.rows_rejected THEN 'Y' ELSE 'N' END AS balanced,
       r.triggered_by, r.error_message
FROM   etl_runs r
WHERE  EXISTS (SELECT 1 FROM v_session_actions a WHERE a.action_code = 'RUN_ETL');

COMMENT ON TABLE v_app_etl_runs IS 'Data pipeline runs: read = loaded + rejected checked per run (users allowed to RUN_ETL)';

-- ---------------------------------------------------------------------
-- Rejected records (VIEW_REJECTED_RECORDS); the raw row is shortened
-- ---------------------------------------------------------------------
CREATE OR REPLACE VIEW v_app_rejected_records AS
SELECT x.reject_id, x.run_id, r.source, x.source_file, x.source_line, x.target_table,
       x.reason_code, x.reason_text, DBMS_LOB.SUBSTR(x.raw_record, 400, 1) AS raw_record_start,
       x.rejected_at
FROM   rejected_records x
JOIN   etl_runs r ON r.run_id = x.run_id
WHERE  EXISTS (SELECT 1 FROM v_session_actions a WHERE a.action_code = 'VIEW_REJECTED_RECORDS');

COMMENT ON TABLE v_app_rejected_records IS 'Rows rejected by validation, with the reason (users allowed to VIEW_REJECTED_RECORDS)';

-- ---------------------------------------------------------------------
-- Grants: the app only
-- ---------------------------------------------------------------------
GRANT SELECT ON v_app_business_rules   TO tis_app_role;
GRANT SELECT ON v_app_users            TO tis_app_role;
GRANT SELECT ON v_app_login_history    TO tis_app_role;
GRANT SELECT ON v_app_etl_runs         TO tis_app_role;
GRANT SELECT ON v_app_rejected_records TO tis_app_role;

SELECT object_name, status FROM user_objects
WHERE  object_type = 'VIEW'
AND    object_name IN ('V_SESSION_ACTIONS', 'V_APP_BUSINESS_RULES', 'V_APP_USERS', 'V_APP_LOGIN_HISTORY',
                       'V_APP_ETL_RUNS', 'V_APP_REJECTED_RECORDS')
ORDER  BY object_name;

SELECT table_name, grantee, privilege FROM user_tab_privs_made
WHERE  table_name IN ('V_SESSION_ACTIONS', 'V_APP_BUSINESS_RULES', 'V_APP_USERS', 'V_APP_LOGIN_HISTORY',
                      'V_APP_ETL_RUNS', 'V_APP_REJECTED_RECORDS')
ORDER  BY table_name, grantee;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_admin_app_views.sql ===

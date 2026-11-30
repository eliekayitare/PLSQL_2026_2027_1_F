-- =====================================================================
-- Tactical Intelligence System
-- Phase 2 / Task 2.7 : Application users, roles and permissions
--
--   APP_ROLES, APP_ACTIONS, ROLE_PERMISSIONS, APP_USERS, LOGIN_HISTORY
--
-- These are the people who log in to the Streamlit app (ADMIN, COACH,
-- SCOUT). They are NOT Oracle accounts: the app connects as TACTICAL_APP
-- and PL/SQL checks the app user's role (Rule 2, ORA-20002) and status
-- (Rule 1, ORA-20001) on every protected action (Phase 4/5).
--
-- Seeds the 3 roles, the action catalogue and the role permissions from
-- the proposal (configuration, not invented data). No user accounts are
-- created here: real accounts are created in Phase 5 with hashed passwords.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase2/02_create_security_tables.sql
--     SQL> @sql/tests/test_security_tables.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK

SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 200 TRIMSPOOL ON
COLUMN table_name      FORMAT A16
COLUMN constraint_name FORMAT A30
COLUMN con_type        FORMAT A11
COLUMN col_list        FORMAT A36
COLUMN ref_table       FORMAT A12
COLUMN rule_text       FORMAT A70 WORD_WRAPPED
COLUMN role_code       FORMAT A6
COLUMN role_name       FORMAT A15
COLUMN action_code     FORMAT A22
COLUMN description     FORMAT A70 WORD_WRAPPED
COLUMN admin           FORMAT A5
COLUMN coach           FORMAT A5
COLUMN scout           FORMAT A5

SPOOL docs/evidence/phase2/phase2_step07_security_tables.txt

-- ---------------------------------------------------------------------
-- 1. Safety check: right account, right container.
-- ---------------------------------------------------------------------
BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

-- ---------------------------------------------------------------------
-- 2. APP_ROLES : ADMIN, COACH, SCOUT (from the proposal, section 2).
-- ---------------------------------------------------------------------
CREATE TABLE app_roles (
  role_code    VARCHAR2(10)  CONSTRAINT pk_app_roles PRIMARY KEY
                             CONSTRAINT ck_app_roles_code CHECK (REGEXP_LIKE(role_code, '^[A-Z_]+$')),
  role_name    VARCHAR2(50)  CONSTRAINT nn_app_roles_name NOT NULL,
  description  VARCHAR2(300) CONSTRAINT nn_app_roles_description NOT NULL
);

COMMENT ON TABLE app_roles IS 'Application roles: ADMIN, COACH, SCOUT';

-- ---------------------------------------------------------------------
-- 3. APP_ACTIONS : catalogue of protected actions.
-- ---------------------------------------------------------------------
CREATE TABLE app_actions (
  action_code  VARCHAR2(30)  CONSTRAINT pk_app_actions PRIMARY KEY
                             CONSTRAINT ck_app_actions_code CHECK (REGEXP_LIKE(action_code, '^[A-Z_]+$')),
  description  VARCHAR2(300) CONSTRAINT nn_app_actions_description NOT NULL
);

COMMENT ON TABLE app_actions IS 'Protected actions that PL/SQL checks before allowing them (Rule 2)';

-- ---------------------------------------------------------------------
-- 4. ROLE_PERMISSIONS : which role may perform which action.
-- ---------------------------------------------------------------------
CREATE TABLE role_permissions (
  role_code    VARCHAR2(10)  CONSTRAINT fk_role_permissions_role   REFERENCES app_roles (role_code),
  action_code  VARCHAR2(30)  CONSTRAINT fk_role_permissions_action REFERENCES app_actions (action_code),
  CONSTRAINT pk_role_permissions PRIMARY KEY (role_code, action_code)
);

-- the PK index starts with role_code; this one serves FK checks on action_code
CREATE INDEX ix_role_permissions_action ON role_permissions (action_code);

COMMENT ON TABLE role_permissions IS 'Role -> allowed action. No row = not allowed (ORA-20002)';

-- ---------------------------------------------------------------------
-- 5. APP_USERS : people who log in to the Streamlit app.
-- ---------------------------------------------------------------------
CREATE TABLE app_users (
  user_id              NUMBER(6)     GENERATED ALWAYS AS IDENTITY
                                     CONSTRAINT pk_app_users PRIMARY KEY,
  username             VARCHAR2(30)  CONSTRAINT nn_app_users_username NOT NULL
                                     CONSTRAINT uk_app_users_username UNIQUE
                                     CONSTRAINT ck_app_users_username
                                       CHECK (REGEXP_LIKE(username, '^[a-z][a-z0-9_.]{2,29}$')),
  full_name            VARCHAR2(100) CONSTRAINT nn_app_users_full_name NOT NULL,
  role_code            VARCHAR2(10)  CONSTRAINT nn_app_users_role NOT NULL
                                     CONSTRAINT fk_app_users_role REFERENCES app_roles (role_code),
  -- one string: algorithm$iterations$salt$hash. A plain-text password can
  -- never be stored by mistake: it would not match this pattern.
  password_hash        VARCHAR2(255) CONSTRAINT nn_app_users_password NOT NULL
                                     CONSTRAINT ck_app_users_password_format
                                       CHECK (REGEXP_LIKE(password_hash, '^pbkdf2_sha256\$[0-9]{5,7}\$[^$]{16,}\$[^$]{32,}$')),
  status               VARCHAR2(10)  DEFAULT 'ACTIVE'
                                     CONSTRAINT nn_app_users_status NOT NULL
                                     CONSTRAINT ck_app_users_status CHECK (status IN ('ACTIVE', 'INACTIVE')),
  team_id              NUMBER(6)     CONSTRAINT fk_app_users_team REFERENCES teams (team_id),
  failed_attempts      NUMBER(2)     DEFAULT 0
                                     CONSTRAINT nn_app_users_failed NOT NULL
                                     CONSTRAINT ck_app_users_failed CHECK (failed_attempts BETWEEN 0 AND 99),
  last_login_at        TIMESTAMP,
  password_changed_at  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  created_at           TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
  -- a coach manages exactly one club's squad
  CONSTRAINT ck_app_users_coach_team CHECK (role_code <> 'COACH' OR team_id IS NOT NULL)
);

CREATE INDEX ix_app_users_role ON app_users (role_code);
CREATE INDEX ix_app_users_team ON app_users (team_id);

COMMENT ON TABLE  app_users               IS 'People who log in to the Streamlit app (not Oracle accounts)';
COMMENT ON COLUMN app_users.password_hash IS 'PBKDF2-SHA256 hash: algorithm$iterations$salt$hash. The password itself is never stored';
COMMENT ON COLUMN app_users.status        IS 'INACTIVE users are blocked from every action (Rule 1, ORA-20001)';
COMMENT ON COLUMN app_users.team_id       IS 'Club a COACH manages (required for COACH, optional otherwise)';

-- ---------------------------------------------------------------------
-- 6. LOGIN_HISTORY : every login attempt (security evidence trail).
-- ---------------------------------------------------------------------
CREATE TABLE login_history (
  login_id            NUMBER(10)    GENERATED ALWAYS AS IDENTITY
                                    CONSTRAINT pk_login_history PRIMARY KEY,
  username_attempted  VARCHAR2(100) CONSTRAINT nn_login_history_username NOT NULL,
  user_id             NUMBER(6)     CONSTRAINT fk_login_history_user REFERENCES app_users (user_id),
  attempted_at        TIMESTAMP     DEFAULT SYSTIMESTAMP
                                    CONSTRAINT nn_login_history_time NOT NULL,
  success             CHAR(1)       CONSTRAINT nn_login_history_success NOT NULL
                                    CONSTRAINT ck_login_history_success CHECK (success IN ('Y', 'N')),
  failure_reason      VARCHAR2(20)  CONSTRAINT ck_login_history_reason
                                      CHECK (failure_reason IN ('UNKNOWN_USER', 'WRONG_PASSWORD',
                                                                'INACTIVE_ACCOUNT', 'LOCKED')),
  -- success has no reason; a failure must say why
  CONSTRAINT ck_login_history_outcome CHECK (
       (success = 'Y' AND failure_reason IS NULL AND user_id IS NOT NULL)
    OR (success = 'N' AND failure_reason IS NOT NULL))
);

CREATE INDEX ix_login_history_user ON login_history (user_id, attempted_at);

COMMENT ON TABLE  login_history                    IS 'Every login attempt, successful or not (append-only)';
COMMENT ON COLUMN login_history.username_attempted IS 'Username as typed, kept even when no such user exists';

-- ---------------------------------------------------------------------
-- 7. Seed configuration from the proposal (section 2 "User roles").
-- ---------------------------------------------------------------------
INSERT INTO app_roles (role_code, role_name, description) VALUES
  ('ADMIN', 'Administrator', 'Manages user accounts, runs the data import and cleaning pipeline, reviews system logs and rejected data rows');
INSERT INTO app_roles (role_code, role_name, description) VALUES
  ('COACH', 'Head Coach', 'Builds starting lineups, updates player injury and fitness statuses, responds to warning alerts, views match predictions');
INSERT INTO app_roles (role_code, role_name, description) VALUES
  ('SCOUT', 'Club Scout', 'Submits post-match player grades (1-10), studies opponent trends, checks referee statistics, uses the read-only query tool');

INSERT INTO app_actions (action_code, description) VALUES ('MANAGE_USERS',          'Create, deactivate and change application users');
INSERT INTO app_actions (action_code, description) VALUES ('RUN_ETL',               'Run the data import and cleaning pipeline');
INSERT INTO app_actions (action_code, description) VALUES ('VIEW_REJECTED_RECORDS', 'Review data rows rejected by validation');
INSERT INTO app_actions (action_code, description) VALUES ('VIEW_AUDIT_LOG',        'Review the audit log and login history');
INSERT INTO app_actions (action_code, description) VALUES ('EDIT_BUSINESS_RULES',   'Change business-rule thresholds while the system runs');
INSERT INTO app_actions (action_code, description) VALUES ('EDIT_LINEUP',           'Create and change starting lineups');
INSERT INTO app_actions (action_code, description) VALUES ('RECORD_INJURY',         'Record and close player injuries');
INSERT INTO app_actions (action_code, description) VALUES ('RECORD_FITNESS',        'Record player fitness assessments');
INSERT INTO app_actions (action_code, description) VALUES ('ACKNOWLEDGE_ALERT',     'Acknowledge losing-streak and workload alerts');
INSERT INTO app_actions (action_code, description) VALUES ('SUBMIT_SCOUT_REPORT',   'Submit post-match player grades');
INSERT INTO app_actions (action_code, description) VALUES ('VIEW_PREDICTIONS',      'View match outcome predictions');
INSERT INTO app_actions (action_code, description) VALUES ('VIEW_REFEREE_STATS',    'View referee and disciplinary statistics');
INSERT INTO app_actions (action_code, description) VALUES ('USE_AI_ASSISTANT',      'Ask questions through the read-only AI assistant');

INSERT INTO role_permissions (role_code, action_code)
SELECT 'ADMIN', action_code FROM app_actions
WHERE  action_code IN ('MANAGE_USERS', 'RUN_ETL', 'VIEW_REJECTED_RECORDS', 'VIEW_AUDIT_LOG',
                       'EDIT_BUSINESS_RULES', 'VIEW_PREDICTIONS', 'VIEW_REFEREE_STATS', 'USE_AI_ASSISTANT');
INSERT INTO role_permissions (role_code, action_code)
SELECT 'COACH', action_code FROM app_actions
WHERE  action_code IN ('EDIT_LINEUP', 'RECORD_INJURY', 'RECORD_FITNESS', 'ACKNOWLEDGE_ALERT',
                       'VIEW_PREDICTIONS', 'VIEW_REFEREE_STATS', 'USE_AI_ASSISTANT');
INSERT INTO role_permissions (role_code, action_code)
SELECT 'SCOUT', action_code FROM app_actions
WHERE  action_code IN ('SUBMIT_SCOUT_REPORT', 'VIEW_PREDICTIONS', 'VIEW_REFEREE_STATS', 'USE_AI_ASSISTANT');

COMMIT;

-- ---------------------------------------------------------------------
-- 8. Verification
-- ---------------------------------------------------------------------
-- 8a. Permission matrix: which role may do what
SELECT a.action_code,
       MAX(CASE WHEN p.role_code = 'ADMIN' THEN 'YES' END) AS admin,
       MAX(CASE WHEN p.role_code = 'COACH' THEN 'YES' END) AS coach,
       MAX(CASE WHEN p.role_code = 'SCOUT' THEN 'YES' END) AS scout
FROM   app_actions a
LEFT   JOIN role_permissions p ON p.action_code = a.action_code
GROUP  BY a.action_code
ORDER  BY a.action_code;

SELECT role_code, role_name, description FROM app_roles ORDER BY role_code;

-- 8b. Row counts: roles/actions/permissions seeded, NO users yet
SELECT 'app_roles' AS table_name, COUNT(*) AS row_count FROM app_roles UNION ALL
SELECT 'app_actions',      COUNT(*) FROM app_actions      UNION ALL
SELECT 'role_permissions', COUNT(*) FROM role_permissions UNION ALL
SELECT 'app_users',        COUNT(*) FROM app_users        UNION ALL
SELECT 'login_history',    COUNT(*) FROM login_history;

-- 8c. Constraint inspection for the new tables
SELECT c.table_name,
       c.constraint_name,
       DECODE(c.constraint_type, 'P', 'PRIMARY KEY', 'R', 'FOREIGN KEY',
                                 'U', 'UNIQUE',      'C', 'CHECK', c.constraint_type) AS con_type,
       (SELECT LISTAGG(cc.column_name, ', ') WITHIN GROUP (ORDER BY cc.position)
        FROM   user_cons_columns cc
        WHERE  cc.constraint_name = c.constraint_name) AS col_list,
       (SELECT r.table_name FROM user_constraints r
        WHERE  r.constraint_name = c.r_constraint_name) AS ref_table,
       c.search_condition_vc AS rule_text
FROM   user_constraints c
WHERE  c.table_name IN ('APP_ROLES', 'APP_ACTIONS', 'ROLE_PERMISSIONS', 'APP_USERS', 'LOGIN_HISTORY')
AND    c.constraint_name NOT LIKE 'SYS%'
ORDER  BY c.table_name, DECODE(c.constraint_type, 'P', 1, 'U', 2, 'R', 3, 4), c.constraint_name;

-- 8d. All tables in the schema so far
SELECT table_name, tablespace_name FROM user_tables ORDER BY table_name;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_security_tables.sql ===

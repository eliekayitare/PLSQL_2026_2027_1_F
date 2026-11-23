-- =====================================================================
--  17_users_and_security.sql   (run as FOOTREF - after 16)
--  UCL Referee & Discipline Analytics - INSY 8311
--  Sharangabo Marvin Joseph - 29729
--
--  "Every action must check the person's role in PL/SQL. An inactive
--   account cannot do anything." (project brief)
--
--  1. APP_ROLES, APP_USERS  who may use the system, and as what
--  2. ALERTS                notifications created by triggers (script 18)
--  3. AUDIT_LOG             now also records the application user
--  4. pkg_security          require_role(): the single gate every action uses
--
--  How a person is identified:
--    - they log in to Oracle as themselves (U_REF_MANAGER, U_VIEWER...)
--      and the package reads SESSION_USER -> works from SQL Developer
--      and from any website, because the check is inside the database.
--    - for testing, the owner FOOTREF can "act as" any user in one window.
--
--  Error codes:  -20101 no account   -20102 inactive   -20103 not allowed
-- =====================================================================

SET SERVEROUTPUT ON


-- ---------------------------------------------------------------------
-- 0. Clean start (safe to re-run)
-- ---------------------------------------------------------------------
BEGIN
    FOR t IN (SELECT table_name FROM user_tables
              WHERE  table_name IN ('ALERTS', 'APP_USERS', 'APP_ROLES')) LOOP
        EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
    END LOOP;
END;
/


-- ---------------------------------------------------------------------
-- 1. ROLES AND USERS
-- ---------------------------------------------------------------------
CREATE TABLE app_roles (
    role_code   VARCHAR2(15)  NOT NULL,
    role_name   VARCHAR2(40)  NOT NULL,
    can_do      VARCHAR2(200) NOT NULL,
    CONSTRAINT pk_app_roles PRIMARY KEY (role_code)
);

CREATE TABLE app_users (
    user_id     NUMBER GENERATED ALWAYS AS IDENTITY,
    username    VARCHAR2(30)  NOT NULL,         -- = the Oracle login name
    full_name   VARCHAR2(100) NOT NULL,
    role_code   VARCHAR2(15)  NOT NULL,
    club_id     NUMBER,                         -- only for club analysts
    is_active   CHAR(1)       DEFAULT 'Y'     NOT NULL,
    created_on  DATE          DEFAULT SYSDATE NOT NULL,
    CONSTRAINT pk_app_users        PRIMARY KEY (user_id),
    CONSTRAINT uq_app_users_name   UNIQUE (username),
    CONSTRAINT fk_app_users_role   FOREIGN KEY (role_code) REFERENCES app_roles (role_code),
    CONSTRAINT fk_app_users_club   FOREIGN KEY (club_id)   REFERENCES clubs (club_id),
    CONSTRAINT ck_app_users_active CHECK (is_active IN ('Y', 'N')),
    CONSTRAINT ck_app_users_upper  CHECK (username = UPPER(username)),
    -- a club analyst must have a club; nobody else has one
    CONSTRAINT ck_app_users_club   CHECK ((role_code =  'CLUB_ANALYST' AND club_id IS NOT NULL)
                                       OR (role_code <> 'CLUB_ANALYST' AND club_id IS NULL))
);


-- ---------------------------------------------------------------------
-- 2. ALERTS (filled automatically by the triggers of script 18)
-- ---------------------------------------------------------------------
CREATE TABLE alerts (
    alert_id    NUMBER GENERATED ALWAYS AS IDENTITY,
    alert_type  VARCHAR2(20)  NOT NULL,
    severity    VARCHAR2(4)   NOT NULL,
    match_id    NUMBER,
    player_id   NUMBER,
    club_id     NUMBER,
    referee_id  NUMBER,
    message     VARCHAR2(400) NOT NULL,
    created_on  DATE          DEFAULT SYSDATE NOT NULL,
    is_read     CHAR(1)       DEFAULT 'N'     NOT NULL,
    CONSTRAINT pk_alerts          PRIMARY KEY (alert_id),
    CONSTRAINT fk_alerts_match    FOREIGN KEY (match_id)   REFERENCES matches (match_id) ON DELETE CASCADE,
    CONSTRAINT fk_alerts_player   FOREIGN KEY (player_id)  REFERENCES players (player_id),
    CONSTRAINT fk_alerts_club     FOREIGN KEY (club_id)    REFERENCES clubs (club_id),
    CONSTRAINT fk_alerts_referee  FOREIGN KEY (referee_id) REFERENCES referees (referee_id),
    CONSTRAINT ck_alerts_type     CHECK (alert_type IN ('SUSPENSION', 'SUSPENSION_RISK',
                                                        'HIGH_CARD_FORECAST', 'REFEREE_REVIEW',
                                                        'CROWD_NEAR_CAPACITY')),
    CONSTRAINT ck_alerts_severity CHECK (severity IN ('INFO', 'WARN', 'HIGH')),
    CONSTRAINT ck_alerts_read     CHECK (is_read IN ('Y', 'N'))
);

CREATE INDEX ix_alerts_club ON alerts (club_id);


-- ---------------------------------------------------------------------
-- 3. AUDIT_LOG: record WHO (application user) and allow 'ACTION' rows
--    (a call to a package procedure, allowed or denied)
-- ---------------------------------------------------------------------
DECLARE
    v_n NUMBER;
BEGIN
    SELECT COUNT(*) INTO v_n FROM user_tab_columns
    WHERE  table_name = 'AUDIT_LOG' AND column_name = 'APP_USER';

    IF v_n = 0 THEN
        EXECUTE IMMEDIATE 'ALTER TABLE audit_log ADD app_user VARCHAR2(30)';
    END IF;

    EXECUTE IMMEDIATE 'ALTER TABLE audit_log DROP CONSTRAINT ck_audit_op';
    EXECUTE IMMEDIATE 'ALTER TABLE audit_log ADD CONSTRAINT ck_audit_op '
                   || 'CHECK (operation IN (''INSERT'', ''UPDATE'', ''DELETE'', ''ACTION''))';
END;
/


-- ---------------------------------------------------------------------
-- 4. SEED: the 4 roles and the users
-- ---------------------------------------------------------------------
INSERT INTO app_roles VALUES ('LEAGUE_ADMIN', 'League admin',
    'Manage users, clubs and fixtures; record and correct results; see everything');
INSERT INTO app_roles VALUES ('REF_MANAGER',  'Referee manager',
    'Add referees; appoint referees; read predictions and bias reviews');
INSERT INTO app_roles VALUES ('CLUB_ANALYST', 'Club analyst',
    'Read results, cards, suspensions and forecasts of OWN club only');
INSERT INTO app_roles VALUES ('VIEWER',       'Viewer (fan, journalist)',
    'Read results and summary statistics; change nothing');

-- the owner is the system administrator
INSERT INTO app_users (username, full_name, role_code, club_id)
VALUES ('FOOTREF', 'Schema owner (system administrator)', 'LEAGUE_ADMIN', NULL);

-- the 4 Oracle test users from script 00
INSERT INTO app_users (username, full_name, role_code, club_id)
VALUES ('U_LEAGUE_ADMIN', 'Competition office',      'LEAGUE_ADMIN', NULL);
INSERT INTO app_users (username, full_name, role_code, club_id)
VALUES ('U_REF_MANAGER',  'Referee committee',       'REF_MANAGER',  NULL);
INSERT INTO app_users (username, full_name, role_code, club_id)
VALUES ('U_CLUB_ANALYST', 'FC Barcelona analyst',    'CLUB_ANALYST', 131);
INSERT INTO app_users (username, full_name, role_code, club_id)
VALUES ('U_VIEWER',       'Journalist',              'VIEWER',       NULL);

-- an analyst who left the club: account kept for history, but INACTIVE
INSERT INTO app_users (username, full_name, role_code, club_id, is_active)
VALUES ('U_OLD_ANALYST',  'Former Inter analyst',    'CLUB_ANALYST', 46, 'N');

COMMIT;


-- ---------------------------------------------------------------------
-- 5. pkg_security - the gate
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_security AS

    -- custom exceptions, so callers can catch them by name
    e_no_account   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_no_account,  -20101);
    e_inactive     EXCEPTION;  PRAGMA EXCEPTION_INIT(e_inactive,    -20102);
    e_not_allowed  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_allowed, -20103);

    FUNCTION  is_etl           RETURN BOOLEAN;    -- TRUE during the historical load
    FUNCTION  current_username RETURN VARCHAR2;   -- who is calling?
    FUNCTION  current_role     RETURN VARCHAR2;   -- NULL if no active account
    FUNCTION  current_club     RETURN NUMBER;     -- club of a club analyst

    -- testing only: the owner can act as another user in the same window
    PROCEDURE act_as (p_username VARCHAR2);

    -- stop with a clear error unless the caller is active and has one of p_roles
    -- p_roles is a comma list, e.g. 'LEAGUE_ADMIN,REF_MANAGER'
    PROCEDURE require_role (p_action VARCHAR2, p_roles VARCHAR2);

    -- write an ALLOWED row in the history
    PROCEDURE log_action (p_action VARCHAR2, p_msg VARCHAR2);

END pkg_security;
/


CREATE OR REPLACE PACKAGE BODY pkg_security AS

    g_acting_as VARCHAR2(30);     -- set by act_as, NULL = the real login


    FUNCTION is_etl RETURN BOOLEAN IS
    BEGIN
        RETURN NVL(SYS_CONTEXT('USERENV', 'CLIENT_INFO'), '-') = 'ETL';
    END;


    FUNCTION current_username RETURN VARCHAR2 IS
    BEGIN
        RETURN NVL(g_acting_as, SYS_CONTEXT('USERENV', 'SESSION_USER'));
    END;


    FUNCTION current_role RETURN VARCHAR2 IS
        v_role app_users.role_code%TYPE;
    BEGIN
        SELECT role_code INTO v_role
        FROM   app_users
        WHERE  username = current_username AND is_active = 'Y';
        RETURN v_role;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END;


    FUNCTION current_club RETURN NUMBER IS
        v_club app_users.club_id%TYPE;
    BEGIN
        SELECT club_id INTO v_club
        FROM   app_users
        WHERE  username = current_username AND is_active = 'Y';
        RETURN v_club;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END;


    PROCEDURE act_as (p_username VARCHAR2) IS
    BEGIN
        IF SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'FOOTREF' THEN
            RAISE_APPLICATION_ERROR(-20103, 'Only the schema owner can switch users (testing only).');
        END IF;

        g_acting_as := UPPER(p_username);
        DBMS_OUTPUT.PUT_LINE('>> Now acting as ' || current_username
                             || ' (' || NVL(current_role, 'no active account') || ')');
    END;


    PROCEDURE require_role (p_action VARCHAR2, p_roles VARCHAR2) IS
        v_user    VARCHAR2(30) := current_username;
        v_role    app_users.role_code%TYPE;
        v_active  app_users.is_active%TYPE;
    BEGIN
        -- 1. does the person have an account?
        BEGIN
            SELECT role_code, is_active INTO v_role, v_active
            FROM   app_users WHERE username = v_user;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                log_denied('PKG_APP', 'ACTION', p_action, v_user || ' has no account');
                RAISE_APPLICATION_ERROR(-20101,
                    'Access denied: ' || v_user || ' has no account in the system.');
        END;

        -- 2. is the account active?
        IF v_active = 'N' THEN
            log_denied('PKG_APP', 'ACTION', p_action, v_user || ' is inactive');
            RAISE_APPLICATION_ERROR(-20102,
                'Access denied: the account ' || v_user || ' is inactive.');
        END IF;

        -- 3. is the role allowed to do this?
        IF INSTR(',' || p_roles || ',', ',' || v_role || ',') = 0 THEN
            log_denied('PKG_APP', 'ACTION', p_action, v_role || ' tried ' || p_action);
            RAISE_APPLICATION_ERROR(-20103,
                'Access denied: a ' || v_role || ' cannot ' || LOWER(REPLACE(p_action, '_', ' '))
                || '. Allowed: ' || p_roles || '.');
        END IF;
    END;


    PROCEDURE log_action (p_action VARCHAR2, p_msg VARCHAR2) IS
    BEGIN
        INSERT INTO audit_log (table_name, operation, row_key, status, message)
        VALUES ('PKG_APP', 'ACTION', SUBSTR(p_action, 1, 60), 'ALLOWED', SUBSTR(p_msg, 1, 400));
    END;

END pkg_security;
/


-- ---------------------------------------------------------------------
-- 6. HISTORY: every audit row remembers the application user
-- ---------------------------------------------------------------------
CREATE OR REPLACE TRIGGER trg_audit_user
BEFORE INSERT ON audit_log
FOR EACH ROW
BEGIN
    :NEW.app_user := pkg_security.current_username;
END;
/


-- ---------------------------------------------------------------------
-- 7. CHECKS
-- ---------------------------------------------------------------------
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name IN ('PKG_SECURITY', 'TRG_AUDIT_USER', 'APP_USERS', 'APP_ROLES', 'ALERTS')
ORDER  BY object_name, object_type;

SELECT u.username, u.role_code, c.club_name, u.is_active
FROM   app_users u LEFT JOIN clubs c ON c.club_id = u.club_id
ORDER  BY u.role_code, u.username;

-- the gate in action (each line should print what it says)
BEGIN
    pkg_security.act_as('U_VIEWER');
    BEGIN
        pkg_security.require_role('APPOINT_REFEREE', 'REF_MANAGER');
        DBMS_OUTPUT.PUT_LINE('   WRONG: viewer was allowed');
    EXCEPTION
        WHEN pkg_security.e_not_allowed THEN
            DBMS_OUTPUT.PUT_LINE('   OK, refused: ' || SQLERRM);
    END;

    pkg_security.act_as('U_OLD_ANALYST');
    BEGIN
        pkg_security.require_role('READ_MY_CLUB', 'CLUB_ANALYST');
        DBMS_OUTPUT.PUT_LINE('   WRONG: inactive user was allowed');
    EXCEPTION
        WHEN pkg_security.e_inactive THEN
            DBMS_OUTPUT.PUT_LINE('   OK, refused: ' || SQLERRM);
    END;

    pkg_security.act_as('U_REF_MANAGER');
    pkg_security.require_role('APPOINT_REFEREE', 'REF_MANAGER');
    DBMS_OUTPUT.PUT_LINE('   OK, referee manager allowed');

    pkg_security.act_as(NULL);    -- back to FOOTREF
END;
/

-- the refusals are in the history, with the person's name
SELECT app_user, row_key AS action, status, message, action_time
FROM   audit_log
WHERE  table_name = 'PKG_APP'
ORDER  BY audit_id DESC
FETCH  FIRST 5 ROWS ONLY;

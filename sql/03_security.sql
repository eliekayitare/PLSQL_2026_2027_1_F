-- =====================================================================
-- ARMS - users, roles and the access check
-- ---------------------------------------------------------------------
-- Every action in ARMS starts with pkg_security.check_access(user, action).
-- It stops unknown users, inactive accounts and users whose role is not
-- allowed to do that action, with a clear ORA-2000x message.
--
-- Run after 01_create_tables.sql and 02_sample_data.sql,
-- and before 04_instructor_records.sql and 05_business_rules.sql.
-- =====================================================================

SET SERVEROUTPUT ON

-- ---------------------------------------------------------------------
-- 1. Tables
-- ---------------------------------------------------------------------
CREATE TABLE Roles (
    role_code    VARCHAR2(20)  CONSTRAINT pk_roles PRIMARY KEY,
    description  VARCHAR2(200) NOT NULL
);

-- Which actions each role may do
CREATE TABLE Role_Permissions (
    role_code    VARCHAR2(20) CONSTRAINT fk_perm_role REFERENCES Roles(role_code),
    action_code  VARCHAR2(30) NOT NULL,
    CONSTRAINT pk_role_permissions PRIMARY KEY (role_code, action_code)
);

-- People who use ARMS. A STUDENT user is linked to a student, an
-- INSTRUCTOR user to an instructor; REGISTRAR and ADMIN to neither.
CREATE TABLE App_Users (
    user_id        INT           CONSTRAINT pk_app_users PRIMARY KEY,
    username       VARCHAR2(50)  NOT NULL CONSTRAINT uq_app_users_username UNIQUE,
    full_name      VARCHAR2(100) NOT NULL,
    role_code      VARCHAR2(20)  NOT NULL CONSTRAINT fk_user_role REFERENCES Roles(role_code),
    status         VARCHAR2(10)  DEFAULT 'ACTIVE' NOT NULL
                   CONSTRAINT ck_user_status CHECK (status IN ('ACTIVE', 'INACTIVE')),
    student_id     INT CONSTRAINT fk_user_student    REFERENCES Students(student_id),
    instructor_id  INT CONSTRAINT fk_user_instructor REFERENCES Instructors(instructor_id),
    created_at     DATE DEFAULT SYSDATE NOT NULL,
    -- Login: salted SHA-256, hashed 1000 times; never the password itself
    password_salt  VARCHAR2(32),
    password_hash  VARCHAR2(64),
    failed_logins  NUMBER(2) DEFAULT 0 NOT NULL,
    last_login_at  TIMESTAMP,
    CONSTRAINT ck_user_link CHECK (
           (role_code = 'STUDENT'    AND student_id IS NOT NULL AND instructor_id IS NULL)
        OR (role_code = 'INSTRUCTOR' AND instructor_id IS NOT NULL AND student_id IS NULL)
        OR (role_code IN ('REGISTRAR', 'ADMIN') AND student_id IS NULL AND instructor_id IS NULL))
);

-- ---------------------------------------------------------------------
-- 2. Roles, permissions and sample users
-- ---------------------------------------------------------------------
INSERT INTO Roles VALUES ('STUDENT',    'Views their own academic record');
INSERT INTO Roles VALUES ('INSTRUCTOR', 'Views records of the students they teach and taught');
INSERT INTO Roles VALUES ('REGISTRAR',  'Manages enrollments, terms and grade changes for all students');
INSERT INTO Roles VALUES ('ADMIN',      'Manages users and roles, runs the data load');

INSERT INTO Role_Permissions VALUES ('STUDENT',    'VIEW_OWN_RECORD');
INSERT INTO Role_Permissions VALUES ('INSTRUCTOR', 'VIEW_MY_STUDENTS');
INSERT INTO Role_Permissions VALUES ('REGISTRAR',  'VIEW_ANY_RECORD');
INSERT INTO Role_Permissions VALUES ('ADMIN',      'MANAGE_USERS');
INSERT INTO Role_Permissions VALUES ('ADMIN',      'RUN_LOAD');

INSERT INTO App_Users (user_id, username, full_name, role_code, status, student_id, instructor_id)
VALUES (1, 'admin.eric',      'Eric Mugabo',        'ADMIN',      'ACTIVE',   NULL, NULL);
INSERT INTO App_Users (user_id, username, full_name, role_code, status, student_id, instructor_id)
VALUES (2, 'registrar.ange',  'Ange Kayitesi',      'REGISTRAR',  'ACTIVE',   NULL, NULL);
INSERT INTO App_Users (user_id, username, full_name, role_code, status, student_id, instructor_id)
VALUES (3, 'grace.mukamana',  'Dr. Grace Mukamana', 'INSTRUCTOR', 'ACTIVE',   NULL, 1);
INSERT INTO App_Users (user_id, username, full_name, role_code, status, student_id, instructor_id)
VALUES (4, 'paul.habimana',   'Dr. Paul Habimana',  'INSTRUCTOR', 'INACTIVE', NULL, 2);
INSERT INTO App_Users (user_id, username, full_name, role_code, status, student_id, instructor_id)
VALUES (5, 'linda.uwera',     'Dr. Linda Uwera',    'INSTRUCTOR', 'ACTIVE',   NULL, 3);
INSERT INTO App_Users (user_id, username, full_name, role_code, status, student_id, instructor_id)
VALUES (6, 'alice.johnson',   'Alice Johnson',      'STUDENT',    'ACTIVE',   1,    NULL);
INSERT INTO App_Users (user_id, username, full_name, role_code, status, student_id, instructor_id)
VALUES (7, 'bob.smith',       'Bob Smith',          'STUDENT',    'ACTIVE',   2,    NULL);

COMMIT;

-- ---------------------------------------------------------------------
-- 3. Package pkg_security
-- ---------------------------------------------------------------------
CREATE OR REPLACE PACKAGE pkg_security AS
    -- Named exceptions, so other packages can catch them by name
    e_inactive_user  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_inactive_user, -20001);
    e_not_allowed    EXCEPTION;  PRAGMA EXCEPTION_INIT(e_not_allowed,   -20002);
    e_unknown_user   EXCEPTION;  PRAGMA EXCEPTION_INIT(e_unknown_user,  -20003);

    -- Call first in every action. Raises ORA-20003 (unknown user),
    -- ORA-20001 (inactive account) or ORA-20002 (role not allowed).
    PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2);

    -- 1 if allowed, 0 if not; never raises (for menus in the website)
    FUNCTION can_do (p_user_id IN NUMBER, p_action IN VARCHAR2) RETURN NUMBER;

    -- The user who passed the last access check in this session
    FUNCTION current_user_id RETURN NUMBER;
    FUNCTION current_username RETURN VARCHAR2;

    -- Forget the logged-in user (end of a website request, or before direct SQL)
    PROCEDURE log_out;

    FUNCTION user_id_of       (p_username IN VARCHAR2) RETURN NUMBER;
    FUNCTION username_of      (p_user_id  IN NUMBER)   RETURN VARCHAR2;
    FUNCTION role_of          (p_user_id  IN NUMBER)   RETURN VARCHAR2;
    FUNCTION instructor_id_of (p_user_id  IN NUMBER)   RETURN NUMBER;
    FUNCTION student_id_of    (p_user_id  IN NUMBER)   RETURN NUMBER;

    -- Admin actions (need MANAGE_USERS)
    PROCEDURE create_user (p_admin_id      IN NUMBER,
                           p_username      IN VARCHAR2,
                           p_full_name     IN VARCHAR2,
                           p_role          IN VARCHAR2,
                           p_student_id    IN NUMBER DEFAULT NULL,
                           p_instructor_id IN NUMBER DEFAULT NULL);
    PROCEDURE set_status  (p_admin_id IN NUMBER, p_user_id IN NUMBER, p_status IN VARCHAR2);
    PROCEDURE change_role (p_admin_id      IN NUMBER,
                           p_user_id       IN NUMBER,
                           p_role          IN VARCHAR2,
                           p_student_id    IN NUMBER DEFAULT NULL,
                           p_instructor_id IN NUMBER DEFAULT NULL);
    PROCEDURE list_users  (p_admin_id IN NUMBER);

    -- Login for the website. Returns the user ID and logs the session in.
    -- ORA-20009 wrong username or password (same message for both),
    -- ORA-20010 locked after 5 wrong passwords, ORA-20011 no password set,
    -- ORA-20001 inactive account (only told after a correct password).
    FUNCTION login (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN NUMBER;

    -- Admin sets a password (needs MANAGE_USERS); also unlocks the account.
    -- ORA-20012 when shorter than 8 characters.
    PROCEDURE set_password (p_admin_id IN NUMBER, p_user_id IN NUMBER, p_password IN VARCHAR2);

    -- A user changes their own password (needs the current one).
    PROCEDURE change_own_password (p_user_id      IN NUMBER,
                                   p_old_password IN VARCHAR2,
                                   p_new_password IN VARCHAR2);
END pkg_security;
/

CREATE OR REPLACE PACKAGE BODY pkg_security AS

    g_current_user NUMBER;
    g_current_username App_Users.username%TYPE;

    c_hash_rounds  CONSTANT PLS_INTEGER := 1000;   -- password hashing rounds
    c_max_failed   CONSTANT PLS_INTEGER := 5;      -- wrong passwords before the account locks
    c_wrong_login  CONSTANT VARCHAR2(60) := 'Wrong username or password.';

    e_link_rule  EXCEPTION;  PRAGMA EXCEPTION_INIT(e_link_rule, -2290);   -- check constraint
    c_link_msg   CONSTANT VARCHAR2(200) :=
        'A STUDENT user needs a student ID, an INSTRUCTOR user needs an instructor ID, '
        || 'and REGISTRAR or ADMIN users need neither.';

    PROCEDURE check_access (p_user_id IN NUMBER, p_action IN VARCHAR2) IS
        v_status   App_Users.status%TYPE;
        v_role     App_Users.role_code%TYPE;
        v_username App_Users.username%TYPE;
        v_allowed  NUMBER;
    BEGIN
        log_out;   -- a failed check must not leave the previous user logged in
        BEGIN
            SELECT status, role_code, username
            INTO   v_status, v_role, v_username
            FROM   App_Users
            WHERE  user_id = p_user_id;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20003,
                    'Unknown user ' || NVL(TO_CHAR(p_user_id), '(none)') || '. Log in first.');
        END;

        IF v_status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20001, 'Your account is inactive. Contact the admin.');
        END IF;

        SELECT COUNT(*) INTO v_allowed
        FROM   Role_Permissions
        WHERE  role_code   = v_role
        AND    action_code = UPPER(p_action);

        IF v_allowed = 0 THEN
            RAISE_APPLICATION_ERROR(-20002, 'Role ' || v_role || ' cannot ' || UPPER(p_action) || '.');
        END IF;

        -- Remember who is acting, for the audit history
        g_current_user := p_user_id;
        g_current_username := v_username;
        DBMS_SESSION.SET_IDENTIFIER(v_username);
    END check_access;

    FUNCTION can_do (p_user_id IN NUMBER, p_action IN VARCHAR2) RETURN NUMBER IS
        v_allowed NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_allowed
        FROM   App_Users u
        JOIN   Role_Permissions p ON p.role_code = u.role_code
        WHERE  u.user_id     = p_user_id
        AND    u.status      = 'ACTIVE'
        AND    p.action_code = UPPER(p_action);
        RETURN CASE WHEN v_allowed > 0 THEN 1 ELSE 0 END;
    END can_do;

    FUNCTION current_user_id RETURN NUMBER IS
    BEGIN
        RETURN g_current_user;
    END current_user_id;

    FUNCTION current_username RETURN VARCHAR2 IS
    BEGIN
        RETURN g_current_username;
    END current_username;

    PROCEDURE log_out IS
    BEGIN
        g_current_user     := NULL;
        g_current_username := NULL;
        DBMS_SESSION.CLEAR_IDENTIFIER;
    END log_out;

    FUNCTION user_id_of (p_username IN VARCHAR2) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT user_id INTO v_id FROM App_Users WHERE username = LOWER(TRIM(p_username));
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END user_id_of;

    FUNCTION username_of (p_user_id IN NUMBER) RETURN VARCHAR2 IS
        v_name App_Users.username%TYPE;
    BEGIN
        SELECT username INTO v_name FROM App_Users WHERE user_id = p_user_id;
        RETURN v_name;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END username_of;

    FUNCTION role_of (p_user_id IN NUMBER) RETURN VARCHAR2 IS
        v_role App_Users.role_code%TYPE;
    BEGIN
        SELECT role_code INTO v_role FROM App_Users WHERE user_id = p_user_id;
        RETURN v_role;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END role_of;

    FUNCTION instructor_id_of (p_user_id IN NUMBER) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT instructor_id INTO v_id FROM App_Users WHERE user_id = p_user_id;
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END instructor_id_of;

    FUNCTION student_id_of (p_user_id IN NUMBER) RETURN NUMBER IS
        v_id NUMBER;
    BEGIN
        SELECT student_id INTO v_id FROM App_Users WHERE user_id = p_user_id;
        RETURN v_id;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN RETURN NULL;
    END student_id_of;

    PROCEDURE check_role_exists (p_role VARCHAR2) IS
        v_count NUMBER;
    BEGIN
        SELECT COUNT(*) INTO v_count FROM Roles WHERE role_code = UPPER(p_role);
        IF v_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20006, 'Role ' || UPPER(p_role) || ' does not exist.');
        END IF;
    END check_role_exists;

    PROCEDURE create_user (p_admin_id      IN NUMBER,
                           p_username      IN VARCHAR2,
                           p_full_name     IN VARCHAR2,
                           p_role          IN VARCHAR2,
                           p_student_id    IN NUMBER DEFAULT NULL,
                           p_instructor_id IN NUMBER DEFAULT NULL) IS
        v_id NUMBER;
    BEGIN
        check_access(p_admin_id, 'MANAGE_USERS');
        check_role_exists(p_role);

        SELECT NVL(MAX(user_id), 0) + 1 INTO v_id FROM App_Users;
        INSERT INTO App_Users (user_id, username, full_name, role_code, status, student_id, instructor_id)
        VALUES (v_id, LOWER(TRIM(p_username)), p_full_name, UPPER(p_role), 'ACTIVE',
                p_student_id, p_instructor_id);
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('User ' || v_id || ' (' || LOWER(TRIM(p_username)) || ') created as '
                             || UPPER(p_role) || '.');
    EXCEPTION
        WHEN DUP_VAL_ON_INDEX THEN
            RAISE_APPLICATION_ERROR(-20008, 'Username ' || LOWER(TRIM(p_username)) || ' is already taken.');
        WHEN e_link_rule THEN
            RAISE_APPLICATION_ERROR(-20007, c_link_msg);
    END create_user;

    PROCEDURE set_status (p_admin_id IN NUMBER, p_user_id IN NUMBER, p_status IN VARCHAR2) IS
    BEGIN
        check_access(p_admin_id, 'MANAGE_USERS');

        IF UPPER(p_status) NOT IN ('ACTIVE', 'INACTIVE') OR p_status IS NULL THEN
            RAISE_APPLICATION_ERROR(-20005, 'Status must be ACTIVE or INACTIVE.');
        END IF;
        IF p_user_id = p_admin_id AND UPPER(p_status) = 'INACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20004, 'You cannot deactivate your own account.');
        END IF;

        UPDATE App_Users SET status = UPPER(p_status) WHERE user_id = p_user_id;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Unknown user ' || p_user_id || '.');
        END IF;
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('User ' || p_user_id || ' is now ' || UPPER(p_status) || '.');
    END set_status;

    PROCEDURE change_role (p_admin_id      IN NUMBER,
                           p_user_id       IN NUMBER,
                           p_role          IN VARCHAR2,
                           p_student_id    IN NUMBER DEFAULT NULL,
                           p_instructor_id IN NUMBER DEFAULT NULL) IS
    BEGIN
        check_access(p_admin_id, 'MANAGE_USERS');
        check_role_exists(p_role);

        IF p_user_id = p_admin_id AND UPPER(p_role) <> 'ADMIN' THEN
            RAISE_APPLICATION_ERROR(-20004, 'You cannot remove your own ADMIN role.');
        END IF;

        UPDATE App_Users
        SET    role_code = UPPER(p_role), student_id = p_student_id, instructor_id = p_instructor_id
        WHERE  user_id = p_user_id;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Unknown user ' || p_user_id || '.');
        END IF;
        COMMIT;
        DBMS_OUTPUT.PUT_LINE('User ' || p_user_id || ' is now ' || UPPER(p_role) || '.');
    EXCEPTION
        WHEN e_link_rule THEN
            RAISE_APPLICATION_ERROR(-20007, c_link_msg);
    END change_role;

    PROCEDURE list_users (p_admin_id IN NUMBER) IS
    BEGIN
        check_access(p_admin_id, 'MANAGE_USERS');
        DBMS_OUTPUT.PUT_LINE(RPAD('ID', 5) || RPAD('USERNAME', 18) || RPAD('NAME', 24)
                             || RPAD('ROLE', 12) || RPAD('STATUS', 10) || 'LINKED TO');
        FOR r IN (SELECT user_id, username, full_name, role_code, status, student_id, instructor_id
                  FROM   App_Users
                  ORDER  BY user_id)
        LOOP
            DBMS_OUTPUT.PUT_LINE(RPAD(r.user_id, 5) || RPAD(r.username, 18) || RPAD(r.full_name, 24)
                || RPAD(r.role_code, 12) || RPAD(r.status, 10)
                || CASE WHEN r.student_id    IS NOT NULL THEN 'student '    || r.student_id
                        WHEN r.instructor_id IS NOT NULL THEN 'instructor ' || r.instructor_id
                        ELSE '-' END);
        END LOOP;
    END list_users;

    -- -----------------------------------------------------------------
    -- Passwords
    -- -----------------------------------------------------------------
    -- Salted SHA-256, repeated so that guessing is slow
    FUNCTION hash_password (p_salt VARCHAR2, p_password VARCHAR2) RETURN VARCHAR2 IS
        v_hash VARCHAR2(64) := p_salt || p_password;
    BEGIN
        FOR i IN 1 .. c_hash_rounds LOOP
            SELECT RAWTOHEX(STANDARD_HASH(v_hash || p_salt, 'SHA256')) INTO v_hash FROM dual;
        END LOOP;
        RETURN v_hash;
    END hash_password;

    -- Kept even when the caller's work is rolled back
    PROCEDURE record_login (p_user_id NUMBER, p_success BOOLEAN) IS
        PRAGMA AUTONOMOUS_TRANSACTION;
    BEGIN
        IF p_success THEN
            UPDATE App_Users SET failed_logins = 0, last_login_at = SYSTIMESTAMP
            WHERE  user_id = p_user_id;
        ELSE
            UPDATE App_Users SET failed_logins = LEAST(failed_logins + 1, 99)
            WHERE  user_id = p_user_id;
        END IF;
        COMMIT;
    END record_login;

    PROCEDURE check_new_password (p_password VARCHAR2) IS
    BEGIN
        IF p_password IS NULL OR LENGTH(p_password) < 8 THEN
            RAISE_APPLICATION_ERROR(-20012, 'A password needs at least 8 characters.');
        END IF;
    END check_new_password;

    PROCEDURE store_password (p_user_id NUMBER, p_password VARCHAR2) IS
        v_salt VARCHAR2(32) := DBMS_RANDOM.STRING('X', 32);
        v_hash VARCHAR2(64) := hash_password(v_salt, p_password);
    BEGIN
        UPDATE App_Users
        SET    password_salt = v_salt,
               password_hash = v_hash,
               failed_logins = 0
        WHERE  user_id = p_user_id;
        IF SQL%ROWCOUNT = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Unknown user ' || p_user_id || '.');
        END IF;
        COMMIT;
    END store_password;

    FUNCTION login (p_username IN VARCHAR2, p_password IN VARCHAR2) RETURN NUMBER IS
        v_user App_Users%ROWTYPE;
    BEGIN
        log_out;
        BEGIN
            SELECT * INTO v_user FROM App_Users WHERE username = LOWER(TRIM(p_username));
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20009, c_wrong_login);
        END;

        IF v_user.failed_logins >= c_max_failed THEN
            RAISE_APPLICATION_ERROR(-20010, 'This account is locked after ' || c_max_failed
                || ' wrong passwords. Ask the admin to set a new password.');
        END IF;
        IF v_user.password_hash IS NULL THEN
            RAISE_APPLICATION_ERROR(-20011, 'No password is set for this account. Ask the admin to set one.');
        END IF;
        IF p_password IS NULL OR hash_password(v_user.password_salt, p_password) <> v_user.password_hash THEN
            record_login(v_user.user_id, FALSE);
            RAISE_APPLICATION_ERROR(-20009, c_wrong_login);
        END IF;

        -- The password is right: only now say that the account is inactive
        IF v_user.status <> 'ACTIVE' THEN
            RAISE_APPLICATION_ERROR(-20001, 'Your account is inactive. Contact the admin.');
        END IF;

        record_login(v_user.user_id, TRUE);
        g_current_user     := v_user.user_id;
        g_current_username := v_user.username;
        DBMS_SESSION.SET_IDENTIFIER(v_user.username);
        RETURN v_user.user_id;
    END login;

    PROCEDURE set_password (p_admin_id IN NUMBER, p_user_id IN NUMBER, p_password IN VARCHAR2) IS
    BEGIN
        check_access(p_admin_id, 'MANAGE_USERS');
        check_new_password(p_password);
        store_password(p_user_id, p_password);
        DBMS_OUTPUT.PUT_LINE('Password set for user ' || p_user_id || '; the account is unlocked.');
    END set_password;

    PROCEDURE change_own_password (p_user_id      IN NUMBER,
                                   p_old_password IN VARCHAR2,
                                   p_new_password IN VARCHAR2) IS
        v_salt App_Users.password_salt%TYPE;
        v_hash App_Users.password_hash%TYPE;
    BEGIN
        BEGIN
            SELECT password_salt, password_hash INTO v_salt, v_hash
            FROM   App_Users WHERE user_id = p_user_id AND status = 'ACTIVE';
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20003, 'Unknown or inactive user ' || p_user_id || '.');
        END;
        IF v_hash IS NULL OR hash_password(v_salt, p_old_password) <> v_hash THEN
            RAISE_APPLICATION_ERROR(-20009, 'The current password is wrong.');
        END IF;
        check_new_password(p_new_password);
        g_current_user     := p_user_id;
        g_current_username := username_of(p_user_id);
        store_password(p_user_id, p_new_password);
        DBMS_OUTPUT.PUT_LINE('Your password was changed.');
    END change_own_password;

END pkg_security;
/

-- =====================================================================
-- Demo passwords for the sample users (website login).
-- Every sample user starts with the password Arms@2026.
-- Change one with:  EXEC pkg_security.set_password(1, <user_id>, '<new password>');
-- =====================================================================
BEGIN
    FOR u IN (SELECT user_id FROM App_Users ORDER BY user_id) LOOP
        pkg_security.set_password(p_admin_id => 1, p_user_id => u.user_id, p_password => 'Arms@2026');
    END LOOP;
    pkg_security.log_out;
END;
/

-- =====================================================================
-- 4. DEMO
-- =====================================================================
-- The admin lists users
EXEC pkg_security.list_users(1);

-- Website login
VARIABLE logged_in NUMBER
-- Grace logs in: returns her user ID (3)
EXEC :logged_in := pkg_security.login('grace.mukamana', 'Arms@2026');
PRINT logged_in
-- ORA-20009: wrong password (same message as an unknown username)
EXEC :logged_in := pkg_security.login('grace.mukamana', 'wrong-password');
EXEC :logged_in := pkg_security.login('nobody', 'Arms@2026');
-- ORA-20001: Paul's password is right, but his account is inactive
EXEC :logged_in := pkg_security.login('paul.habimana', 'Arms@2026');
-- ORA-20012: passwords need at least 8 characters
EXEC pkg_security.set_password(1, 7, 'short');

-- Stopped on purpose:
-- ORA-20001: Paul (user 4) is inactive
EXEC pkg_security.check_access(4, 'VIEW_MY_STUDENTS');
-- ORA-20002: a student cannot manage users
EXEC pkg_security.list_users(6);
-- ORA-20003: there is no user 99
EXEC pkg_security.check_access(99, 'VIEW_MY_STUDENTS');
-- ORA-20004: the admin cannot deactivate their own account
EXEC pkg_security.set_status(1, 1, 'INACTIVE');
-- ORA-20007: an INSTRUCTOR user must be linked to an instructor
EXEC pkg_security.create_user(1, 'new.teacher', 'New Teacher', 'INSTRUCTOR');

-- End of the demo: forget the logged-in user, so later direct SQL is
-- recorded in AUDIT_LOG as (direct SQL) and not under a demo user
EXEC pkg_security.log_out;

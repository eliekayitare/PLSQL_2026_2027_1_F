SET SERVEROUTPUT ON
/*
 * File:      00_users_grants.sql
 * Purpose:   Create schema owner (AQUATRACK), application user (AQUATRACK_APP),
 *            and read-only AI user (AI_READER) with least-privilege system grants.
 * Run Order: 00 (Run first in SQL Developer with F5 as a privileged DBA user in FREEPDB1)
 * Author:    Munyurangabo Manzi Sonny (20251SEN186)
 */

DECLARE
    v_con_name   VARCHAR2(128);
    v_pwd_owner  VARCHAR2(128) := '&aquatrack_password';
    v_pwd_app    VARCHAR2(128) := '&aquatrack_app_password';
    v_pwd_ai     VARCHAR2(128) := '&ai_reader_password';

    ex_user_missing EXCEPTION;
    PRAGMA EXCEPTION_INIT(ex_user_missing, -1918);

    PROCEDURE drop_if_exists(p_username IN VARCHAR2) IS
    BEGIN
        EXECUTE IMMEDIATE 'DROP USER ' || p_username || ' CASCADE';
        DBMS_OUTPUT.PUT_LINE('Dropped existing user: ' || p_username);
    EXCEPTION
        WHEN ex_user_missing THEN
            DBMS_OUTPUT.PUT_LINE('User did not exist (clean): ' || p_username);
    END drop_if_exists;

    PROCEDURE validate_pwd(p_label IN VARCHAR2, p_pwd IN VARCHAR2) IS
    BEGIN
        IF p_pwd IS NULL OR LENGTH(TRIM(p_pwd)) < 8 THEN
            RAISE_APPLICATION_ERROR(-20000, p_label || ' must be at least 8 characters.');
        END IF;
        IF INSTR(p_pwd, '"') > 0 THEN
            RAISE_APPLICATION_ERROR(-20000, p_label || ' cannot contain double quotes (").');
        END IF;
    END validate_pwd;
BEGIN
    SELECT SYS_CONTEXT('USERENV', 'CON_NAME') INTO v_con_name FROM DUAL;
    IF UPPER(v_con_name) = 'CDB$ROOT' THEN
        RAISE_APPLICATION_ERROR(
            -20000,
            'Connected to CDB$ROOT. Connect to pluggable database FREEPDB1 before running 00_users_grants.sql.'
        );
    END IF;

    validate_pwd('aquatrack_password', v_pwd_owner);
    validate_pwd('aquatrack_app_password', v_pwd_app);
    validate_pwd('ai_reader_password', v_pwd_ai);

    drop_if_exists('AI_READER');
    drop_if_exists('AQUATRACK_APP');
    drop_if_exists('AQUATRACK');

    EXECUTE IMMEDIATE
        'CREATE USER aquatrack IDENTIFIED BY "' || v_pwd_owner || '" ' ||
        'DEFAULT TABLESPACE users TEMPORARY TABLESPACE temp QUOTA UNLIMITED ON users';
    EXECUTE IMMEDIATE
        'GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE, ' ||
        'CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE TO aquatrack';

    EXECUTE IMMEDIATE
        'CREATE USER aquatrack_app IDENTIFIED BY "' || v_pwd_app || '" ' ||
        'DEFAULT TABLESPACE users TEMPORARY TABLESPACE temp';
    EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO aquatrack_app';

    EXECUTE IMMEDIATE
        'CREATE USER ai_reader IDENTIFIED BY "' || v_pwd_ai || '" ' ||
        'DEFAULT TABLESPACE users TEMPORARY TABLESPACE temp';
    EXECUTE IMMEDIATE 'GRANT CREATE SESSION TO ai_reader';

    DBMS_OUTPUT.PUT_LINE('Created AQUATRACK, AQUATRACK_APP, and AI_READER in ' || v_con_name || '.');
END;
/

SELECT username, account_status, default_tablespace
FROM dba_users
WHERE username IN ('AQUATRACK', 'AQUATRACK_APP', 'AI_READER')
ORDER BY username;

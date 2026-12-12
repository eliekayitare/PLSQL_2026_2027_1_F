-- =====================================================================
-- ARMS - the read-only database user for the AI (part 1 of 2)
-- ---------------------------------------------------------------------
-- Run as SYSTEM (or another DBA), connected to the pluggable database
-- XEPDB1, NOT to the container root. You are asked for a password.
--
-- AI_READER gets only CREATE SESSION: it can log in, nothing else.
-- It cannot create, change or delete anything. What it may read is
-- granted by the ARMS owner in 15_ai_reader_grants.sql (part 2): the
-- aggregated v_ai_* views and nothing more.
--
-- The profile limits each query, so a question from the AI can never
-- slow down the real system.
-- =====================================================================

WHENEVER SQLERROR EXIT FAILURE
-- Never print the password when it is substituted into CREATE USER
SET VERIFY OFF

-- Refuse to run in the container root (would need a C## common user)
BEGIN
    IF SYS_CONTEXT('USERENV', 'CON_NAME') = 'CDB$ROOT' THEN
        RAISE_APPLICATION_ERROR(-20701,
            'Connect to the pluggable database (XEPDB1), not to CDB$ROOT, and run again.');
    END IF;
END;
/

-- Limits for every AI session
CREATE PROFILE ai_reader_limits LIMIT
    SESSIONS_PER_USER        5          -- at most 5 connections at once
    CPU_PER_CALL             3000       -- 30 seconds of CPU per query (unit: 1/100 s)
    LOGICAL_READS_PER_CALL   2000000    -- blocks read per query
    IDLE_TIME                30         -- minutes before an idle session is closed
    FAILED_LOGIN_ATTEMPTS    5
    -- days locked after 5 wrong passwords
    PASSWORD_LOCK_TIME       1;

ACCEPT ai_password CHAR PROMPT 'Password for AI_READER: ' HIDE

CREATE USER ai_reader IDENTIFIED BY "&ai_password"
    PROFILE ai_reader_limits
    DEFAULT TABLESPACE users
    -- QUOTA 0: cannot store anything
    QUOTA 0 ON users;

UNDEFINE ai_password

-- Log in, and nothing else
GRANT CREATE SESSION TO ai_reader;

-- Proof: the only system privilege AI_READER has
SELECT grantee, privilege FROM dba_sys_privs WHERE grantee = 'AI_READER';
SELECT grantee, granted_role FROM dba_role_privs WHERE grantee = 'AI_READER';

WHENEVER SQLERROR CONTINUE

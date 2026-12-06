-- =====================================================================
-- Food Safe Watch - 09a_ai_user_as_system.sql
-- Run as SYSTEM (XEPDB1), BEFORE 09_ai_views.sql.
--
-- The AI gets its OWN database user, AI_READER, that can only log in.
-- It gets no tables. In 09_ai_views.sql, FOODSAFE gives it permission to
-- READ the v_ai_* views - nothing else. So even if the AI wanted to,
-- it could not change, delete or even see the real tables.
-- =====================================================================

CREATE USER ai_reader IDENTIFIED BY AiReader2026;

-- Only the right to connect. No CREATE TABLE, no quota, no other rights.
GRANT CREATE SESSION TO ai_reader;

-- Check: the user exists and has only CREATE SESSION
SELECT grantee, privilege FROM dba_sys_privs WHERE grantee = 'AI_READER';

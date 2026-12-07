-- =====================================================================
-- EV Charge Watch  |  11a_ai_user_as_system.sql
-- AI_READER: the read-only account used by the question-answering module.
-- Executed once by a DBA account (SYSTEM).
--
-- AI_READER may only log in. Read access to the three v_ai_* views is
-- granted by the schema owner in 11b; it receives no tables, no packages
-- and no write privilege, and QUOTA 0 means it cannot store any data.
-- Synonyms let it refer to the views without the owner prefix.
-- =====================================================================

CREATE USER ai_reader IDENTIFIED BY "AiRead_2026"
  DEFAULT TABLESPACE users QUOTA 0 ON users;      -- cannot store anything

GRANT CREATE SESSION TO ai_reader;                 -- can log in, that is all

-- Short names, so AI_READER can write v_ai_... instead of rena.v_ai_...
CREATE OR REPLACE SYNONYM ai_reader.v_ai_sessions_monthly FOR rena.v_ai_sessions_monthly;
CREATE OR REPLACE SYNONYM ai_reader.v_ai_billing_summary  FOR rena.v_ai_billing_summary;
CREATE OR REPLACE SYNONYM ai_reader.v_ai_charger_health   FOR rena.v_ai_charger_health;

-- AI_READER holds exactly one system privilege: CREATE SESSION
SELECT grantee, privilege FROM dba_sys_privs WHERE grantee = 'AI_READER';

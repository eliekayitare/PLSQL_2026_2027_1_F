-- =====================================================================
-- SokoTrust | 00_create_accounts.sql
-- Run as SYSTEM (or another DBA) connected to the PLUGGABLE database,
-- e.g.  sqlplus system/<pwd>@localhost:1521/FREEPDB1 @00_create_accounts.sql
--
-- Creates three database accounts:
--   SOKOTRUST  - schema owner: owns every table, package, trigger, job
--   SOKO_APP   - used by the Streamlit web app. It may only EXECUTE the
--                API packages and SELECT the application views. It has
--                NO direct INSERT/UPDATE/DELETE on tables.
--   SOKO_AI    - used by the AI assistant. Read-only, SELECT on approved
--                views only (grants given in 60_security_grants.sql).
-- Change the passwords before any real use.
-- =====================================================================
SET ECHO ON
WHENEVER SQLERROR CONTINUE

DROP USER soko_ai   CASCADE;
DROP USER soko_app  CASCADE;
DROP USER sokotrust CASCADE;
DROP CONTEXT sokotrust_ctx;

WHENEVER SQLERROR EXIT FAILURE

CREATE USER sokotrust IDENTIFIED BY "SokoTrust#2026"
  DEFAULT TABLESPACE users QUOTA UNLIMITED ON users;
GRANT CREATE SESSION, CREATE TABLE, CREATE VIEW, CREATE SEQUENCE,
      CREATE PROCEDURE, CREATE TRIGGER, CREATE TYPE, CREATE SYNONYM,
      CREATE JOB TO sokotrust;
GRANT CREATE ANY CONTEXT TO sokotrust;

CREATE USER soko_app IDENTIFIED BY "SokoApp#2026";
GRANT CREATE SESSION TO soko_app;

CREATE USER soko_ai IDENTIFIED BY "SokoAI#2026";
GRANT CREATE SESSION TO soko_ai;

-- The application context can only be written by SOKOTRUST.CTX_PKG.
-- Triggers read it to know (a) which application user is acting and
-- (b) whether the trusted import / maintenance routine is running.
CREATE OR REPLACE CONTEXT sokotrust_ctx USING sokotrust.ctx_pkg;

PROMPT Accounts created. Next: connect as SOKOTRUST and run run_all.sql

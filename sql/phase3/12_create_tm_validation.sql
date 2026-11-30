-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.4d (part 1) : Validation views for Transfermarkt rows
--
-- Re-installs the shared rules (fd_validation_objects.sql: ETL_UTIL_PKG
-- now also explains the Transfermarkt reject reasons) and creates the
-- Transfermarkt views (tm_validation_objects.sql). Re-runnable.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/12_create_tm_validation.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name FORMAT A26
COLUMN object_type FORMAT A13
COLUMN reason      FORMAT A28
COLUMN text        FORMAT A110 WORD_WRAPPED

SPOOL docs/evidence/phase3/phase3_step04d1_tm_validation.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

ALTER SESSION SET NLS_NUMERIC_CHARACTERS = '.,';

PROMPT === 1. Shared rules (reason catalogue extended) ===
@@fd_validation_objects.sql

PROMPT === 2. Transfermarkt views ===
@@tm_validation_objects.sql

SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_name IN ('ETL_UTIL_PKG', 'V_TM_GAMES_TYPED', 'V_TM_CLUBS_CHECKED', 'V_TM_GAMES_CHECKED',
                       'V_TM_PLAYERS_CHECKED', 'V_TM_APPEARANCES_CHECKED', 'V_TM_LINEUPS_CHECKED',
                       'V_TM_EVENTS_CHECKED')
ORDER  BY object_name, object_type;

PROMPT === 3. Card parsing check on three real description formats ===
SELECT d AS description,
       CASE REGEXP_SUBSTR(REGEXP_REPLACE(d, '[[:space:]]+', ' '), '(Yellow card|Second yellow|Red card)')
         WHEN 'Yellow card' THEN 'YELLOW' WHEN 'Second yellow' THEN 'SECOND_YELLOW' WHEN 'Red card' THEN 'RED' END AS card_type,
       TRIM(REGEXP_SUBSTR(REGEXP_REPLACE(d, '[[:space:]]+', ' '), ',(.+)$', 1, 1, NULL, 1)) AS card_reason,
       REGEXP_SUBSTR(REGEXP_REPLACE(d, '[[:space:]]+', ' '), '^([0-9]+)\.', 1, 1, NULL, 1) AS season_card_no
FROM  (SELECT '5. Yellow card  , Foul' AS d FROM dual UNION ALL
       SELECT 'Second yellow  , Unsporting behaviour' FROM dual UNION ALL
       SELECT 'Red card' FROM dual);

SPOOL OFF
PROMPT === Script finished ===

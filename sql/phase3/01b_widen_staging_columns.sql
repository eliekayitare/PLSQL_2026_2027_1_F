-- =====================================================================
-- Tactical Intelligence System
-- Phase 3 / Task 3.3b : Widen short staging columns from 10 to 30 chars
--
-- Found by the loader's dry run: 15 real National League matches
-- (2006/07, 2007/08) publish average odds unrounded, e.g. '3.576470588'
-- (11 characters), which did not fit VARCHAR2(10). Staging must accept
-- whatever the source sends - judging values is the validation step's
-- job - so every staging VARCHAR2 shorter than 30 becomes VARCHAR2(30).
-- Widening is always safe: no existing value can become invalid.
--
-- Idempotent: only columns still shorter than 30 are changed.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase3/01b_widen_staging_columns.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO ON
SET DEFINE OFF
SET SERVEROUTPUT ON
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN table_name FORMAT A22

SPOOL docs/evidence/phase3/phase3_step03b_widen_staging_columns.txt

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

DECLARE
  v_changed PLS_INTEGER := 0;
BEGIN
  FOR c IN (SELECT table_name, column_name, char_length
            FROM   user_tab_columns
            WHERE  table_name LIKE 'STG\_%' ESCAPE '\'
            AND    data_type = 'VARCHAR2'
            AND    char_length < 30
            ORDER  BY table_name, column_id) LOOP
    EXECUTE IMMEDIATE 'ALTER TABLE ' || c.table_name
                   || ' MODIFY (' || c.column_name || ' VARCHAR2(30))';
    v_changed := v_changed + 1;
    DBMS_OUTPUT.PUT_LINE('widened ' || RPAD(c.table_name || '.' || c.column_name, 45)
                         || c.char_length || ' -> 30');
  END LOOP;
  DBMS_OUTPUT.PUT_LINE(v_changed || ' column(s) widened.');
END;
/

-- Proof: no staging text column is shorter than 30 any more
SELECT table_name, MIN(char_length) AS shortest_text_column
FROM   user_tab_columns
WHERE  table_name LIKE 'STG\_%' ESCAPE '\'
AND    data_type = 'VARCHAR2'
GROUP  BY table_name
ORDER  BY table_name;

SPOOL OFF

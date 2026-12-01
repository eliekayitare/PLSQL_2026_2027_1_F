-- =====================================================================
-- Tactical Intelligence System
-- Phase 7 / Task 7.1 : Audit logging (requirement 8)
--
--   TIS_AUDIT_PKG.create_audit_trigger  builds an AFTER INSERT/UPDATE/DELETE
--        trigger for a table FROM THE DATA DICTIONARY (its columns and its
--        primary key): every audited table gets the same, complete logic.
--        Each change writes one AUDIT_LOG row: table, operation, record key,
--        old and new values as JSON, app user (CLIENT_IDENTIFIER), Oracle
--        user, OS user, machine, time (defaults on AUDIT_LOG).
--   TIS_AUDIT_PKG.audit_trail            ADMIN (VIEW_AUDIT_LOG): read the log
--   TRG_AUDIT_LOG_APPEND_ONLY            UPDATE / DELETE of AUDIT_LOG -> ORA-20007
--   TRG_PROTECT_AUDIT_DDL   (DDL trigger) TRUNCATE / DROP / ALTER of AUDIT_LOG,
--        and dropping or DISABLING the append-only trigger -> ORA-20007
--
-- Never audited: APP_USERS.password_hash (a password change is visible as a
-- new PASSWORD_CHANGED_AT, never as a hash). Bulk football data (MATCHES,
-- APPEARANCES ...) is not audited row by row: its lineage is ETL_RUNS.
--
-- Honest limit: the schema OWNER could still drop the DDL trigger first.
-- Full separation of duties needs Oracle Unified Auditing, configured by a
-- DBA outside this schema; this design protects the log against the app,
-- against mistakes and against casual tampering.
--
-- Run AS TACTICAL_ADMIN, from the project folder:
--     SQL> @sql/phase7/01_create_audit.sql
--     SQL> @sql/tests/test_audit.sql
-- =====================================================================

WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET ECHO OFF
SET DEFINE OFF
SET SERVEROUTPUT ON SIZE UNLIMITED
SET LINESIZE 200 PAGESIZE 100 TRIMSPOOL ON
COLUMN object_name  FORMAT A30
COLUMN object_type  FORMAT A13
COLUMN trigger_name FORMAT A30
COLUMN table_name   FORMAT A20
COLUMN event        FORMAT A40

BEGIN
  IF SYS_CONTEXT('USERENV', 'CON_NAME') <> 'TACTICAL_INTELLIGENCE_SYSTEM'
     OR SYS_CONTEXT('USERENV', 'SESSION_USER') <> 'TACTICAL_ADMIN' THEN
    RAISE_APPLICATION_ERROR(-20900,
      'Run this as TACTICAL_ADMIN connected to TACTICAL_INTELLIGENCE_SYSTEM.');
  END IF;
END;
/

SPOOL docs/evidence/phase7/phase7_step01_audit.txt

MERGE INTO error_codes e
USING (SELECT 20007 AS n FROM dual) s ON (e.error_number = s.n)
WHEN NOT MATCHED THEN INSERT (error_number, error_name, area, message)
VALUES (20007, 'AUDIT_PROTECTED', 'Phase 7', 'The audit log is append-only and cannot be changed, emptied or dropped');
COMMIT;

-- =====================================================================
-- TIS_AUDIT_PKG
-- =====================================================================
CREATE OR REPLACE PACKAGE tis_audit_pkg AUTHID DEFINER AS

  -- p_exclude      : comma list of columns never written to the log
  -- p_update_of    : comma list; if given, an UPDATE is audited only when one
  --                  of these columns changes (e.g. not every login timestamp)
  -- p_only_updates : TRUE = audit updates only, not inserts/deletes (used for
  --                  PLAYERS: inserts come from the ETL, whose lineage is ETL_RUNS)
  PROCEDURE create_audit_trigger(p_table        IN VARCHAR2,
                                 p_exclude      IN VARCHAR2 DEFAULT NULL,
                                 p_update_of    IN VARCHAR2 DEFAULT NULL,
                                 p_only_updates IN BOOLEAN  DEFAULT FALSE);

  -- ADMIN (VIEW_AUDIT_LOG): the newest p_rows audit entries, optionally for one table
  FUNCTION audit_trail(p_table IN VARCHAR2 DEFAULT NULL, p_rows IN NUMBER DEFAULT 200) RETURN SYS_REFCURSOR;

END tis_audit_pkg;
/

CREATE OR REPLACE PACKAGE BODY tis_audit_pkg AS

  FUNCTION in_list(p_col IN VARCHAR2, p_list IN VARCHAR2) RETURN BOOLEAN IS
  BEGIN
    RETURN p_list IS NOT NULL
       AND INSTR(',' || UPPER(REPLACE(p_list, ' ', '')) || ',', ',' || p_col || ',') > 0;
  END in_list;

  -- JSON_OBJECT('col' VALUE :NEW.col, ...) for all audited columns
  FUNCTION json_of(p_table IN VARCHAR2, p_exclude IN VARCHAR2, p_side IN VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(32767);
  BEGIN
    FOR c IN (SELECT column_name FROM user_tab_columns WHERE table_name = p_table ORDER BY column_id) LOOP
      IF NOT in_list(c.column_name, p_exclude) THEN
        v := v || CASE WHEN v IS NOT NULL THEN ', ' END
               || '''' || LOWER(c.column_name) || ''' VALUE ' || p_side || '.' || c.column_name;
      END IF;
    END LOOP;
    RETURN 'JSON_OBJECT(' || v || ' RETURNING CLOB)';
  END json_of;

  -- record key = primary-key columns joined with ','
  FUNCTION key_of(p_table IN VARCHAR2, p_side IN VARCHAR2) RETURN VARCHAR2 IS
    v VARCHAR2(4000);
  BEGIN
    FOR c IN (SELECT cc.column_name
              FROM   user_constraints k JOIN user_cons_columns cc ON cc.constraint_name = k.constraint_name
              WHERE  k.table_name = p_table AND k.constraint_type = 'P'
              ORDER  BY cc.position) LOOP
      v := v || CASE WHEN v IS NOT NULL THEN ' || '','' || ' END || 'TO_CHAR(' || p_side || '.' || c.column_name || ')';
    END LOOP;
    RETURN v;
  END key_of;

  PROCEDURE create_audit_trigger(p_table        IN VARCHAR2,
                                 p_exclude      IN VARCHAR2 DEFAULT NULL,
                                 p_update_of    IN VARCHAR2 DEFAULT NULL,
                                 p_only_updates IN BOOLEAN  DEFAULT FALSE) IS
    v_table  VARCHAR2(128) := UPPER(p_table);
    v_events VARCHAR2(400);
    v_ddl    VARCHAR2(32767);
    c_user   CONSTANT VARCHAR2(80) := 'SUBSTR(SYS_CONTEXT(''USERENV'', ''CLIENT_IDENTIFIER''), 1, 30)';
  BEGIN
    v_events := CASE WHEN p_only_updates THEN NULL ELSE 'INSERT OR DELETE OR ' END
             || 'UPDATE' || CASE WHEN p_update_of IS NOT NULL
                                 THEN ' OF ' || UPPER(REPLACE(p_update_of, ' ', '')) END;
    v_ddl :=
         'CREATE OR REPLACE TRIGGER trg_audit_' || LOWER(v_table) || CHR(10)
      || 'AFTER ' || v_events || ' ON ' || v_table || ' FOR EACH ROW' || CHR(10)
      || '-- generated by tis_audit_pkg.create_audit_trigger: do not edit by hand' || CHR(10)
      || 'BEGIN' || CHR(10)
      || '  IF INSERTING THEN' || CHR(10)
      || '    INSERT INTO audit_log (table_name, operation, record_key, new_values, app_username)' || CHR(10)
      || '    VALUES (''' || v_table || ''', ''INSERT'', ' || key_of(v_table, ':NEW') || ', '
      ||            json_of(v_table, p_exclude, ':NEW') || ', ' || c_user || ');' || CHR(10)
      || '  ELSIF UPDATING THEN' || CHR(10)
      || '    INSERT INTO audit_log (table_name, operation, record_key, old_values, new_values, app_username)' || CHR(10)
      || '    VALUES (''' || v_table || ''', ''UPDATE'', ' || key_of(v_table, ':NEW') || ', '
      ||            json_of(v_table, p_exclude, ':OLD') || ', ' || json_of(v_table, p_exclude, ':NEW')
      ||            ', ' || c_user || ');' || CHR(10)
      || '  ELSE' || CHR(10)
      || '    INSERT INTO audit_log (table_name, operation, record_key, old_values, app_username)' || CHR(10)
      || '    VALUES (''' || v_table || ''', ''DELETE'', ' || key_of(v_table, ':OLD') || ', '
      ||            json_of(v_table, p_exclude, ':OLD') || ', ' || c_user || ');' || CHR(10)
      || '  END IF;' || CHR(10)
      || 'END;';
    EXECUTE IMMEDIATE v_ddl;
    DBMS_OUTPUT.PUT_LINE('audit trigger created: TRG_AUDIT_' || v_table
                         || ' on ' || v_events
                         || CASE WHEN p_exclude IS NOT NULL THEN ' (never logged: ' || UPPER(p_exclude) || ')' END);
  END create_audit_trigger;

  FUNCTION audit_trail(p_table IN VARCHAR2 DEFAULT NULL, p_rows IN NUMBER DEFAULT 200) RETURN SYS_REFCURSOR IS
    v_user NUMBER := tis_security_pkg.authorize('VIEW_AUDIT_LOG');
    rc     SYS_REFCURSOR;
  BEGIN
    OPEN rc FOR
      SELECT audit_id, changed_at, table_name, operation, record_key, app_username, db_user,
             old_values, new_values
      FROM   audit_log
      WHERE  p_table IS NULL OR table_name = UPPER(p_table)
      ORDER  BY audit_id DESC
      FETCH  FIRST LEAST(NVL(p_rows, 200), 5000) ROWS ONLY;
    RETURN rc;
  END audit_trail;

END tis_audit_pkg;
/

SHOW ERRORS PACKAGE tis_audit_pkg
SHOW ERRORS PACKAGE BODY tis_audit_pkg

-- =====================================================================
-- Generate the audit triggers
-- =====================================================================
BEGIN
  tis_audit_pkg.create_audit_trigger('BUSINESS_RULES');
  tis_audit_pkg.create_audit_trigger('ROLE_PERMISSIONS');
  -- logins change last_login_at / failed_attempts: LOGIN_HISTORY covers those
  tis_audit_pkg.create_audit_trigger('APP_USERS', p_exclude => 'PASSWORD_HASH',
    p_update_of => 'USERNAME,FULL_NAME,ROLE_CODE,STATUS,TEAM_ID,PASSWORD_CHANGED_AT,LOCKED_UNTIL');
  tis_audit_pkg.create_audit_trigger('INJURIES');
  tis_audit_pkg.create_audit_trigger('FITNESS_ASSESSMENTS');
  tis_audit_pkg.create_audit_trigger('SCOUT_REPORTS');
  tis_audit_pkg.create_audit_trigger('LINEUPS');
  tis_audit_pkg.create_audit_trigger('LINEUP_PLAYERS');
  tis_audit_pkg.create_audit_trigger('SUSPENSIONS');
  tis_audit_pkg.create_audit_trigger('ALERTS');
  tis_audit_pkg.create_audit_trigger('PLAYERS', p_update_of => 'STATUS,CURRENT_TEAM_ID', p_only_updates => TRUE);
END;
/

-- =====================================================================
-- The audit log is append-only
-- =====================================================================
CREATE OR REPLACE TRIGGER trg_audit_log_append_only
BEFORE UPDATE OR DELETE ON audit_log
FOR EACH ROW
BEGIN
  tis_security_pkg.raise_error(20007, CASE WHEN UPDATING THEN 'UPDATE' ELSE 'DELETE' END
                                      || ' of audit entry ' || :OLD.audit_id || ' refused');
END;
/

-- DDL protection: TRUNCATE bypasses row triggers, so it is blocked here
CREATE OR REPLACE TRIGGER trg_protect_audit_ddl
BEFORE DROP OR TRUNCATE OR ALTER ON SCHEMA
DECLARE
  v_n    PLS_INTEGER;
  v_sql  ora_name_list_t;
  v_text VARCHAR2(4000);
BEGIN
  IF ora_dict_obj_type = 'TABLE' AND ora_dict_obj_name = 'AUDIT_LOG' THEN
    tis_security_pkg.raise_error(20007, ora_sysevent || ' of AUDIT_LOG refused');
  END IF;
  IF ora_dict_obj_type = 'TRIGGER' AND ora_dict_obj_name = 'TRG_AUDIT_LOG_APPEND_ONLY' THEN
    IF ora_sysevent = 'DROP' THEN
      tis_security_pkg.raise_error(20007, 'dropping the append-only trigger refused');
    END IF;
    v_n := ora_sql_txt(v_sql);                       -- ALTER ... COMPILE is allowed, DISABLE is not
    FOR i IN 1 .. NVL(v_n, 0) LOOP
      v_text := SUBSTR(v_text || v_sql(i), 1, 4000);
    END LOOP;
    IF UPPER(v_text) LIKE '%DISABLE%' THEN
      tis_security_pkg.raise_error(20007, 'disabling the append-only trigger refused');
    END IF;
  END IF;
END;
/

SHOW ERRORS TRIGGER trg_audit_log_append_only
SHOW ERRORS TRIGGER trg_protect_audit_ddl

GRANT EXECUTE ON tis_audit_pkg TO tis_app_role;

-- =====================================================================
-- Verification
-- =====================================================================
SELECT object_name, object_type, status FROM user_objects
WHERE  object_name = 'TIS_AUDIT_PKG' OR object_name LIKE 'TRG\_AUDIT%' ESCAPE '\'
   OR  object_name = 'TRG_PROTECT_AUDIT_DDL'
ORDER  BY object_type, object_name;

SELECT trigger_name, table_name, triggering_event AS event, status
FROM   user_triggers
WHERE  trigger_name LIKE 'TRG\_AUDIT%' ESCAPE '\' OR trigger_name = 'TRG_PROTECT_AUDIT_DDL'
ORDER  BY trigger_name;

PROMPT --- the generated code of one trigger (APP_USERS: no password_hash in it)
SELECT text FROM user_source WHERE name = 'TRG_AUDIT_APP_USERS' AND type = 'TRIGGER' ORDER BY line;

SPOOL OFF
PROMPT === Script finished. Now run: @sql/tests/test_audit.sql ===

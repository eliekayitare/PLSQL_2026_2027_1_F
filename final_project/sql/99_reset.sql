-- =====================================================================
-- 99_reset.sql   Wipes everything in the CURRENT schema so you can rebuild.
-- Safety: it refuses to run anywhere except CLIMATE_DEV or CLIMATE_CLASS,
-- so it can never touch your class practice tables.
-- =====================================================================
DECLARE
  v_schema VARCHAR2(30) := SYS_CONTEXT('USERENV', 'CURRENT_SCHEMA');
BEGIN
  IF v_schema NOT IN ('CLIMATE_DEV', 'CLIMATE_CLASS') THEN
    RAISE_APPLICATION_ERROR(-20999, 'Reset refused: connected to ' || v_schema ||
                            '. Connect as CLIMATE_DEV or CLIMATE_CLASS.');
  END IF;

  -- drop code objects and views first
  FOR o IN (SELECT object_name, object_type FROM user_objects
            WHERE object_type IN ('PACKAGE','PROCEDURE','FUNCTION','VIEW')) LOOP
    EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' ' || o.object_name;
  END LOOP;

  -- then tables (this also drops their triggers, indexes and identity sequences)
  FOR t IN (SELECT table_name FROM user_tables) LOOP
    EXECUTE IMMEDIATE 'DROP TABLE ' || t.table_name || ' CASCADE CONSTRAINTS PURGE';
  END LOOP;

  DBMS_OUTPUT.PUT_LINE('Schema ' || v_schema || ' is now empty.');
END;
/

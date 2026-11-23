SET SERVEROUTPUT ON
SELECT SYS_CONTEXT('USERENV','CURRENT_USER') AS connected_as FROM dual;

DECLARE
  v_user VARCHAR2(128) := SYS_CONTEXT('USERENV','CURRENT_USER');
BEGIN
  IF v_user IN ('SYS','SYSTEM','HR') THEN
    RAISE_APPLICATION_ERROR(-20001, 'Refusing to reset schema ' || v_user);
  END IF;
  DBMS_OUTPUT.PUT_LINE('Resetting schema: ' || v_user);

  -- 1. Scheduler jobs
  FOR r IN (SELECT job_name FROM user_scheduler_jobs) LOOP
    DBMS_SCHEDULER.DROP_JOB(job_name => r.job_name, force => TRUE);
  END LOOP;

  -- 2. Code objects, views, sequences, synonyms, types
  FOR r IN (SELECT object_type, object_name
              FROM user_objects
             WHERE object_type IN ('TRIGGER','VIEW','MATERIALIZED VIEW','PACKAGE',
                                   'PROCEDURE','FUNCTION','SYNONYM','SEQUENCE')
             ORDER BY CASE object_type WHEN 'TRIGGER' THEN 1 WHEN 'VIEW' THEN 2
                      WHEN 'MATERIALIZED VIEW' THEN 3 ELSE 4 END) LOOP
    BEGIN
      EXECUTE IMMEDIATE 'DROP ' || r.object_type || ' "' || r.object_name || '"';
    EXCEPTION WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Skipped ' || r.object_type || ' ' || r.object_name || ': ' || SQLERRM);
    END;
  END LOOP;

  -- 3. Tables, constraints and all
  FOR r IN (SELECT table_name FROM user_tables
             WHERE table_name NOT LIKE 'BIN$%' AND nested = 'NO') LOOP
    BEGIN
      EXECUTE IMMEDIATE 'DROP TABLE "' || r.table_name || '" CASCADE CONSTRAINTS PURGE';
    EXCEPTION WHEN OTHERS THEN
      DBMS_OUTPUT.PUT_LINE('Skipped table ' || r.table_name || ': ' || SQLERRM);
    END;
  END LOOP;

  -- 4. Types
  FOR r IN (SELECT type_name FROM user_types) LOOP
    BEGIN
      EXECUTE IMMEDIATE 'DROP TYPE "' || r.type_name || '" FORCE';
    EXCEPTION WHEN OTHERS THEN NULL;
    END;
  END LOOP;

  EXECUTE IMMEDIATE 'PURGE RECYCLEBIN';
  DBMS_OUTPUT.PUT_LINE('Done.');
END;
/


SELECT object_type, COUNT(*) FROM user_objects GROUP BY object_type;
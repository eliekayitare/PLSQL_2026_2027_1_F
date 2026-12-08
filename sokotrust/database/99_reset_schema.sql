-- =====================================================================
-- SokoTrust | 99_reset_schema.sql   (run as SOKOTRUST)
-- Removes EVERY object owned by SOKOTRUST (tables + data, packages,
-- views, triggers, sequences, scheduler jobs) so run_all.sql can be run
-- again on an empty schema. The accounts SOKOTRUST, SOKO_APP and SOKO_AI
-- are kept, so no SYSTEM login or session killing is needed.
-- WARNING: all imported data and test results are deleted.
-- =====================================================================
SET SERVEROUTPUT ON
BEGIN
  FOR j IN (SELECT job_name FROM user_scheduler_jobs) LOOP
    DBMS_SCHEDULER.DROP_JOB(j.job_name, TRUE);
  END LOOP;
  FOR o IN (SELECT object_name, object_type FROM user_objects
             WHERE object_type IN ('TABLE','VIEW','PACKAGE','PROCEDURE','FUNCTION','SEQUENCE','TYPE','SYNONYM')
               AND object_name NOT LIKE 'BIN$%'
             ORDER BY CASE object_type WHEN 'TABLE' THEN 1 ELSE 2 END) LOOP
    BEGIN
      IF o.object_type = 'TABLE' THEN
        EXECUTE IMMEDIATE 'DROP TABLE "' || o.object_name || '" CASCADE CONSTRAINTS PURGE';
      ELSE
        EXECUTE IMMEDIATE 'DROP ' || o.object_type || ' "' || o.object_name || '"';
      END IF;
    EXCEPTION
      WHEN OTHERS THEN NULL;   -- e.g. identity sequences, already removed with their table
    END;
  END LOOP;
END;
/
SELECT COUNT(*) AS objects_left FROM user_objects WHERE object_name NOT LIKE 'BIN$%';
PROMPT Reset finished. objects_left should be 0. Now run run_all.sql

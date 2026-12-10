WHENEVER SQLERROR EXIT SQL.SQLCODE ROLLBACK
SET SERVEROUTPUT ON
@@01_tables.sql
@@02_external.sql
@@03_packages.sql
@@04_triggers.sql
@@05_scheduler.sql
@@06_views.sql
-- Fail installation if any PL/SQL object is invalid, even if CREATE emitted only a warning.
DECLARE n NUMBER;
BEGIN SELECT COUNT(*) INTO n FROM user_objects WHERE status='INVALID';
 IF n>0 THEN raise_application_error(-20020,'Invalid objects; inspect USER_ERRORS'); END IF;
END;
/
PROMPT Install complete. Run 07_access.sql after creating separate accounts. Scheduler is disabled until setup is ready.

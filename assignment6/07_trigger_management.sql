--07_trigger_management.sql--
SET SERVEROUTPUT ON
--List all your triggers--
SELECT trigger_name, table_name, trigger_type, triggering_event, status
FROM   user_triggers
ORDER  BY table_name, trigger_name;
--Disable the audit trigger, test, and enable it again
-- 1. Turn the audit trigger off
ALTER TRIGGER trg_enrollments_audit DISABLE;

-- 2. Change a row (the trigger is off, so nothing should be audited)
UPDATE enrollments SET score = score WHERE enrollment_id = 1;

-- 3. Show that no audit row was written
SELECT COUNT(*) AS audit_rows_for_enrollment_1
FROM   enrollment_audit
WHERE  enrollment_id = 1;

-- 4. Undo the update
ROLLBACK;

-- 5. Turn the audit trigger back on
ALTER TRIGGER trg_enrollments_audit ENABLE;
---Show that everything is VALID and ENABLED--
-- Packages and triggers: are they compiled correctly?
SELECT object_name, object_type, status
FROM   user_objects
WHERE  object_type IN ('TRIGGER','PACKAGE','PACKAGE BODY')
AND    (object_name LIKE 'TRG_%' OR object_name IN ('REPORT_PKG','REG_UTIL_PKG','REGISTRAR_PKG'))
ORDER  BY object_type, object_name;

-- Triggers: are they switched on?
SELECT trigger_name, status
FROM   user_triggers
ORDER  BY trigger_name;
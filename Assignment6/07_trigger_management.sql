-- List all triggers and their status
SELECT trigger_name,
       table_name,
       trigger_type,
       triggering_event,
       status
FROM user_triggers
ORDER BY table_name, trigger_name;
ALTER TRIGGER trg_enrollments_audit DISABLE;
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

SELECT COUNT(*) AS audit_count
FROM enrollment_audit;
UPDATE enrollments
SET score = score
WHERE enrollment_id = 1;
SELECT COUNT(*) AS audit_count
FROM enrollment_audit;
ROLLBACK;
ALTER TRIGGER trg_enrollments_audit ENABLE;
SELECT trigger_name, status
FROM user_triggers
WHERE trigger_name = 'TRG_ENROLLMENTS_AUDIT';

SELECT trigger_name, status
FROM user_triggers
ORDER BY trigger_name;

SELECT object_name, object_type, status
FROM user_objects
WHERE object_name IN (
    'TRG_SUPPORT_PKG',
    'REG_UTIL_PKG',
    'REPORT_PKG'
)
ORDER BY object_name, object_type;
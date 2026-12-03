
-- Trigger Management
-- ===================================

-- List all triggers
select
    trigger_name,
    table_name,
    trigger_type,
    triggering_event,
    status
from user_triggers
where trigger_name like 'TRG_%'
order by trigger_name;

-- Disable the audit trigger
alter trigger trg_enrollments_audit disable;
-- Update an enrollment

-----------Rollback-----------
rollback;
-- Enable the audit trigger again
alter trigger trg_enrollments_audit enable;
-- Check trigger status
select
    trigger_name,
    status
from user_triggers
where trigger_name like 'TRG_%'
order by trigger_name;

-- Check package status
select
    object_name,
    object_type,
    status
from user_objects
where object_name IN (
    'TRG_SUPPORT_PKG',
    'REPORT_PKG')
order by object_type, object_name;



-- reset the demo data so every demo starts from a clean state
-- keeps: real data, schedule, health centres, the 7 test accounts, predictions, coverage alerts

delete from alerts where alert_type = 'DOSE_OVERDUE';
delete from notifications;
delete from child_doses;
delete from child_guardians;
delete from children;

update alerts set status = 'OPEN', closed_by = null, closed_at = null where status <> 'OPEN';

update thresholds set value = 95 where code = 'TARGET_COVERAGE';
update thresholds set value = 5 where code = 'BIG_DROP';
update thresholds set value = 3 where code = 'REMINDER_DAYS';

-- history last, because the steps above write to it
delete from audit_log;

commit;

select 'children' t, count(*) n from children
union all select 'child_doses', count(*) from child_doses
union all select 'notifications', count(*) from notifications
union all select 'audit_log', count(*) from audit_log
union all select 'open alerts', count(*) from alerts where status = 'OPEN'
union all select 'app_users', count(*) from app_users
union all select 'predictions', count(*) from predictions;

select code, value from thresholds order by code; 
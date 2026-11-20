-- phase 9: reminders for the parents and overdue doses, run as vaxgap
-- the daily job runs run_daily every morning

create or replace package reminder_pkg as
-- the daily work: reminders, overdue doses, alerts and messages for the parents
-- p_today is only changed in tests, the job always uses the real date
procedure run_daily (p_today date default trunc(sysdate));
-- the messages of the parent who is logged in, only for the own children
function my_notifications return sys_refcursor;
end reminder_pkg;
/

create or replace package body reminder_pkg as

procedure run_daily (p_today date default trunc(sysdate)) is
v_days number;
v_created number;
v_sent number;
v_overdue number;
v_alerts number;
v_messages number;
begin
-- how many days before the due date the parent gets the reminder
select value into v_days from thresholds where code = 'REMINDER_DAYS';

-- 1 a reminder for every parent of every dose that is not given yet, planned for the due date minus the days
insert into notifications (guardian_id, dose_id, kind, message, send_on)
select cg.guardian_id, d.dose_id, 'REMINDER',
'reminder: ' || v.code || ' dose ' || s.dose_number || ' of ' || c.full_name || ' is due on ' || to_char(d.due_date, 'yyyy-mm-dd'),
d.due_date - v_days
from child_doses d
join children c on c.child_id = d.child_id
join child_guardians cg on cg.child_id = c.child_id
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where d.status = 'PENDING' and d.due_date >= p_today and c.status = 'ACTIVE'
and not exists (select 1 from notifications n
where n.guardian_id = cg.guardian_id and n.dose_id = d.dose_id and n.kind = 'REMINDER');
v_created := sql%rowcount;

-- 2 the reminders whose day has come are sent, if the dose is still not given
update notifications n
set n.status = 'SENT', n.sent_at = systimestamp
where n.status = 'PENDING' and n.send_on <= p_today
and exists (select 1 from child_doses d where d.dose_id = n.dose_id and d.status = 'PENDING');
v_sent := sql%rowcount;

-- 3 a dose that is still not given after the due date plus the grace days becomes overdue
update child_doses d
set d.status = 'OVERDUE'
where d.status = 'PENDING'
and d.due_date + (select s.grace_days from vaccine_schedule s where s.schedule_id = d.schedule_id) < p_today;
v_overdue := sql%rowcount;

-- 4 an alert for the nurses and the officers, one for each overdue dose
insert into alerts (alert_type, vaccine_id, dose_id, message)
select 'DOSE_OVERDUE', s.vaccine_id, d.dose_id,
'overdue: ' || v.code || ' dose ' || s.dose_number || ' of ' || c.full_name || ' was due on ' || to_char(d.due_date, 'yyyy-mm-dd')
from child_doses d
join children c on c.child_id = d.child_id
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where d.status = 'OVERDUE'
and not exists (select 1 from alerts a where a.dose_id = d.dose_id and a.alert_type = 'DOSE_OVERDUE');
v_alerts := sql%rowcount;

-- 5 an overdue message for every parent, sent at once
insert into notifications (guardian_id, dose_id, kind, message, send_on, status, sent_at)
select cg.guardian_id, d.dose_id, 'OVERDUE',
'overdue: ' || v.code || ' dose ' || s.dose_number || ' of ' || c.full_name || ' was due on ' || to_char(d.due_date, 'yyyy-mm-dd') || ', please come to the health centre',
p_today, 'SENT', systimestamp
from child_doses d
join children c on c.child_id = d.child_id
join child_guardians cg on cg.child_id = c.child_id
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where d.status = 'OVERDUE'
and not exists (select 1 from notifications n
where n.guardian_id = cg.guardian_id and n.dose_id = d.dose_id and n.kind = 'OVERDUE');
v_messages := sql%rowcount;

dbms_output.put_line('reminders planned: ' || v_created || ', sent: ' || v_sent || ', doses overdue: ' || v_overdue || ', alerts: ' || v_alerts || ', overdue messages: ' || v_messages);
end run_daily;

function my_notifications return sys_refcursor is
v_cursor sys_refcursor;
v_user number;
begin
security_pkg.require_role('PARENT');
v_user := security_pkg.current_user_id;
-- only the sent messages of the children of this parent
open v_cursor for
select n.notification_id, c.full_name as child, n.kind, n.message, n.send_on
from notifications n
join guardians g on g.guardian_id = n.guardian_id
join child_doses d on d.dose_id = n.dose_id
join children c on c.child_id = d.child_id
where g.user_id = v_user and n.status = 'SENT'
order by n.send_on desc, n.notification_id;
return v_cursor;
end my_notifications;

end reminder_pkg;
/
show errors

-- the daily job, every morning at 6
begin
begin
dbms_scheduler.drop_job('DAILY_REMINDERS', force => true);
exception when others then
null;
end;
dbms_scheduler.create_job(
job_name => 'DAILY_REMINDERS',
job_type => 'PLSQL_BLOCK',
job_action => 'begin reminder_pkg.run_daily; commit; end;',
start_date => systimestamp,
repeat_interval => 'FREQ=DAILY;BYHOUR=6;BYMINUTE=0;BYSECOND=0',
enabled => true,
comments => 'reminders for the parents and overdue doses');
end;
/

-- check: the job exists and is enabled
select job_name, enabled, repeat_interval from user_scheduler_jobs where job_name = 'DAILY_REMINDERS';

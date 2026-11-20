-- phase 9: test of the reminders, run as vaxgap, everything is rolled back at the end
set serveroutput on

declare
v_child number;
v_count number;
v_cursor sys_refcursor;
v_id number;
v_name varchar2(100);
v_kind varchar2(10);
v_msg varchar2(400);
v_send date;
-- a test that must stop with the expected error code
procedure report (p_test varchar2, p_text varchar2, p_expected number, p_code number) is
begin
if p_code = p_expected then
dbms_output.put_line(p_test || ' PASS ' || p_text);
else
dbms_output.put_line(p_test || ' FAIL ' || p_text || ' (code ' || p_code || ')');
end if;
end report;
-- a test that must work
procedure ok (p_test varchar2, p_text varchar2, p_good boolean) is
begin
if p_good then
dbms_output.put_line(p_test || ' PASS ' || p_text);
else
dbms_output.put_line(p_test || ' FAIL ' || p_text);
end if;
end ok;
-- how many messages the logged in parent can see
function visible return number is
v_cur sys_refcursor;
v_n number := 0;
begin
v_cur := reminder_pkg.my_notifications;
loop
fetch v_cur into v_id, v_name, v_kind, v_msg, v_send;
exit when v_cur%notfound;
v_n := v_n + 1;
end loop;
close v_cur;
return v_n;
end visible;
begin
-- a child of 39 days, the first doses are due in 3 days
security_pkg.login('nurse1', 'Pass2026');
v_child := child_pkg.register_child('Reminder Baby', trunc(sysdate) - 39, 'F', 'parent1');

-- the job runs today
reminder_pkg.run_daily(trunc(sysdate));

select count(*) into v_count from notifications n join child_doses d on d.dose_id = n.dose_id
where d.child_id = v_child and n.kind = 'REMINDER';
ok('T1', 'a reminder is planned for each of the 20 doses', v_count = 20);

select count(*) into v_count from notifications n join child_doses d on d.dose_id = n.dose_id
where d.child_id = v_child and n.kind = 'REMINDER' and n.status = 'SENT';
ok('T2', '6 reminders are sent today, for the 6 doses due in 3 days', v_count = 6);

select count(*) into v_count from notifications n join child_doses d on d.dose_id = n.dose_id
where d.child_id = v_child and n.kind = 'REMINDER' and n.status = 'PENDING';
ok('T3', '14 reminders wait for their day', v_count = 14);

select count(*) into v_count from notifications n join child_doses d on d.dose_id = n.dose_id
where d.child_id = v_child and n.status = 'SENT' and d.due_date - n.send_on = 3;
ok('T4', 'the reminders are sent exactly 3 days before the due date', v_count = 6);

-- what the parents see
security_pkg.login('parent1', 'Pass2026');
ok('T5', 'the parent sees the 6 sent reminders of the own child', visible = 6);
security_pkg.login('parent2', 'Pass2026');
ok('T6', 'another parent sees nothing', visible = 0);

-- a nurse cannot read the messages of the parents
security_pkg.login('nurse1', 'Pass2026');
begin
v_cursor := reminder_pkg.my_notifications;
report('T7', 'a nurse cannot read parent messages', -20304, 0);
exception when others then
report('T7', 'a nurse cannot read parent messages', -20304, sqlcode);
end;

-- 18 days later the first doses are 15 days past the due date, more than the 14 grace days
reminder_pkg.run_daily(trunc(sysdate) + 18);

select count(*) into v_count from child_doses where child_id = v_child and status = 'OVERDUE';
ok('T8', '6 doses became overdue', v_count = 6);

select count(*) into v_count from alerts a join child_doses d on d.dose_id = a.dose_id
where d.child_id = v_child and a.alert_type = 'DOSE_OVERDUE';
ok('T9', 'an alert was created for each overdue dose', v_count = 6);

select count(*) into v_count from notifications n join child_doses d on d.dose_id = n.dose_id
where d.child_id = v_child and n.kind = 'OVERDUE' and n.status = 'SENT';
ok('T10', 'an overdue message was sent to the parent for each overdue dose', v_count = 6);

security_pkg.login('parent1', 'Pass2026');
ok('T11', 'the parent now sees 12 messages, 6 reminders and 6 overdue', visible = 12);

-- the job runs again the same day, nothing is created twice
reminder_pkg.run_daily(trunc(sysdate) + 18);
select count(*) into v_count from alerts a join child_doses d on d.dose_id = a.dose_id where d.child_id = v_child;
ok('T12', 'the alerts are not created twice', v_count = 6);
select count(*) into v_count from notifications n join child_doses d on d.dose_id = n.dose_id where d.child_id = v_child;
ok('T13', 'the messages are not created twice, 20 reminders and 6 overdue', v_count = 26);

rollback;
security_pkg.logout;
end;
/

-- check: nothing is left after the rollback
select (select count(*) from children) as children, (select count(*) from notifications) as notifications, (select count(*) from alerts) as alerts from dual;

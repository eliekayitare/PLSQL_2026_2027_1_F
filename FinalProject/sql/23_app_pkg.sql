-- phase 16: the easy way to use the system, one procedure for each user action, run as vaxgap
-- the results are printed with dbms_output, a broken rule prints a clear error line
-- every procedure checks the role in the packages it calls, so it is also safe when called from anywhere

create or replace package vax_app as
-- everybody
procedure login (p_username varchar2, p_password varchar2);
procedure logout;
-- nurse
procedure register_child (p_name varchar2, p_birth_date date, p_sex varchar2, p_parent_username varchar2);
procedure due_doses (p_days number default 7);
procedure give_dose (p_dose_id number, p_date date default trunc(sysdate));
-- parent
procedure my_children;
procedure my_messages;
-- nurse, officer, admin
procedure coverage_report (p_country varchar2);
-- officer, admin
procedure lowest_coverage (p_year number default 2025, p_top number default 10);
procedure show_alerts (p_top number default 20);
procedure show_predictions (p_top number default 10);
-- admin
procedure set_threshold (p_code varchar2, p_value number);
procedure new_user (p_username varchar2, p_full_name varchar2, p_password varchar2, p_role varchar2, p_centre_id number default null);
procedure set_user_active (p_username varchar2, p_active char);
procedure show_history (p_top number default 20);
end vax_app;
/

create or replace package body vax_app as

c_err_bad_value constant number := -20416;

-- a clear error line instead of a stack of text
procedure fail (p_code number, p_text varchar2) is
begin
dbms_output.put_line('ERROR: ' || regexp_replace(p_text, '^ORA-[0-9]+: ', '') || ' (code ' || p_code || ')');
end fail;

procedure title (p_text varchar2) is
begin
dbms_output.put_line(chr(10) || '=== ' || p_text || ' ===');
end title;

function pad (p_text varchar2, p_width number) return varchar2 is
begin
return rpad(substr(nvl(p_text, ' '), 1, p_width), p_width);
end pad;

procedure login (p_username varchar2, p_password varchar2) is
begin
security_pkg.login(p_username, p_password);
title('LOGIN');
dbms_output.put_line('Welcome ' || security_pkg.current_username || ', your role is ' || security_pkg.current_role);
exception when others then
fail(sqlcode, sqlerrm);
end login;

procedure logout is
begin
security_pkg.logout;
dbms_output.put_line('You are logged out.');
end logout;

procedure register_child (p_name varchar2, p_birth_date date, p_sex varchar2, p_parent_username varchar2) is
v_id number;
v_doses number;
begin
v_id := child_pkg.register_child(p_name, p_birth_date, p_sex, p_parent_username);
select count(*) into v_doses from child_doses where child_id = v_id;
title('CHILD REGISTERED');
dbms_output.put_line('Child number ' || v_id || ': ' || p_name || ', born ' || to_char(p_birth_date, 'yyyy-mm-dd'));
dbms_output.put_line(v_doses || ' doses were planned automatically for the vaccination calendar.');
exception when others then
fail(sqlcode, sqlerrm);
end register_child;

procedure due_doses (p_days number default 7) is
v_centre number;
v_count number := 0;
begin
security_pkg.require_role('NURSE');
select centre_id into v_centre from app_users where user_id = security_pkg.current_user_id;
title('DOSES OVERDUE OR DUE IN THE NEXT ' || p_days || ' DAYS AT YOUR CENTRE');
dbms_output.put_line(pad('DOSE', 6) || pad('CHILD', 24) || pad('VACCINE', 9) || pad('NO', 4) || pad('DUE DATE', 12) || 'STATUS');
dbms_output.put_line(rpad('-', 66, '-'));
for r in (select d.dose_id, c.full_name, v.code, s.dose_number, d.due_date, d.status
from child_doses d
join children c on c.child_id = d.child_id
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where c.centre_id = v_centre and c.status = 'ACTIVE'
and d.status in ('PENDING', 'OVERDUE') and d.due_date <= trunc(sysdate) + p_days
order by d.due_date, c.full_name, v.code) loop
dbms_output.put_line(pad(r.dose_id, 6) || pad(r.full_name, 24) || pad(r.code, 9) || pad(r.dose_number, 4) || pad(to_char(r.due_date, 'yyyy-mm-dd'), 12) || r.status);
v_count := v_count + 1;
end loop;
dbms_output.put_line(v_count || ' doses found.');
exception when others then
fail(sqlcode, sqlerrm);
end due_doses;

procedure give_dose (p_dose_id number, p_date date default trunc(sysdate)) is
begin
child_pkg.record_dose(p_dose_id, p_date);
title('DOSE GIVEN');
dbms_output.put_line('Dose ' || p_dose_id || ' is recorded as given on ' || to_char(p_date, 'yyyy-mm-dd'));
exception when others then
fail(sqlcode, sqlerrm);
end give_dose;

procedure my_children is
v_user number;
v_count number := 0;
begin
security_pkg.require_role('PARENT');
v_user := security_pkg.current_user_id;
title('YOUR CHILDREN');
dbms_output.put_line(pad('CHILD', 24) || pad('BORN', 12) || pad('GIVEN', 7) || pad('WAITING', 9) || 'OVERDUE');
dbms_output.put_line(rpad('-', 62, '-'));
for r in (select c.full_name, c.birth_date,
sum(case when d.status = 'GIVEN' then 1 else 0 end) as given,
sum(case when d.status = 'PENDING' then 1 else 0 end) as waiting,
sum(case when d.status = 'OVERDUE' then 1 else 0 end) as overdue
from guardians g
join child_guardians cg on cg.guardian_id = g.guardian_id
join children c on c.child_id = cg.child_id
join child_doses d on d.child_id = c.child_id
where g.user_id = v_user
group by c.child_id, c.full_name, c.birth_date order by c.full_name) loop
dbms_output.put_line(pad(r.full_name, 24) || pad(to_char(r.birth_date, 'yyyy-mm-dd'), 12) || pad(r.given, 7) || pad(r.waiting, 9) || r.overdue);
v_count := v_count + 1;
end loop;
if v_count = 0 then
dbms_output.put_line('You have no child registered.');
end if;
exception when others then
fail(sqlcode, sqlerrm);
end my_children;

procedure my_messages is
v_cursor sys_refcursor;
v_id number;
v_child varchar2(100);
v_kind varchar2(10);
v_msg varchar2(400);
v_send date;
v_count number := 0;
begin
v_cursor := reminder_pkg.my_notifications;
title('YOUR MESSAGES');
loop
fetch v_cursor into v_id, v_child, v_kind, v_msg, v_send;
exit when v_cursor%notfound;
dbms_output.put_line(to_char(v_send, 'yyyy-mm-dd') || '  [' || v_kind || ']  ' || v_msg);
v_count := v_count + 1;
end loop;
close v_cursor;
if v_count = 0 then
dbms_output.put_line('You have no message.');
end if;
exception when others then
fail(sqlcode, sqlerrm);
end my_messages;

procedure coverage_report (p_country varchar2) is
v_count number := 0;
begin
security_pkg.require_role('NURSE,OFFICER,ADMIN');
title('DTP3 COVERAGE OF ' || upper(p_country) || ', LAST 10 YEARS');
for r in (select year, coverage_pct from v_coverage_history
where vaccine = 'DTP3' and upper(country) = upper(p_country)
order by year desc fetch first 10 rows only) loop
dbms_output.put_line(r.year || '   ' || lpad(r.coverage_pct, 5) || ' %   ' || rpad('#', round(r.coverage_pct / 5), '#'));
v_count := v_count + 1;
end loop;
if v_count = 0 then
dbms_output.put_line('No data for this country.');
end if;
exception when others then
fail(sqlcode, sqlerrm);
end coverage_report;

procedure lowest_coverage (p_year number default 2025, p_top number default 10) is
type t_names is table of varchar2(100);
type t_pct is table of number;
v_names t_names;
v_pct t_pct;
begin
security_pkg.require_role('OFFICER,ADMIN');
if p_top is null or p_top < 1 or p_top > 50 then
raise_application_error(c_err_bad_value, 'the number of countries must be between 1 and 50');
end if;
-- the lowest countries are read in one step
select country, coverage_pct bulk collect into v_names, v_pct
from v_coverage_history where vaccine = 'DTP3' and year = p_year
order by coverage_pct, country fetch first p_top rows only;
title('THE ' || p_top || ' LOWEST DTP3 COVERAGES IN ' || p_year);
for i in 1 .. v_names.count loop
dbms_output.put_line(lpad(i, 2) || '. ' || pad(v_names(i), 32) || lpad(v_pct(i), 5) || ' %');
end loop;
if v_names.count = 0 then
dbms_output.put_line('No data for this year.');
end if;
exception when others then
fail(sqlcode, sqlerrm);
end lowest_coverage;

procedure show_alerts (p_top number default 20) is
v_count number := 0;
begin
security_pkg.require_role('OFFICER,ADMIN');
title('THE LATEST OPEN ALERTS');
for r in (select alert_id, alert_type, message from alerts where status = 'OPEN'
order by created_at desc, alert_id desc fetch first p_top rows only) loop
dbms_output.put_line(pad(r.alert_id, 6) || pad(r.alert_type, 15) || r.message);
v_count := v_count + 1;
end loop;
if v_count = 0 then
dbms_output.put_line('No open alert.');
end if;
exception when others then
fail(sqlcode, sqlerrm);
end show_alerts;

procedure show_predictions (p_top number default 10) is
v_count number := 0;
begin
security_pkg.require_role('OFFICER,ADMIN');
title('THE LOWEST PREDICTED COVERAGES (BEST METHOD)');
for r in (select country, vaccine, target_year, method, predicted_pct from v_predictions
order by predicted_pct, country fetch first p_top rows only) loop
dbms_output.put_line(pad(r.country, 30) || pad(r.vaccine, 7) || pad(r.target_year, 6) || pad(r.method, 11) || lpad(r.predicted_pct, 6) || ' %');
v_count := v_count + 1;
end loop;
if v_count = 0 then
dbms_output.put_line('No prediction yet.');
end if;
exception when others then
fail(sqlcode, sqlerrm);
end show_predictions;

procedure set_threshold (p_code varchar2, p_value number) is
begin
admin_pkg.set_threshold(p_code, p_value);
title('THRESHOLD CHANGED');
dbms_output.put_line(upper(p_code) || ' is now ' || p_value);
exception when others then
fail(sqlcode, sqlerrm);
end set_threshold;

procedure new_user (p_username varchar2, p_full_name varchar2, p_password varchar2, p_role varchar2, p_centre_id number default null) is
v_id number;
begin
v_id := admin_pkg.create_user(p_username, p_full_name, p_password, p_role, p_centre_id);
title('ACCOUNT CREATED');
dbms_output.put_line('Account ' || p_username || ' with role ' || p_role || ' has the number ' || v_id);
exception when others then
fail(sqlcode, sqlerrm);
end new_user;

procedure set_user_active (p_username varchar2, p_active char) is
begin
admin_pkg.set_user_active(p_username, p_active);
title('ACCOUNT CHANGED');
dbms_output.put_line('Account ' || p_username || ' is now ' || case p_active when 'Y' then 'active' else 'inactive' end);
exception when others then
fail(sqlcode, sqlerrm);
end set_user_active;

procedure show_history (p_top number default 20) is
v_count number := 0;
begin
security_pkg.require_role('ADMIN');
title('THE LATEST CHANGES IN THE HISTORY');
dbms_output.put_line(pad('WHEN', 17) || pad('WHO', 10) || pad('TABLE', 13) || pad('RECORD', 16) || 'CHANGE');
dbms_output.put_line(rpad('-', 80, '-'));
for r in (select changed_at, changed_by, table_name, record_id, old_value, new_value from audit_log
order by log_id desc fetch first p_top rows only) loop
dbms_output.put_line(pad(to_char(r.changed_at, 'yyyy-mm-dd hh24:mi'), 17) || pad(r.changed_by, 10) || pad(r.table_name, 13) || pad(r.record_id, 16) || r.old_value || ' -> ' || r.new_value);
v_count := v_count + 1;
end loop;
if v_count = 0 then
dbms_output.put_line('The history is empty.');
end if;
exception when others then
fail(sqlcode, sqlerrm);
end show_history;

end vax_app;
/
show errors

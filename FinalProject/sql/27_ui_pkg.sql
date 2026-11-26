-- phase 18: what the screens of the web page read, run as vaxgap
-- every function checks the role first and returns only what that role may see

create or replace package ui_pkg as
-- parent
function my_children return sys_refcursor;
function my_doses return sys_refcursor;
-- nurse
function parent_list return sys_refcursor;
function due_doses (p_days number default 7) return sys_refcursor;
-- nurse, officer, admin
function country_list return sys_refcursor;
function coverage_series (p_country varchar2) return sys_refcursor;
-- officer, admin
function lowest_coverage (p_year number default 2025, p_top number default 10) return sys_refcursor;
function alert_list (p_top number default 50) return sys_refcursor;
function prediction_list (p_top number default 20) return sys_refcursor;
-- officer, admin
function threshold_list return sys_refcursor;
-- admin
function user_list return sys_refcursor;
function centre_list return sys_refcursor;
function history_list (p_top number default 50) return sys_refcursor;
end ui_pkg;
/

create or replace package body ui_pkg as

c_err_bad_value constant number := -20418;

function my_children return sys_refcursor is
v_cursor sys_refcursor;
v_user number;
begin
security_pkg.require_role('PARENT');
v_user := security_pkg.current_user_id;
-- only the children of this parent
open v_cursor for
select c.full_name as child, c.birth_date,
sum(case when d.status = 'GIVEN' then 1 else 0 end) as given,
sum(case when d.status = 'PENDING' then 1 else 0 end) as waiting,
sum(case when d.status = 'OVERDUE' then 1 else 0 end) as overdue
from guardians g
join child_guardians cg on cg.guardian_id = g.guardian_id
join children c on c.child_id = cg.child_id
join child_doses d on d.child_id = c.child_id
where g.user_id = v_user
group by c.child_id, c.full_name, c.birth_date
order by c.full_name;
return v_cursor;
end my_children;

function my_doses return sys_refcursor is
v_cursor sys_refcursor;
v_user number;
begin
security_pkg.require_role('PARENT');
v_user := security_pkg.current_user_id;
open v_cursor for
select c.full_name as child, v.code as vaccine, s.dose_number, d.due_date, d.status, d.given_date
from guardians g
join child_guardians cg on cg.guardian_id = g.guardian_id
join children c on c.child_id = cg.child_id
join child_doses d on d.child_id = c.child_id
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where g.user_id = v_user
order by c.full_name, d.due_date, v.code;
return v_cursor;
end my_doses;

function parent_list return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('NURSE');
open v_cursor for
select username, full_name from app_users where role = 'PARENT' and is_active = 'Y' order by full_name;
return v_cursor;
end parent_list;

function due_doses (p_days number default 7) return sys_refcursor is
v_cursor sys_refcursor;
v_centre number;
begin
security_pkg.require_role('NURSE');
if p_days is null or p_days < 0 or p_days > 365 then
raise_application_error(c_err_bad_value, 'the number of days must be between 0 and 365');
end if;
select centre_id into v_centre from app_users where user_id = security_pkg.current_user_id;
-- only the children of the centre of this nurse
open v_cursor for
select d.dose_id, c.full_name as child, v.code as vaccine, s.dose_number, d.due_date, d.status
from child_doses d
join children c on c.child_id = d.child_id
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where c.centre_id = v_centre and c.status = 'ACTIVE'
and d.status in ('PENDING', 'OVERDUE') and d.due_date <= trunc(sysdate) + p_days
order by d.due_date, c.full_name, v.code;
return v_cursor;
end due_doses;

function country_list return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('NURSE,OFFICER,ADMIN');
open v_cursor for select name from countries order by name;
return v_cursor;
end country_list;

function coverage_series (p_country varchar2) return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('NURSE,OFFICER,ADMIN');
open v_cursor for
select year, coverage_pct from v_coverage_history
where vaccine = 'DTP3' and upper(country) = upper(p_country) order by year;
return v_cursor;
end coverage_series;

function lowest_coverage (p_year number default 2025, p_top number default 10) return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('OFFICER,ADMIN');
if p_top is null or p_top < 1 or p_top > 200 then
raise_application_error(c_err_bad_value, 'the number of countries must be between 1 and 200');
end if;
open v_cursor for
select country, coverage_pct from v_coverage_history
where vaccine = 'DTP3' and year = p_year order by coverage_pct, country fetch first p_top rows only;
return v_cursor;
end lowest_coverage;

function alert_list (p_top number default 50) return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('OFFICER,ADMIN');
-- the alerts that name a child are not in this view
open v_cursor for
select alert_id, alert_type, message, created_at from v_open_alerts
order by created_at desc, alert_id desc fetch first p_top rows only;
return v_cursor;
end alert_list;

function prediction_list (p_top number default 20) return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('OFFICER,ADMIN');
open v_cursor for
select country, vaccine, target_year, method, predicted_pct from v_predictions
order by predicted_pct, country fetch first p_top rows only;
return v_cursor;
end prediction_list;

function threshold_list return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('OFFICER,ADMIN');
open v_cursor for
select code, value, description, updated_at from thresholds order by code;
return v_cursor;
end threshold_list;

function user_list return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('ADMIN');
open v_cursor for
select u.username, u.full_name, u.role, u.is_active, h.name as centre
from app_users u left join health_centres h on h.centre_id = u.centre_id
order by u.role, u.username;
return v_cursor;
end user_list;

function centre_list return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('ADMIN');
open v_cursor for select centre_id, name from health_centres order by name;
return v_cursor;
end centre_list;

function history_list (p_top number default 50) return sys_refcursor is
v_cursor sys_refcursor;
begin
security_pkg.require_role('ADMIN');
open v_cursor for
select changed_at, changed_by, table_name, record_id, old_value, new_value from audit_log
order by log_id desc fetch first p_top rows only;
return v_cursor;
end history_list;

end ui_pkg;
/
show errors

-- check: the package is valid
select object_name, object_type, status from user_objects where object_name = 'UI_PKG';

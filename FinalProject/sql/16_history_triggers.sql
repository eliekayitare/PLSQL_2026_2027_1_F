-- phase 10: history and more automatic actions, run as vaxgap

-- one place that writes the history: who, what and when
create or replace package audit_pkg as
procedure log_change (p_table varchar2, p_record varchar2, p_action varchar2, p_old varchar2, p_new varchar2);
end audit_pkg;
/

create or replace package body audit_pkg as
procedure log_change (p_table varchar2, p_record varchar2, p_action varchar2, p_old varchar2, p_new varchar2) is
begin
-- the person who is logged in, or SYSTEM when the daily job does the change
insert into audit_log (table_name, record_id, action, old_value, new_value, changed_by)
values (p_table, p_record, p_action, p_old, p_new, nvl(security_pkg.current_username, 'SYSTEM'));
end log_change;
end audit_pkg;
/
show errors

-- history 1: every change of the status of a dose
create or replace trigger trg_doses_audit
after update of status on child_doses
for each row
when (old.status <> new.status)
begin
audit_pkg.log_change('CHILD_DOSES', :old.dose_id, 'UPDATE', 'status=' || :old.status, 'status=' || :new.status);
end;
/
show errors

-- history 2: every change of a threshold
create or replace trigger trg_thresholds_audit
after insert or update or delete on thresholds
for each row
begin
if inserting then
audit_pkg.log_change('THRESHOLDS', :new.code, 'INSERT', null, 'value=' || :new.value);
elsif updating then
audit_pkg.log_change('THRESHOLDS', :old.code, 'UPDATE', 'value=' || :old.value, 'value=' || :new.value);
else
audit_pkg.log_change('THRESHOLDS', :old.code, 'DELETE', 'value=' || :old.value, null);
end if;
end;
/
show errors

-- history 3: every new account and every change of role or active flag (the password is never written)
create or replace trigger trg_users_audit
after insert or update or delete on app_users
for each row
begin
if inserting then
audit_pkg.log_change('APP_USERS', :new.username, 'INSERT', null, 'role=' || :new.role || ', active=' || :new.is_active);
elsif updating and (:old.role <> :new.role or :old.is_active <> :new.is_active) then
audit_pkg.log_change('APP_USERS', :old.username, 'UPDATE', 'role=' || :old.role || ', active=' || :old.is_active, 'role=' || :new.role || ', active=' || :new.is_active);
elsif deleting then
audit_pkg.log_change('APP_USERS', :old.username, 'DELETE', 'role=' || :old.role || ', active=' || :old.is_active, null);
end if;
end;
/
show errors

-- automatic action 4: a threshold always gets who changed it and when
create or replace trigger trg_thresholds_stamp
before insert or update on thresholds
for each row
begin
:new.updated_at := systimestamp;
:new.updated_by := security_pkg.current_user_id;
end;
/
show errors

-- automatic action 5: a coverage value under the target creates an alert
create or replace trigger trg_coverage_low_alert
after insert on coverage
for each row
declare
v_target number;
v_country varchar2(100);
v_vaccine varchar2(20);
begin
select value into v_target from thresholds where code = 'TARGET_COVERAGE';
if :new.coverage_pct < v_target then
select min(c.name) into v_country from countries c where c.country_id = :new.country_id;
select min(v.code) into v_vaccine from vaccines v where v.vaccine_id = :new.vaccine_id;
insert into alerts (alert_type, country_id, vaccine_id, message)
values ('LOW_COVERAGE', :new.country_id, :new.vaccine_id,
'low coverage: ' || v_vaccine || ' in ' || v_country || ' was ' || :new.coverage_pct || '% in ' || :new.year || ', target is ' || v_target || '%');
end if;
end;
/
show errors

-- check: the triggers of the project
select trigger_name, status from user_triggers order by trigger_name;

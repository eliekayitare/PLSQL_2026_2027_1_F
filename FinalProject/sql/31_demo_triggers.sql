-- demo of the 8 triggers: run each part one at a time, explain it, everything is rolled back at the end
set serveroutput on
-- narrow columns so the results fit on the screen in the video
column table_name format a14
column record_id format a16
column action format a8
column old_value format a22
column new_value format a26
column changed_by format a10
column changed_at format a24
column message format a70
column alert_type format a14

-- part 0: log in as the nurse (the session remembers who is logged in)
begin
security_pkg.login('nurse1', 'Pass2026');
end;
/

-- trigger 1 (trg_children_create_doses): registering a child creates all 20 doses with their due dates
declare
v_child number;
begin
v_child := child_pkg.register_child('Demo Baby', trunc(sysdate) - 100, 'F', 'parent1');
dbms_output.put_line('child id ' || v_child);
end;
/
select count(*) as doses_created from child_doses where child_id = (select max(child_id) from children);

-- trigger 2 (trg_children_birth): a birth date in the future is refused
begin
insert into children (full_name, birth_date, sex, centre_id)
select 'Future Baby', trunc(sysdate) + 10, 'F', centre_id from app_users where username = 'nurse1';
exception when others then
dbms_output.put_line('REFUSED: ' || sqlerrm);
end;
/

-- trigger 3 (trg_doses_given_rules): a dose given in the future, before birth, or too early is refused
declare
v_dose number;
begin
select d.dose_id into v_dose from child_doses d join vaccine_schedule s on s.schedule_id = d.schedule_id join vaccines v on v.vaccine_id = s.vaccine_id
where d.child_id = (select max(child_id) from children) and v.code = 'DTP3' and s.dose_number = 1;
begin child_pkg.record_dose(v_dose, trunc(sysdate) + 5); exception when others then dbms_output.put_line('FUTURE REFUSED: ' || sqlerrm); end;
begin child_pkg.record_dose(v_dose, trunc(sysdate) - 200); exception when others then dbms_output.put_line('BEFORE BIRTH REFUSED: ' || sqlerrm); end;
begin child_pkg.record_dose(v_dose, trunc(sysdate) - 99); exception when others then dbms_output.put_line('TOO EARLY REFUSED: ' || sqlerrm); end;
end;
/

-- trigger 4 (trg_doses_audit): a valid dose is accepted and the status change is written to the history
declare
v_dose number;
begin
select d.dose_id into v_dose from child_doses d join vaccine_schedule s on s.schedule_id = d.schedule_id join vaccines v on v.vaccine_id = s.vaccine_id
where d.child_id = (select max(child_id) from children) and v.code = 'DTP3' and s.dose_number = 1;
child_pkg.record_dose(v_dose, trunc(sysdate) - 30);
dbms_output.put_line('dose recorded');
end;
/
select table_name, action, old_value, new_value, changed_by, changed_at from audit_log order by log_id;

-- triggers 5 and 6 (trg_thresholds_audit and trg_thresholds_stamp): the admin changes a threshold, history keeps who and when
begin
security_pkg.login('admin1', 'Pass2026');
admin_pkg.set_threshold('TARGET_COVERAGE', 90);
end;
/
select code, value, updated_by, updated_at from thresholds order by code;
select table_name, record_id, old_value, new_value, changed_by, changed_at from audit_log where table_name = 'THRESHOLDS';

-- trigger 7 (trg_users_audit): a new account is written to the history
declare
v_id number;
begin
v_id := admin_pkg.create_user('demo_parent', 'Demo Parent', 'Pass2026', 'PARENT');
end;
/
select table_name, record_id, action, new_value, changed_by from audit_log where table_name = 'APP_USERS';

-- trigger 8 (trg_coverage_low_alert): a coverage under the target creates an alert by itself
insert into coverage (country_id, vaccine_id, year, coverage_pct)
select c.country_id, v.vaccine_id, 2098, 50 from countries c, vaccines v where c.iso3 = 'RWA' and v.code = 'DTP3';
select alert_type, message from alerts where message like '%2098%';

-- the whole history of this demo
select log_id, table_name, record_id, action, old_value, new_value, changed_by, changed_at from audit_log order by log_id;

-- end: undo everything
begin
security_pkg.logout;
end;
/
rollback;
select count(*) as children_left from children;

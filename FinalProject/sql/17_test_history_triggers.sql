-- phase 10: test of the history and the triggers, run as vaxgap, everything is rolled back at the end
set serveroutput on

declare
v_child number;
v_dose number;
v_count number;
v_country number;
v_vaccine number;
v_admin number;
procedure ok (p_test varchar2, p_text varchar2, p_good boolean) is
begin
if p_good then
dbms_output.put_line(p_test || ' PASS ' || p_text);
else
dbms_output.put_line(p_test || ' FAIL ' || p_text);
end if;
end ok;
begin
-- a dose given by the nurse goes to the history
security_pkg.login('nurse1', 'Pass2026');
v_child := child_pkg.register_child('History Baby', trunc(sysdate) - 100, 'M', 'parent1');
select d.dose_id into v_dose from child_doses d
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where d.child_id = v_child and v.code = 'DTP3' and s.dose_number = 1;
child_pkg.record_dose(v_dose);
select count(*) into v_count from audit_log
where table_name = 'CHILD_DOSES' and record_id = to_char(v_dose) and old_value = 'status=PENDING' and new_value = 'status=GIVEN';
ok('T1', 'a given dose is written in the history', v_count = 1);
select count(*) into v_count from audit_log where record_id = to_char(v_dose) and changed_by = 'nurse1';
ok('T2', 'the history keeps who did it', v_count = 1);

-- a low coverage creates an alert, a good one does not
select min(country_id) into v_country from countries;
select min(vaccine_id) into v_vaccine from vaccines;
insert into coverage (country_id, vaccine_id, year, coverage_pct) values (v_country, v_vaccine, 2099, 80);
select count(*) into v_count from alerts where alert_type = 'LOW_COVERAGE' and country_id = v_country and vaccine_id = v_vaccine;
ok('T3', 'coverage 80 under the target creates an alert', v_count = 1);
insert into coverage (country_id, vaccine_id, year, coverage_pct) values (v_country, v_vaccine, 2098, 97);
select count(*) into v_count from alerts where alert_type = 'LOW_COVERAGE' and country_id = v_country and vaccine_id = v_vaccine;
ok('T4', 'coverage 97 above the target creates no alert', v_count = 1);

-- a change of a threshold goes to the history and is stamped
security_pkg.login('admin1', 'Pass2026');
select user_id into v_admin from app_users where username = 'admin1';
update thresholds set value = 90 where code = 'BIG_DROP';
select count(*) into v_count from audit_log
where table_name = 'THRESHOLDS' and record_id = 'BIG_DROP' and old_value = 'value=5' and new_value = 'value=90' and changed_by = 'admin1';
ok('T5', 'a threshold change is written in the history with the old and new value', v_count = 1);
select count(*) into v_count from thresholds where code = 'BIG_DROP' and updated_by = v_admin;
ok('T6', 'the threshold is stamped with the admin who changed it', v_count = 1);

-- a change of an account goes to the history
update app_users set is_active = 'N' where username = 'parent2';
select count(*) into v_count from audit_log
where table_name = 'APP_USERS' and record_id = 'parent2' and new_value = 'role=PARENT, active=N';
ok('T7', 'a deactivated account is written in the history', v_count = 1);
update app_users set full_name = full_name where username = 'parent1';
select count(*) into v_count from audit_log where table_name = 'APP_USERS' and record_id = 'parent1';
ok('T8', 'a change that is not a role or active change is not written', v_count = 0);

rollback;
security_pkg.logout;
end;
/

-- check: nothing is left after the rollback, the threshold is back to 5
select (select count(*) from children) as children, (select count(*) from alerts) as alerts,
(select count(*) from audit_log) as history, (select value from thresholds where code = 'BIG_DROP') as big_drop from dual;

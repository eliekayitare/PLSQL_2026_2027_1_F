-- phase 11: test of the admin actions, run as vaxgap, everything is rolled back at the end
set serveroutput on

declare
v_id number;
v_count number;
v_centre number;
-- the action must stop with the expected error code
procedure report (p_test varchar2, p_text varchar2, p_expected number, p_code number) is
begin
if p_code = p_expected then
dbms_output.put_line(p_test || ' PASS ' || p_text);
else
dbms_output.put_line(p_test || ' FAIL ' || p_text || ' (code ' || p_code || ')');
end if;
end report;
procedure ok (p_test varchar2, p_text varchar2, p_good boolean) is
begin
if p_good then
dbms_output.put_line(p_test || ' PASS ' || p_text);
else
dbms_output.put_line(p_test || ' FAIL ' || p_text);
end if;
end ok;
begin
select min(centre_id) into v_centre from health_centres;

-- a nurse cannot use the admin actions
security_pkg.login('nurse1', 'Pass2026');
begin
admin_pkg.set_threshold('TARGET_COVERAGE', 90);
report('T1', 'a nurse cannot change a threshold', -20304, 0);
exception when others then
report('T1', 'a nurse cannot change a threshold', -20304, sqlcode);
end;
begin
v_id := admin_pkg.create_user('hacker1', 'Hacker', 'Password1', 'ADMIN');
report('T2', 'a nurse cannot create an account', -20304, 0);
exception when others then
report('T2', 'a nurse cannot create an account', -20304, sqlcode);
end;

-- the admin can
security_pkg.login('admin1', 'Pass2026');
admin_pkg.set_threshold('TARGET_COVERAGE', 90);
select count(*) into v_count from thresholds where code = 'TARGET_COVERAGE' and value = 90;
ok('T3', 'the admin changes a threshold', v_count = 1);
select count(*) into v_count from audit_log where table_name = 'THRESHOLDS' and record_id = 'TARGET_COVERAGE' and changed_by = 'admin1';
ok('T4', 'the change is in the history', v_count = 1);

begin
admin_pkg.set_threshold('TARGET_COVERAGE', 150);
report('T5', 'a target coverage over 100 is refused', -20412, 0);
exception when others then
report('T5', 'a target coverage over 100 is refused', -20412, sqlcode);
end;
begin
admin_pkg.set_threshold('NOT_A_CODE', 5);
report('T6', 'an unknown threshold is refused', -20411, 0);
exception when others then
report('T6', 'an unknown threshold is refused', -20411, sqlcode);
end;

-- accounts
v_id := admin_pkg.create_user('nurse9', 'Nurse Nine', 'Password9', 'NURSE', v_centre);
ok('T7', 'the admin creates a nurse', v_id is not null);
v_id := admin_pkg.create_user('parent9', 'Parent Nine', 'Password9', 'PARENT');
select count(*) into v_count from guardians where user_id = v_id;
ok('T8', 'a new parent gets a guardian record', v_count = 1);
begin
v_id := admin_pkg.create_user('nurse8', 'Nurse Eight', 'Password8', 'NURSE');
report('T9', 'a nurse without a centre is refused', -20413, 0);
exception when others then
report('T9', 'a nurse without a centre is refused', -20413, sqlcode);
end;
begin
v_id := admin_pkg.create_user('nurse9', 'Again', 'Password9', 'OFFICER');
report('T10', 'a used username is refused', -20413, 0);
exception when others then
report('T10', 'a used username is refused', -20413, sqlcode);
end;
begin
v_id := admin_pkg.create_user('short1', 'Short', '123', 'OFFICER');
report('T11', 'a short password is refused', -20413, 0);
exception when others then
report('T11', 'a short password is refused', -20413, sqlcode);
end;

-- the new account can log in, then the admin deactivates it and it cannot
security_pkg.login('nurse9', 'Password9');
ok('T12', 'the new account can log in', security_pkg.current_role = 'NURSE');
security_pkg.login('admin1', 'Pass2026');
admin_pkg.set_user_active('nurse9', 'N');
begin
security_pkg.login('nurse9', 'Password9');
report('T13', 'a deactivated account cannot log in', -20303, 0);
exception when others then
report('T13', 'a deactivated account cannot log in', -20303, sqlcode);
end;
security_pkg.login('admin1', 'Pass2026');
begin
admin_pkg.set_user_active('admin1', 'N');
report('T14', 'the admin cannot deactivate the own account', -20414, 0);
exception when others then
report('T14', 'the admin cannot deactivate the own account', -20414, sqlcode);
end;

rollback;
security_pkg.logout;
end;
/

-- check: nothing is left, the target is back to 95
select (select count(*) from app_users) as users, (select count(*) from guardians) as guardians,
(select count(*) from audit_log) as history, (select value from thresholds where code = 'TARGET_COVERAGE') as target from dual;

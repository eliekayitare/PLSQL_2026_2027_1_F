-- phase 6: test of the security package, run as vaxgap
set serveroutput on

declare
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
begin
-- T1 a nurse logs in
security_pkg.login('nurse1', 'Pass2026');
ok('T1', 'nurse1 logs in as NURSE', security_pkg.current_role = 'NURSE');

-- T2 the nurse does a nurse action
begin
security_pkg.require_role('NURSE,ADMIN');
ok('T2', 'a nurse can do a nurse action', true);
exception when others then
ok('T2', 'a nurse can do a nurse action', false);
end;

-- T3 the nurse tries an admin action
begin
security_pkg.require_role('ADMIN');
report('T3', 'a nurse cannot do an admin action', -20304, 0);
exception when others then
report('T3', 'a nurse cannot do an admin action', -20304, sqlcode);
end;

-- T4 wrong password
begin
security_pkg.login('nurse1', 'wrong');
report('T4', 'a wrong password is refused', -20302, 0);
exception when others then
report('T4', 'a wrong password is refused', -20302, sqlcode);
end;

-- T5 unknown user, the same error as a wrong password
begin
security_pkg.login('nobody', 'Pass2026');
report('T5', 'an unknown user is refused', -20302, 0);
exception when others then
report('T5', 'an unknown user is refused', -20302, sqlcode);
end;

-- T6 inactive account with the right password
begin
security_pkg.login('nurse_old', 'Pass2026');
report('T6', 'an inactive account cannot log in', -20303, 0);
exception when others then
report('T6', 'an inactive account cannot log in', -20303, sqlcode);
end;

-- T7 nobody is logged in
security_pkg.logout;
begin
security_pkg.require_role('NURSE');
report('T7', 'nobody logged in is refused', -20301, 0);
exception when others then
report('T7', 'nobody logged in is refused', -20301, sqlcode);
end;

-- T8 the admin logs in and does an admin action
security_pkg.login('admin1', 'Pass2026');
begin
security_pkg.require_role('ADMIN');
ok('T8', 'the admin can do an admin action', true);
exception when others then
ok('T8', 'the admin can do an admin action', false);
end;

-- T9 an account deactivated during the session is refused at once
security_pkg.login('nurse1', 'Pass2026');
update app_users set is_active = 'N' where username = 'nurse1';
begin
security_pkg.require_role('NURSE');
report('T9', 'a deactivated account is refused at once', -20303, 0);
exception when others then
report('T9', 'a deactivated account is refused at once', -20303, sqlcode);
end;
rollback;
security_pkg.logout;
end;
/

-- check: nurse1 is active again after the rollback, expected Y
select username, role, is_active from app_users where username = 'nurse1';

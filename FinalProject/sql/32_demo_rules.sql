-- demo of the permissions and business rules: run each part one at a time, everything is rolled back at the end
set serveroutput on

-- part 1: nobody is logged in, so any action is refused (error 20301)
begin
security_pkg.logout;
child_pkg.record_dose(1);
exception when others then
dbms_output.put_line('REFUSED: ' || sqlerrm);
end;
/

-- part 2: a wrong password, an unknown user, and a deactivated account cannot log in (20302 and 20303)
begin security_pkg.login('nurse1', 'wrongpass'); exception when others then dbms_output.put_line('WRONG PASSWORD: ' || sqlerrm); end;
/
begin security_pkg.login('nobody', 'Pass2026'); exception when others then dbms_output.put_line('UNKNOWN USER: ' || sqlerrm); end;
/
begin security_pkg.login('nurse_old', 'Pass2026'); exception when others then dbms_output.put_line('INACTIVE ACCOUNT: ' || sqlerrm); end;
/

-- part 3: the right password works, but the role limits what you can do (20304)
begin
security_pkg.login('nurse1', 'Pass2026');
dbms_output.put_line('logged in as ' || security_pkg.current_username || ' with role ' || security_pkg.current_role);
admin_pkg.set_threshold('TARGET_COVERAGE', 80);
exception when others then
dbms_output.put_line('A NURSE CANNOT CHANGE A THRESHOLD: ' || sqlerrm);
end;
/
begin
security_pkg.login('parent1', 'Pass2026');
dbms_output.put_line('logged in as ' || security_pkg.current_username || ' with role ' || security_pkg.current_role);
declare v number; begin v := child_pkg.register_child('Not Allowed', trunc(sysdate) - 10, 'F', 'parent1'); end;
exception when others then
dbms_output.put_line('A PARENT CANNOT REGISTER A CHILD: ' || sqlerrm);
end;
/

-- part 4: business rules of the vaccination, one after the other on a new child
declare
v_child number;
v_d1 number;
v_d2 number;
function get_dose (p_child number, p_number number) return number is
v number;
begin
select d.dose_id into v from child_doses d join vaccine_schedule s on s.schedule_id = d.schedule_id join vaccines vc on vc.vaccine_id = s.vaccine_id
where d.child_id = p_child and vc.code = 'DTP3' and s.dose_number = p_number;
return v;
end get_dose;
begin
security_pkg.login('nurse1', 'Pass2026');
v_child := child_pkg.register_child('Rule Baby', trunc(sysdate) - 100, 'F', 'parent1');
v_d1 := get_dose(v_child, 1);
v_d2 := get_dose(v_child, 2);
dbms_output.put_line('--- dose 2 before dose 1 was given');
begin child_pkg.record_dose(v_d2, trunc(sysdate) - 40); exception when others then dbms_output.put_line('REFUSED: ' || sqlerrm); end;
dbms_output.put_line('--- dose 1 at a good age is accepted');
child_pkg.record_dose(v_d1, trunc(sysdate) - 50);
dbms_output.put_line('accepted');
dbms_output.put_line('--- dose 1 recorded again');
begin child_pkg.record_dose(v_d1, trunc(sysdate) - 49); exception when others then dbms_output.put_line('REFUSED: ' || sqlerrm); end;
dbms_output.put_line('--- dose 2 too soon after dose 1');
begin child_pkg.record_dose(v_d2, trunc(sysdate) - 45); exception when others then dbms_output.put_line('REFUSED: ' || sqlerrm); end;
dbms_output.put_line('--- a nurse of another health centre');
security_pkg.login('nurse2', 'Pass2026');
begin child_pkg.record_dose(v_d2, trunc(sysdate)); exception when others then dbms_output.put_line('REFUSED: ' || sqlerrm); end;
dbms_output.put_line('--- a parent that does not exist');
security_pkg.login('nurse1', 'Pass2026');
begin v_child := child_pkg.register_child('Other Baby', trunc(sysdate) - 10, 'F', 'noparent'); exception when others then dbms_output.put_line('REFUSED: ' || sqlerrm); end;
end;
/

-- end: undo everything
begin
security_pkg.logout;
end;
/
rollback;
select count(*) as children_left from children;

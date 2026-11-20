-- phase 7: test of the child rules, run as vaxgap, everything is rolled back at the end
set serveroutput on

declare
v_child1 number;
v_child2 number;
v_unused number;
v_dose number;
v_count number;
v_date date;
v_status varchar2(10);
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
-- the id of a dose of a child, found by vaccine code and dose number
function get_dose (p_child number, p_code varchar2, p_number number) return number is
v number;
begin
select d.dose_id into v
from child_doses d
join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines vc on vc.vaccine_id = s.vaccine_id
where d.child_id = p_child and vc.code = p_code and s.dose_number = p_number;
return v;
end get_dose;
begin
security_pkg.login('nurse1', 'Pass2026');

-- T1 and T2 and T3: a registered child gets all the doses and the parent link
v_child1 := child_pkg.register_child('Test Baby One', trunc(sysdate) - 100, 'F', 'parent1');
select count(*) into v_count from child_doses where child_id = v_child1;
ok('T1', 'a registered child gets 20 doses', v_count = 20);
select count(*) into v_count from child_guardians where child_id = v_child1;
ok('T2', 'the parent is linked to the child', v_count = 1);
v_dose := get_dose(v_child1, 'DTP3', 1);
select due_date into v_date from child_doses where dose_id = v_dose;
ok('T3', 'the first dtp3 is due 42 days after birth', v_date = trunc(sysdate) - 100 + 42);

-- T4 a birth date in the future
begin
v_unused := child_pkg.register_child('Future Baby', trunc(sysdate) + 1, 'F', 'parent1');
report('T4', 'a birth date in the future is refused', -20401, 0);
exception when others then
report('T4', 'a birth date in the future is refused', -20401, sqlcode);
end;

-- T5 an unknown parent
begin
v_unused := child_pkg.register_child('No Parent', trunc(sysdate) - 5, 'M', 'nobody');
report('T5', 'an unknown parent is refused', -20409, 0);
exception when others then
report('T5', 'an unknown parent is refused', -20409, sqlcode);
end;

-- T6 a dose is recorded
child_pkg.record_dose(get_dose(v_child1, 'DTP3', 1));
v_dose := get_dose(v_child1, 'DTP3', 1);
select status into v_status from child_doses where dose_id = v_dose;
ok('T6', 'a dose is recorded and its status is GIVEN', v_status = 'GIVEN');

-- T7 the same dose again
begin
child_pkg.record_dose(get_dose(v_child1, 'DTP3', 1));
report('T7', 'a dose that is already given is refused', -20406, 0);
exception when others then
report('T7', 'a dose that is already given is refused', -20406, sqlcode);
end;

-- T8 the second dose too soon after the first
begin
child_pkg.record_dose(get_dose(v_child1, 'DTP3', 2));
report('T8', 'a dose too soon after the previous one is refused', -20405, 0);
exception when others then
report('T8', 'a dose too soon after the previous one is refused', -20405, sqlcode);
end;

-- T9 the third dose when the second is not given
begin
child_pkg.record_dose(get_dose(v_child1, 'DTP3', 3));
report('T9', 'a dose is refused when the previous one is not given', -20410, 0);
exception when others then
report('T9', 'a dose is refused when the previous one is not given', -20410, sqlcode);
end;

-- T10 a child that is too young for the dose
v_child2 := child_pkg.register_child('Test Baby Two', trunc(sysdate) - 10, 'M', 'parent2');
begin
child_pkg.record_dose(get_dose(v_child2, 'DTP3', 1));
report('T10', 'a child that is too young is refused', -20404, 0);
exception when others then
report('T10', 'a child that is too young is refused', -20404, sqlcode);
end;

-- T11 a dose in the future
begin
child_pkg.record_dose(get_dose(v_child1, 'HIB3', 1), trunc(sysdate) + 5);
report('T11', 'a dose in the future is refused', -20402, 0);
exception when others then
report('T11', 'a dose in the future is refused', -20402, sqlcode);
end;

-- T12 a dose before the birth
begin
child_pkg.record_dose(get_dose(v_child1, 'POL3', 1), trunc(sysdate) - 200);
report('T12', 'a dose before the birth is refused', -20403, 0);
exception when others then
report('T12', 'a dose before the birth is refused', -20403, sqlcode);
end;

-- T13 a nurse of another health centre
security_pkg.login('nurse2', 'Pass2026');
begin
child_pkg.record_dose(get_dose(v_child1, 'PCV3', 1));
report('T13', 'a nurse of another centre is refused', -20407, 0);
exception when others then
report('T13', 'a nurse of another centre is refused', -20407, sqlcode);
end;

-- T14 a parent cannot register a child
security_pkg.login('parent1', 'Pass2026');
begin
v_unused := child_pkg.register_child('Parent Baby', trunc(sysdate) - 5, 'F', 'parent1');
report('T14', 'a parent cannot register a child', -20304, 0);
exception when others then
report('T14', 'a parent cannot register a child', -20304, sqlcode);
end;

rollback;
security_pkg.logout;
end;
/

-- check: nothing is left after the rollback, expected 0 children and 0 doses
select (select count(*) from children) as children, (select count(*) from child_doses) as doses from dual;

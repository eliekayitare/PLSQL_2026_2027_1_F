-- phase 17: test of the coverage drop alert, run as vaxgap, everything is rolled back at the end
set serveroutput on

declare
v_count number;
v_country number;
v_vaccine number;
v_new number;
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
select min(country_id) into v_country from countries;
select vaccine_id into v_vaccine from vaccines where code = 'DTP3';
-- two years that do not exist in the real data, a fall of 20 points
insert into coverage (country_id, vaccine_id, year, coverage_pct) values (v_country, v_vaccine, 2098, 90);
insert into coverage (country_id, vaccine_id, year, coverage_pct) values (v_country, v_vaccine, 2099, 70);

-- a nurse cannot run it
security_pkg.login('nurse1', 'Pass2026');
begin
v_new := coverage_pkg.check_drops(2099);
report('T1', 'a nurse cannot run the check', -20304, 0);
exception when others then
report('T1', 'a nurse cannot run the check', -20304, sqlcode);
end;

-- the admin makes the big drop 25 points, a fall of 20 is not big
security_pkg.login('admin1', 'Pass2026');
admin_pkg.set_threshold('BIG_DROP', 25);
security_pkg.login('officer1', 'Pass2026');
v_new := coverage_pkg.check_drops(2099);
ok('T2', 'a fall of 20 points is not an alert when the limit is 25', v_new = 0);

-- the admin makes it 15 points, now the fall of 20 is big
security_pkg.login('admin1', 'Pass2026');
admin_pkg.set_threshold('BIG_DROP', 15);
security_pkg.login('officer1', 'Pass2026');
v_new := coverage_pkg.check_drops(2099);
ok('T3', 'a fall of 20 points is an alert when the limit is 15', v_new = 1);
select count(*) into v_count from alerts
where alert_type = 'COVERAGE_DROP' and country_id = v_country and message like '%fell from 90% in 2098 to 70% in 2099 (20 points)';
ok('T4', 'the message tells the two values and the size of the fall', v_count = 1);

-- the same check again creates nothing new
v_new := coverage_pkg.check_drops(2099);
ok('T5', 'the same alert is not created twice', v_new = 0);

-- a wrong year
begin
v_new := coverage_pkg.check_drops(1900);
report('T6', 'a year out of range is refused', -20417, 0);
exception when others then
report('T6', 'a year out of range is refused', -20417, sqlcode);
end;

rollback;
security_pkg.logout;
end;
/

-- check: nothing is left, no drop alert and the limit is back to 5
select (select count(*) from alerts where alert_type = 'COVERAGE_DROP') as drop_alerts,
(select value from thresholds where code = 'BIG_DROP') as big_drop,
(select count(*) from coverage where year >= 2098) as test_coverage from dual;

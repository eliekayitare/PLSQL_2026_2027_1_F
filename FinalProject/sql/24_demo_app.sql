-- phase 16: a demo of the interface, run as vaxgap, everything is rolled back at the end
set serveroutput on size unlimited
set linesize 200

-- a nurse registers a child of 95 days and sees the doses that come soon
exec vax_app.login('nurse1', 'Pass2026')
exec vax_app.register_child('Demo Baby', trunc(sysdate) - 95, 'F', 'parent1')
exec vax_app.due_doses(7)

-- the nurse gives the first dose, then tries the same dose again, then something she is not allowed to do
declare
v_dose number;
begin
select d.dose_id into v_dose from child_doses d
join children c on c.child_id = d.child_id join vaccine_schedule s on s.schedule_id = d.schedule_id
join vaccines v on v.vaccine_id = s.vaccine_id
where c.full_name = 'Demo Baby' and v.code = 'DTP3' and s.dose_number = 1;
vax_app.give_dose(v_dose);
vax_app.give_dose(v_dose);
end;
/
exec vax_app.set_threshold('TARGET_COVERAGE', 90)
exec vax_app.show_alerts

-- the daily job runs, then the parent reads the messages
exec reminder_pkg.run_daily(trunc(sysdate))
exec vax_app.login('parent1', 'Pass2026')
exec vax_app.my_children
exec vax_app.my_messages
exec vax_app.due_doses

-- the officer reads the numbers
exec vax_app.login('officer1', 'Pass2026')
exec vax_app.coverage_report('Rwanda')
exec vax_app.lowest_coverage(2025, 5)
exec vax_app.show_predictions(5)

-- the admin changes a threshold and reads the history
exec vax_app.login('admin1', 'Pass2026')
exec vax_app.set_threshold('TARGET_COVERAGE', 90)
exec vax_app.set_threshold('TARGET_COVERAGE', 150)
exec vax_app.show_history(6)

-- a wrong password
exec vax_app.login('admin1', 'wrong')

rollback;
exec vax_app.logout

-- check: nothing is left
select (select count(*) from children) as children, (select value from thresholds where code = 'TARGET_COVERAGE') as target from dual;

-- phase 28 test: the schedule can only be changed by the admin, and every change is recorded
set serveroutput on
column table_name format a18
column record_id format a10
column old_value format a60
column new_value format a60
column changed_by format a10

-- T1: a nurse cannot change the schedule (error 20304)
begin
security_pkg.login('nurse1', 'Pass2026');
admin_pkg.set_schedule('DTP3', 2, p_min_interval_days => 40);
dbms_output.put_line('T1 FAIL: the nurse changed the schedule');
exception when others then
dbms_output.put_line('T1 PASS: ' || sqlerrm);
end;
/

-- T2: the admin changes the minimum interval of DTP3 dose 2
begin
security_pkg.login('admin1', 'Pass2026');
admin_pkg.set_schedule('DTP3', 2, p_min_interval_days => 40);
dbms_output.put_line('T2 PASS: the admin changed the schedule');
exception when others then
dbms_output.put_line('T2 FAIL: ' || sqlerrm);
end;
/

-- T3: the history shows who, the old values and the new values
select table_name, record_id, old_value, new_value, changed_by from audit_log where table_name = 'VACCINE_SCHEDULE';

-- T4: a due age under the minimum age is refused with a clear message (20419)
begin
admin_pkg.set_schedule('DTP3', 2, p_min_age_days => 100, p_due_age_days => 50);
dbms_output.put_line('T4 FAIL: a wrong schedule was accepted');
exception when others then
dbms_output.put_line('T4 PASS: ' || sqlerrm);
end;
/

-- T5: a dose that does not exist is refused (20419)
begin
admin_pkg.set_schedule('DTP3', 9, p_min_interval_days => 10);
dbms_output.put_line('T5 FAIL: a missing dose was accepted');
exception when others then
dbms_output.put_line('T5 PASS: ' || sqlerrm);
end;
/

-- end: undo everything
begin
security_pkg.logout;
end;
/
rollback;

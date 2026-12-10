

delete from notification where alert_id in (select alert_id from alert where station_id = 'AS001');
delete from alert where station_id = 'AS001';
delete from reading where station_id = 'AS001' and reading_date = date '2025-07-01';
commit;


--   prove the schema really exists 
select constraint_type, count(*) as total from user_constraints group by constraint_type order by constraint_type;


--   - load and clean (structured report, then load notes live) 
select * from v_load_report;

set serveroutput on
begin
    pkg_note.run_all;
    commit;
end;
/

select station_id_raw, reason from rejected_row where source_file = 'station_notes.txt' fetch first 10 rows only;

select station_id, category, mentioned_pm25, clean_text from station_note fetch first 10 rows only;


--   - break a business rule, both sides 
-- blocked: a resident cannot add a reading (ORA-20002)
declare
  v_res number;
  v_sid varchar2(20);
begin
  select user_id into v_res from app_user where email = 'resident1@aq.demo';
  select min(station_id) into v_sid from station;
  pkg_reading.add_reading(v_res, v_sid, date '2025-06-01', 10, 10, 50);
end;
/

-- allowed: the same action as an officer works (rolled back so nothing persists)
declare
  v_off number;
  v_sid varchar2(20);
begin
  select user_id into v_off from app_user where email = 'officer1@aq.demo';
  select min(station_id) into v_sid from station;
  pkg_reading.add_reading(v_off, v_sid, date '2025-06-01', 10, 10, 50);
  rollback;
end;
/


--   - roles and inactive accounts,  
-- admin deactivates resident 2
declare
  v_admin number;
  v_res number;
begin
  select user_id into v_admin from app_user where email = 'admin@aq.demo';
  select user_id into v_res   from app_user where email = 'resident2@aq.demo';
  pkg_auth.set_user_active(v_admin, v_res, 'N');
  commit;
end;
/

-- resident 2 tries to follow a station -> blocked, account inactive (ORA-20001)
declare
  v_res number;
  v_sid varchar2(20);
begin
  select user_id into v_res from app_user where email = 'resident2@aq.demo';
  select min(station_id) into v_sid from station;
  pkg_subscription.subscribe(v_res, v_sid);
end;
/

-- set resident 2 back to active
declare
  v_admin number;
  v_res number;
begin
  select user_id into v_admin from app_user where email = 'admin@aq.demo';
  select user_id into v_res   from app_user where email = 'resident2@aq.demo';
  pkg_auth.set_user_active(v_admin, v_res, 'Y');
  commit;
end;
/


--   - triggers firing, and the history 
-- officer adds a 350 reading for a station resident 2 follows -> alert + notification fire automatically
declare
  v_res number;
  v_off number;
begin
  select user_id into v_res from app_user where email = 'resident2@aq.demo';
  select user_id into v_off from app_user where email = 'officer1@aq.demo';
  begin pkg_subscription.subscribe(v_res, 'AS001'); exception when others then null; end;
  begin pkg_reading.add_reading(v_off, 'AS001', date '2025-07-01', 350, 180, 450);
  exception when others then if sqlcode != -20012 then raise; end if; end;
  commit;
end;
/

select alert_id, station_id, pm25_value, status from alert where station_id = 'AS001';

select n.message from notification n join alert a on n.alert_id = a.alert_id where a.station_id = 'AS001';

select trigger_name, triggering_event from user_triggers order by trigger_name;

select table_name, action, changed_by_user_id, db_user, changed_at
from audit_log order by changed_at desc fetch first 10 rows only;


--   - prediction 
select station_id, forecast_date, predicted_pm25, method
from forecast order by station_id, forecast_date fetch first 10 rows only;

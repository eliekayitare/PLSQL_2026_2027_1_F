-- demo_seed.sql
-- run as owner (optional). puts a little example activity in the empty tables so a
-- demo has something to show: two residents follow stations, an officer adds readings
-- over the limit (which opens alerts and notifies followers via the triggers), and an
-- admin nudges a threshold (which writes audit history). it only uses the real packages,
-- so every row it creates obeys the same rules. re-runnable; it commits at the end.
set serveroutput on

declare
  v_admin number;
  v_off   number;
  v_res1  number;
  v_res2  number;
  v_sid   varchar2(20);
  v_sid2  varchar2(20);
  v_newest date;
begin
  select user_id into v_admin from app_user where email = 'admin@aq.demo';
  select user_id into v_off   from app_user where email = 'officer1@aq.demo';
  select user_id into v_res1  from app_user where email = 'resident1@aq.demo';
  select user_id into v_res2  from app_user where email = 'resident2@aq.demo';
  select max(reading_date) into v_newest from reading;

  select min(station_id) into v_sid
  from station where last_reading_date is not null;

  select min(station_id) into v_sid2
  from station where last_reading_date is not null and station_id > v_sid;

  begin pkg_subscription.subscribe(v_res1, v_sid);  exception when others then null; end;
  begin pkg_subscription.subscribe(v_res2, v_sid);  exception when others then null; end;
  begin pkg_subscription.subscribe(v_res1, v_sid2); exception when others then null; end;

  begin pkg_reading.add_reading(v_off, v_sid,  v_newest + 1, 350, 180, 450);
  exception when others then if sqlcode != -20012 then raise; end if; end;
  begin pkg_reading.add_reading(v_off, v_sid2, v_newest + 1, 120, 90,  210);
  exception when others then if sqlcode != -20012 then raise; end if; end;

  pkg_threshold.change_value(v_admin, 'PM25_DAILY_LIMIT', 55);
  pkg_threshold.change_value(v_admin, 'PM25_DAILY_LIMIT', 60);

  commit;

  dbms_output.put_line('Demo seed done.');
  for r in (select count(*) n from alert where status = 'OPEN') loop
    dbms_output.put_line('Open alerts: ' || r.n);
  end loop;
  for r in (select count(*) n from notification) loop
    dbms_output.put_line('Notifications: ' || r.n);
  end loop;
  for r in (select count(*) n from audit_log) loop
    dbms_output.put_line('Audit rows: ' || r.n);
  end loop;
end;
/

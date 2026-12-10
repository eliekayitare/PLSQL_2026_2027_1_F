-- 15_rule_tests.sql
-- run as owner with serveroutput on. seven self-contained tests, one per business
-- rule (r1..r7). each sets up its own data, checks the rule fires, prints PASS or
-- FAIL, and rolls back so nothing is left behind. all seven should print PASS.
set serveroutput on

-- r1: a reading over the limit opens exactly one alert and one notification, no second
-- alert while one is open, and a new alert can open only after the first is closed.
declare
  v_res    number;
  v_off    number;
  v_sid    varchar2(20);
  v_newest date;
  v_alert  number;
  v_open   number;
  v_notif  number;
  v_ok     boolean := true;
begin
  select user_id into v_res from app_user where email = 'resident1@aq.demo';
  select user_id into v_off from app_user where email = 'officer1@aq.demo';
  select min(station_id) into v_sid from station where last_reading_date is not null;
  select max(reading_date) into v_newest from reading;

  pkg_subscription.subscribe(v_res, v_sid);
  pkg_reading.add_reading(v_off, v_sid, v_newest + 1, 500, 100, null);

  select count(*) into v_open from alert where station_id = v_sid and status = 'OPEN';
  select alert_id into v_alert from alert where station_id = v_sid and status = 'OPEN';
  select count(*) into v_notif from notification where alert_id = v_alert and user_id = v_res;
  if v_open != 1 or v_notif != 1 then v_ok := false; end if;

  pkg_reading.add_reading(v_off, v_sid, v_newest + 2, 600, 100, null);
  select count(*) into v_open from alert where station_id = v_sid and status = 'OPEN';
  if v_open != 1 then v_ok := false; end if;

  pkg_alert.close_alert(v_off, v_alert, 'Checked and handled');
  pkg_reading.add_reading(v_off, v_sid, v_newest + 3, 700, 100, null);
  select count(*) into v_open from alert where station_id = v_sid and status = 'OPEN';
  if v_open != 1 then v_ok := false; end if;

  if v_ok then dbms_output.put_line('R1 PASS'); else dbms_output.put_line('R1 FAIL'); end if;
  rollback;
exception
  when others then
    dbms_output.put_line('R1 FAIL: ' || sqlerrm);
    rollback;
end;
/

-- r2: an inactive account is blocked from acting (ora-20001).
declare
  v_res   number;
  v_admin number;
  v_sid   varchar2(20);
  v_ok    boolean := false;
begin
  select user_id into v_res from app_user where email = 'resident1@aq.demo';
  select user_id into v_admin from app_user where email = 'admin@aq.demo';
  select min(station_id) into v_sid from station;
  pkg_auth.set_user_active(v_admin, v_res, 'N');
  begin
    pkg_subscription.subscribe(v_res, v_sid);
  exception
    when others then
      if sqlcode = -20001 then v_ok := true; end if;
  end;
  if v_ok then dbms_output.put_line('R2 PASS'); else dbms_output.put_line('R2 FAIL'); end if;
  rollback;
exception
  when others then
    dbms_output.put_line('R2 FAIL: ' || sqlerrm);
    rollback;
end;
/

-- r3: a resident cannot add a reading (ora-20002); only officers/admins can.
declare
  v_res    number;
  v_sid    varchar2(20);
  v_newest date;
  v_ok     boolean := false;
begin
  select user_id into v_res from app_user where email = 'resident1@aq.demo';
  select min(station_id) into v_sid from station;
  select max(reading_date) into v_newest from reading;
  begin
    pkg_reading.add_reading(v_res, v_sid, v_newest + 1, 10, 10, null);
  exception
    when others then
      if sqlcode = -20002 then v_ok := true; end if;
  end;
  if v_ok then dbms_output.put_line('R3 PASS'); else dbms_output.put_line('R3 FAIL'); end if;
  rollback;
exception
  when others then
    dbms_output.put_line('R3 FAIL: ' || sqlerrm);
    rollback;
end;
/

-- r4: only an admin can change a threshold (officer blocked, ora-20002), and a
-- successful change writes one audit row.
declare
  v_off    number;
  v_admin  number;
  v_ok1    boolean := false;
  v_before number;
  v_after  number;
begin
  select user_id into v_off from app_user where email = 'officer1@aq.demo';
  select user_id into v_admin from app_user where email = 'admin@aq.demo';
  begin
    pkg_threshold.change_value(v_off, 'PM25_DAILY_LIMIT', 50);
  exception
    when others then
      if sqlcode = -20002 then v_ok1 := true; end if;
  end;
  select count(*) into v_before from audit_log where table_name = 'THRESHOLD';
  pkg_threshold.change_value(v_admin, 'PM25_DAILY_LIMIT', 70);
  select count(*) into v_after from audit_log where table_name = 'THRESHOLD';
  if v_ok1 and v_after = v_before + 1 then
    dbms_output.put_line('R4 PASS');
  else
    dbms_output.put_line('R4 FAIL');
  end if;
  rollback;
exception
  when others then
    dbms_output.put_line('R4 FAIL: ' || sqlerrm);
    rollback;
end;
/

-- r5: a resident cannot follow a 6th station (ora-20005) nor the same one twice (ora-20006).
declare
  v_res   number;
  v_cnt   number := 0;
  v_6th   varchar2(20);
  v_first varchar2(20);
  v_ok1   boolean := false;
  v_ok2   boolean := false;
begin
  select user_id into v_res from app_user where email = 'resident1@aq.demo';
  for rec in (select station_id from (select station_id from station order by station_id)
              where rownum <= 6) loop
    v_cnt := v_cnt + 1;
    if v_cnt = 1 then v_first := rec.station_id; end if;
    if v_cnt <= 5 then
      pkg_subscription.subscribe(v_res, rec.station_id);
    else
      v_6th := rec.station_id;
    end if;
  end loop;
  begin
    pkg_subscription.subscribe(v_res, v_6th);
  exception
    when others then
      if sqlcode = -20005 then v_ok1 := true; end if;
  end;
  begin
    pkg_subscription.subscribe(v_res, v_first);
  exception
    when others then
      if sqlcode = -20006 then v_ok2 := true; end if;
  end;
  if v_ok1 and v_ok2 then dbms_output.put_line('R5 PASS'); else dbms_output.put_line('R5 FAIL'); end if;
  rollback;
exception
  when others then
    dbms_output.put_line('R5 FAIL: ' || sqlerrm);
    rollback;
end;
/

-- r6: only an officer closes an alert (resident blocked, ora-20002), a reason is
-- required (ora-20009), and a successful close writes one audit row.
declare
  v_res    number;
  v_off    number;
  v_sid    varchar2(20);
  v_newest date;
  v_alert  number;
  v_ok1    boolean := false;
  v_ok2    boolean := false;
  v_ok3    boolean := false;
  v_before number;
  v_after  number;
begin
  select user_id into v_res from app_user where email = 'resident1@aq.demo';
  select user_id into v_off from app_user where email = 'officer1@aq.demo';
  select min(station_id) into v_sid from station where last_reading_date is not null;
  select max(reading_date) into v_newest from reading;
  pkg_reading.add_reading(v_off, v_sid, v_newest + 1, 500, 100, null);
  select alert_id into v_alert from alert where station_id = v_sid and status = 'OPEN';

  begin
    pkg_alert.close_alert(v_res, v_alert, 'x');
  exception
    when others then
      if sqlcode = -20002 then v_ok1 := true; end if;
  end;
  begin
    pkg_alert.close_alert(v_off, v_alert, null);
  exception
    when others then
      if sqlcode = -20009 then v_ok2 := true; end if;
  end;
  select count(*) into v_before from audit_log where table_name = 'ALERT';
  pkg_alert.close_alert(v_off, v_alert, 'Checked and handled');
  select count(*) into v_after from audit_log where table_name = 'ALERT';
  if v_after = v_before + 1 then v_ok3 := true; end if;

  if v_ok1 and v_ok2 and v_ok3 then
    dbms_output.put_line('R6 PASS');
  else
    dbms_output.put_line('R6 FAIL');
  end if;
  rollback;
exception
  when others then
    dbms_output.put_line('R6 FAIL: ' || sqlerrm);
    rollback;
end;
/

-- r7: flag_offline marks stale stations offline, and a new reading reactivates one.
declare
  v_off    number;
  v_count  number;
  v_sid    varchar2(20);
  v_newest date;
  v_status varchar2(10);
  v_ok     boolean := false;
begin
  select user_id into v_off from app_user where email = 'officer1@aq.demo';
  select max(reading_date) into v_newest from reading;
  pkg_station.flag_offline(v_off, v_count);
  if v_count > 0 then
    select station_id into v_sid from (select station_id from station
      where status = 'OFFLINE' order by station_id) where rownum = 1;
    pkg_reading.add_reading(v_off, v_sid, v_newest + 1, 10, 10, null);
    select status into v_status from station where station_id = v_sid;
    if v_status = 'ACTIVE' then v_ok := true; end if;
  end if;
  if v_ok then dbms_output.put_line('R7 PASS'); else dbms_output.put_line('R7 FAIL'); end if;
  rollback;
exception
  when others then
    dbms_output.put_line('R7 FAIL: ' || sqlerrm);
    rollback;
end;
/


-- select * from owner.reading;

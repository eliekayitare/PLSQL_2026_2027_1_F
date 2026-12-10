-- 09_rule_packages.sql
-- run as owner. this is where the business rules live. each package covers one area
-- and every action starts by checking the user's role, so the same rules apply whether
-- the call comes from the website or straight from sql developer.

-- pkg_threshold: read and (admin only) change the tunable rule values.
create or replace package pkg_threshold as
  function get_value(p_code varchar2) return number;
  procedure change_value(p_user_id number, p_code varchar2, p_value number);
end pkg_threshold;
/

create or replace package body pkg_threshold as

  function get_value(p_code varchar2) return number is
    v_value number;
  begin
    select threshold_value into v_value from threshold where threshold_code = p_code;
    return v_value;
  exception
    when no_data_found then
      pkg_err.raise_error(-20013, 'Threshold not found.');
  end get_value;

  -- rule: only an admin can change a threshold, and the new value must be above zero.
  procedure change_value(p_user_id number, p_code varchar2, p_value number) is
  begin
    pkg_auth.check_role(p_user_id, 'ADMIN');
    pkg_ctx.set_user(p_user_id);
    if p_value <= 0 then
      pkg_err.raise_error(-20014, 'The threshold value must be greater than zero.');
    end if;
    update threshold set threshold_value = p_value where threshold_code = p_code;
    if sql%rowcount = 0 then
      pkg_err.raise_error(-20013, 'Threshold not found.');
    end if;
  end change_value;

end pkg_threshold;
/

-- pkg_station: officer/admin set a station active or inactive, or flag stale ones offline.
create or replace package pkg_station as
  procedure set_status(p_user_id number, p_station_id varchar2, p_status varchar2);
  procedure flag_offline(p_user_id number, p_count out number);
end pkg_station;
/

create or replace package body pkg_station as

  procedure set_status(p_user_id number, p_station_id varchar2, p_status varchar2) is
  begin
    pkg_auth.check_role(p_user_id, 'OFFICER', 'ADMIN');
    pkg_ctx.set_user(p_user_id);
    if p_status not in ('ACTIVE', 'INACTIVE') then
      pkg_err.raise_error(-20016, 'Status must be ACTIVE or INACTIVE.');
    end if;
    update station set status = p_status where station_id = p_station_id;
    if sql%rowcount = 0 then
      pkg_err.raise_error(-20007, 'Station not found.');
    end if;
  end set_status;

  -- rule: a station with no reading for OFFLINE_DAYS days is marked offline.
  -- uses an explicit cursor and returns how many were flagged.
  procedure flag_offline(p_user_id number, p_count out number) is
    v_newest  date;
    v_days    number;
    v_station station.station_id%type;
    cursor c_stale is
      select station_id
      from station
      where status in ('ACTIVE', 'UNKNOWN')
        and last_reading_date is not null
        and last_reading_date < v_newest - v_days;
  begin
    pkg_auth.check_role(p_user_id, 'OFFICER', 'ADMIN');
    pkg_ctx.set_user(p_user_id);
    select max(reading_date) into v_newest from reading;
    v_days := pkg_threshold.get_value('OFFLINE_DAYS');
    p_count := 0;
    open c_stale;
    loop
      fetch c_stale into v_station;
      exit when c_stale%notfound;
      update station set status = 'OFFLINE' where station_id = v_station;
      p_count := p_count + 1;
    end loop;
    close c_stale;
  end flag_offline;

end pkg_station;
/

-- pkg_subscription: a resident follows or unfollows a station.
create or replace package pkg_subscription as
  procedure subscribe(p_user_id number, p_station_id varchar2);
  procedure unsubscribe(p_user_id number, p_station_id varchar2);
end pkg_subscription;
/

create or replace package body pkg_subscription as

  -- rule: residents only; the station must exist; cannot follow twice; and at most
  -- MAX_SUBSCRIPTIONS stations in total.
  procedure subscribe(p_user_id number, p_station_id varchar2) is
    v_count number;
    v_max   number;
  begin
    pkg_auth.check_role(p_user_id, 'RESIDENT');
    pkg_ctx.set_user(p_user_id);
    select count(*) into v_count from station where station_id = p_station_id;
    if v_count = 0 then
      pkg_err.raise_error(-20007, 'Station not found.');
    end if;
    select count(*) into v_count from subscription
    where user_id = p_user_id and station_id = p_station_id;
    if v_count > 0 then
      pkg_err.raise_error(-20006, 'You already follow this station.');
    end if;
    v_max := pkg_threshold.get_value('MAX_SUBSCRIPTIONS');
    select count(*) into v_count from subscription where user_id = p_user_id;
    if v_count >= v_max then
      pkg_err.raise_error(-20005, 'You can follow a maximum of ' || v_max || ' stations.');
    end if;
    insert into subscription (user_id, station_id) values (p_user_id, p_station_id);
  end subscribe;

  procedure unsubscribe(p_user_id number, p_station_id varchar2) is
  begin
    pkg_auth.check_role(p_user_id, 'RESIDENT');
    pkg_ctx.set_user(p_user_id);
    delete from subscription where user_id = p_user_id and station_id = p_station_id;
    if sql%rowcount = 0 then
      pkg_err.raise_error(-20019, 'You do not follow this station.');
    end if;
  end unsubscribe;

end pkg_subscription;
/

-- pkg_reading: officer/admin add, validate or correct a daily reading.
create or replace package pkg_reading as
  procedure add_reading(p_user_id number, p_station_id varchar2, p_date date,
                        p_pm25 number, p_pm10 number, p_aqi number);
  procedure validate_reading(p_user_id number, p_reading_id number);
  procedure edit_pm25(p_user_id number, p_reading_id number, p_pm25 number);
end pkg_reading;
/

create or replace package body pkg_reading as

  -- rule: only officers/admins add readings; no negatives; station must exist; no
  -- duplicate station+date. (going over the limit then fires the alert trigger.)
  procedure add_reading(p_user_id number, p_station_id varchar2, p_date date,
                        p_pm25 number, p_pm10 number, p_aqi number) is
    v_count number;
  begin
    pkg_auth.check_role(p_user_id, 'OFFICER', 'ADMIN');
    pkg_ctx.set_user(p_user_id);
    if nvl(p_pm25, 0) < 0 or nvl(p_pm10, 0) < 0 then
      pkg_err.raise_error(-20011, 'Invalid value. Pollutant values cannot be negative.');
    end if;
    select count(*) into v_count from station where station_id = p_station_id;
    if v_count = 0 then
      pkg_err.raise_error(-20007, 'Station not found.');
    end if;
    select count(*) into v_count from reading
    where station_id = p_station_id and reading_date = p_date;
    if v_count > 0 then
      pkg_err.raise_error(-20012, 'A reading for this station and date already exists.');
    end if;
    insert into reading (station_id, reading_date, pm25, pm10, aqi)
    values (p_station_id, p_date, p_pm25, p_pm10, p_aqi);
  end add_reading;

  procedure validate_reading(p_user_id number, p_reading_id number) is
  begin
    pkg_auth.check_role(p_user_id, 'OFFICER', 'ADMIN');
    pkg_ctx.set_user(p_user_id);
    update reading set validated_by = p_user_id, validated_at = sysdate
    where reading_id = p_reading_id;
    if sql%rowcount = 0 then
      pkg_err.raise_error(-20015, 'Reading not found.');
    end if;
  end validate_reading;

  procedure edit_pm25(p_user_id number, p_reading_id number, p_pm25 number) is
  begin
    pkg_auth.check_role(p_user_id, 'OFFICER', 'ADMIN');
    pkg_ctx.set_user(p_user_id);
    if nvl(p_pm25, 0) < 0 then
      pkg_err.raise_error(-20011, 'Invalid value. Pollutant values cannot be negative.');
    end if;
    update reading set pm25 = p_pm25 where reading_id = p_reading_id;
    if sql%rowcount = 0 then
      pkg_err.raise_error(-20015, 'Reading not found.');
    end if;
  end edit_pm25;

end pkg_reading;
/

-- pkg_alert: officers close alerts; the other two are called by the triggers to open
-- an alert when a reading is over the limit and to notify the station's followers.
create or replace package pkg_alert as
  procedure close_alert(p_user_id number, p_alert_id number, p_reason varchar2);
  procedure raise_if_over_limit(p_reading_id number, p_station_id varchar2,
                                p_date date, p_pm25 number);
  procedure notify_subscribers(p_alert_id number, p_station_id varchar2,
                               p_pm25 number, p_date date, p_limit number);
end pkg_alert;
/

create or replace package body pkg_alert as

  -- rule: only an officer closes an alert, it cannot already be closed, and a reason is required.
  procedure close_alert(p_user_id number, p_alert_id number, p_reason varchar2) is
    v_status varchar2(10);
  begin
    pkg_auth.check_role(p_user_id, 'OFFICER');
    pkg_ctx.set_user(p_user_id);
    begin
      select status into v_status from alert where alert_id = p_alert_id;
    exception
      when no_data_found then
        pkg_err.raise_error(-20008, 'Alert not found.');
    end;
    if v_status = 'CLOSED' then
      pkg_err.raise_error(-20010, 'This alert is already closed.');
    end if;
    if p_reason is null or trim(p_reason) is null then
      pkg_err.raise_error(-20009, 'A reason is required to close an alert.');
    end if;
    update alert
    set status = 'CLOSED', closed_by = p_user_id, closed_at = sysdate, close_reason = p_reason
    where alert_id = p_alert_id;
  end close_alert;

  -- opens an alert when pm2.5 is over the limit, but only if the station has no open
  -- alert already (the "one open alert per station" rule).
  procedure raise_if_over_limit(p_reading_id number, p_station_id varchar2,
                                p_date date, p_pm25 number) is
    v_limit number;
    v_open  number;
  begin
    v_limit := pkg_threshold.get_value('PM25_DAILY_LIMIT');
    if p_pm25 is not null and p_pm25 > v_limit then
      select count(*) into v_open from alert
      where station_id = p_station_id and status = 'OPEN';
      if v_open = 0 then
        insert into alert (station_id, reading_id, alert_date, pm25_value, limit_value, status)
        values (p_station_id, p_reading_id, p_date, p_pm25, v_limit, 'OPEN');
      end if;
    end if;
  end raise_if_over_limit;

  -- writes one simulated notification per active follower of the station.
  procedure notify_subscribers(p_alert_id number, p_station_id varchar2,
                               p_pm25 number, p_date date, p_limit number) is
    v_name station.station_name%type;
    v_msg  varchar2(400);
    cursor c_subs is
      select u.user_id, u.email
      from subscription s
      join app_user u on s.user_id = u.user_id
      where s.station_id = p_station_id and u.is_active = 'Y';
    v_user_id app_user.user_id%type;
    v_email   app_user.email%type;
  begin
    select station_name into v_name from station where station_id = p_station_id;
    open c_subs;
    loop
      fetch c_subs into v_user_id, v_email;
      exit when c_subs%notfound;
      v_msg := 'Air quality alert: PM2.5 at ' || v_name || ' reached ' || p_pm25 ||
               ' on ' || to_char(p_date, 'YYYY-MM-DD') ||
               ', above the limit of ' || p_limit || '.';
      insert into notification (alert_id, user_id, email, message, status)
      values (p_alert_id, v_user_id, v_email, v_msg, 'SIMULATED');
    end loop;
    close c_subs;
  end notify_subscribers;

end pkg_alert;
/

-- pkg_forecast: admin-only helpers the python forecast step calls to clear and store
-- predicted values (the maths is done in python, the writing is controlled here).
create or replace package pkg_forecast as
  procedure clear_forecasts(p_user_id number);
  procedure save_forecast(p_user_id number, p_station_id varchar2, p_date date,
                          p_pm25 number, p_method varchar2);
end pkg_forecast;
/

create or replace package body pkg_forecast as

  procedure clear_forecasts(p_user_id number) is
  begin
    pkg_auth.check_role(p_user_id, 'ADMIN');
    pkg_ctx.set_user(p_user_id);
    delete from forecast;
  end clear_forecasts;

  procedure save_forecast(p_user_id number, p_station_id varchar2, p_date date,
                          p_pm25 number, p_method varchar2) is
  begin
    pkg_auth.check_role(p_user_id, 'ADMIN');
    pkg_ctx.set_user(p_user_id);
    insert into forecast (station_id, forecast_date, predicted_pm25, method)
    values (p_station_id, p_date, p_pm25, p_method);
  end save_forecast;

end pkg_forecast;
/
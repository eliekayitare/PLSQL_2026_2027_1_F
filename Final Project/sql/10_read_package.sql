-- 10_read_package.sql
-- run as owner. pkg_read holds the read-only queries the website shows. each function
-- returns a cursor of rows and first checks the caller is active (and for the admin
-- screens, that they are an admin), so reading is role-aware too.
create or replace package pkg_read as
  function stations(p_user_id number) return sys_refcursor;
  function my_subscriptions(p_user_id number) return sys_refcursor;
  function my_notifications(p_user_id number) return sys_refcursor;
  function my_forecast_warnings(p_user_id number) return sys_refcursor;
  function station_readings(p_user_id number, p_station_id varchar2, p_rows number default 60)
    return sys_refcursor;
  function open_alerts(p_user_id number) return sys_refcursor;
  function load_report(p_user_id number) return sys_refcursor;
  function users(p_user_id number) return sys_refcursor;
  function thresholds(p_user_id number) return sys_refcursor;
  function audit_log(p_user_id number, p_rows number default 200) return sys_refcursor;
end pkg_read;
/

create or replace package body pkg_read as

  -- all stations with their location, newest pm2.5, and whether this user follows them.
  function stations(p_user_id number) return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_active(p_user_id);
    open v_cur for
      select s.station_id, s.station_name, c.city_name as city, st.state_name as state,
             s.status, s.last_reading_date,
             (select r.pm25 from reading r
              where r.station_id = s.station_id and r.reading_date = s.last_reading_date) as latest_pm25,
             case when (select count(*) from subscription sub
                        where sub.user_id = p_user_id and sub.station_id = s.station_id) > 0
                  then 'Y' else 'N' end as following
      from station s
      join city c on s.city_id = c.city_id
      join state st on c.state_id = st.state_id
      order by s.station_id;
    return v_cur;
  end stations;

  function my_subscriptions(p_user_id number) return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_role(p_user_id, 'RESIDENT');
    open v_cur for
      select s.station_id, s.station_name, c.city_name as city, st.state_name as state,
             s.status, sub.created_at
      from subscription sub
      join station s on sub.station_id = s.station_id
      join city c on s.city_id = c.city_id
      join state st on c.state_id = st.state_id
      where sub.user_id = p_user_id
      order by s.station_name;
    return v_cur;
  end my_subscriptions;

  function my_notifications(p_user_id number) return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_role(p_user_id, 'RESIDENT');
    open v_cur for
      select n.created_at, s.station_name, n.message, n.status
      from notification n
      join alert a on n.alert_id = a.alert_id
      join station s on a.station_id = s.station_id
      where n.user_id = p_user_id
      order by n.created_at desc;
    return v_cur;
  end my_notifications;

  function my_forecast_warnings(p_user_id number) return sys_refcursor is
    v_cur   sys_refcursor;
    v_limit number := pkg_threshold.get_value('PM25_DAILY_LIMIT');
  begin
    pkg_auth.check_role(p_user_id, 'RESIDENT');
    open v_cur for
      select s.station_name, f.forecast_date, f.predicted_pm25, v_limit as limit_value
      from forecast f
      join station s on f.station_id = s.station_id
      join subscription sub on sub.station_id = f.station_id
      where sub.user_id = p_user_id and f.predicted_pm25 > v_limit
      order by f.forecast_date;
    return v_cur;
  end my_forecast_warnings;

  function station_readings(p_user_id number, p_station_id varchar2, p_rows number default 60)
    return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_active(p_user_id);
    open v_cur for
      select reading_id, reading_date, pm25, pm10, aqi, aqi_bucket, validated_by
      from reading
      where station_id = p_station_id
      order by reading_date desc
      fetch first p_rows rows only;
    return v_cur;
  end station_readings;

  function open_alerts(p_user_id number) return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_role(p_user_id, 'OFFICER', 'ADMIN');
    open v_cur for
      select a.alert_id, s.station_name, a.alert_date, a.pm25_value, a.limit_value, a.status
      from alert a
      join station s on a.station_id = s.station_id
      where a.status = 'OPEN'
      order by a.alert_date desc;
    return v_cur;
  end open_alerts;

  -- the data-cleaning summary (rows read, loaded, rejected) for the officer screen.
  function load_report(p_user_id number) return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_role(p_user_id, 'OFFICER', 'ADMIN');
    open v_cur for 'select item, value from v_load_report';
    return v_cur;
  end load_report;

  function users(p_user_id number) return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_role(p_user_id, 'ADMIN');
    open v_cur for
      select u.user_id, u.full_name, u.email, r.role_name, u.is_active, u.created_at
      from app_user u
      join app_role r on u.role_id = r.role_id
      order by u.user_id;
    return v_cur;
  end users;

  function thresholds(p_user_id number) return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_role(p_user_id, 'ADMIN');
    open v_cur for
      select threshold_code, threshold_value, description
      from threshold
      order by threshold_code;
    return v_cur;
  end thresholds;

  function audit_log(p_user_id number, p_rows number default 200) return sys_refcursor is
    v_cur sys_refcursor;
  begin
    pkg_auth.check_role(p_user_id, 'ADMIN');
    open v_cur for
      select a.audit_id, a.table_name, a.record_id, a.action, a.old_value, a.new_value,
             nvl(u.full_name, '(system / direct)') as changed_by, a.db_user, a.changed_at
      from audit_log a
      left join app_user u on u.user_id = a.changed_by_user_id
      order by a.changed_at desc
      fetch first p_rows rows only;
    return v_cur;
  end audit_log;

end pkg_read;
/